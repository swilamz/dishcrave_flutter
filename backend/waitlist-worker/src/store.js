import { deriveEmailToken } from './email.js';
import { ApiError, randomToken, tokenDigest } from './security.js';

const minute = 60_000;
const confirmationTtl = 48 * 60 * minute;
const cooldown = 15 * minute;
const optInStatuses = new Set(['registered', 'invited', 'converted']);

function prepareContact(db, data, type, id, job, expires, now, consentVersion) {
  return db.prepare(`
    INSERT INTO waitlist_subscribers (
      id, type, email, normalized_email, status, locale, first_name, city, platform,
      restaurant_name, contact_name, phone, business_role, branch_count, website_or_social,
      source, campaign, marketing_consent, consent_at, consent_version, created_at, updated_at,
      confirmation_job_id, confirmation_expires_at, confirmation_queued_at
    )
    SELECT ?1, ?2, ?3, ?3, 'pending_confirmation', ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12,
      ?13, ?14, ?15, 0, ?16, ?17, ?16, ?16, ?18, ?19, ?16
    WHERE NOT EXISTS (
      SELECT 1 FROM waitlist_subscribers
      WHERE normalized_email = ?3 AND (type = ?2 OR status='suppressed')
    )
  `).bind(
    id, type, data.email, data.locale, data.firstName ?? '', data.city ?? '', data.platform ?? '',
    data.restaurantName ?? '', data.contactName ?? '', data.phone ?? '', data.role ?? '',
    data.branchCount ?? null, data.websiteOrSocial ?? '', data.source || (type === 'business' ? 'website_business' : 'website'),
    data.campaign ?? '', now, consentVersion, job, expires,
  );
}

export async function signup(db, env, type, data, { now, resend = false }) {
  if (data.honeypot) return {};

  const subscriberId = crypto.randomUUID();
  const job = crypto.randomUUID();
  const expires = now + confirmationTtl;
  const [confirmHash, unsubscribeHash] = await Promise.all([
    deriveEmailToken(env.TOKEN_SIGNING_SECRET, 'confirm', job).then(tokenDigest),
    deriveEmailToken(env.TOKEN_SIGNING_SECRET, 'unsubscribe', job).then(tokenDigest),
  ]);

  const batch = [];
  if (!resend) {
    // Preserve imported opt-outs and confirmations before a new consent cycle.
    batch.push(db.prepare(`
      INSERT OR IGNORE INTO waitlist_consent_history
        SELECT id,'unsubscribed',unsubscribed_at,consent_version,consent_at,marketing_consent
        FROM waitlist_subscribers WHERE normalized_email=?1 AND type=?2 AND status='unsubscribed'
        UNION ALL
        SELECT id,'registered',confirmed_at,consent_version,consent_at,0
        FROM waitlist_subscribers WHERE normalized_email=?1 AND type=?2 AND status='unsubscribed'
          AND confirmed_at IS NOT NULL
    `).bind(data.email,type));
    batch.push(prepareContact(db, data, type, subscriberId, job, expires, now, env.WAITLIST_CONSENT_VERSION));
  }
  batch.push(
    // A fresh signup can reopen an opt-out on its original list. Only an
    // explicit resend can refresh a pending application.
    db.prepare(`
      UPDATE waitlist_subscribers AS subscriber
      SET confirmation_job_id = ?1, confirmation_expires_at = ?2, confirmation_queued_at = ?3,
          updated_at = MAX(updated_at, ?3), status = 'pending_confirmation',
          consent_at = CASE WHEN status = 'unsubscribed' THEN MAX(created_at, ?3) ELSE consent_at END,
          consent_version = CASE WHEN status = 'unsubscribed' THEN ?8 ELSE consent_version END,
          marketing_consent = CASE WHEN status = 'unsubscribed' THEN 0 ELSE marketing_consent END
      WHERE subscriber.normalized_email = ?5 AND subscriber.type = ?4
      AND NOT EXISTS (SELECT 1 FROM waitlist_subscribers WHERE normalized_email=?5 AND status='suppressed')
      AND COALESCE(confirmation_queued_at, 0) <= ?6
      AND (
        (status = 'unsubscribed' AND ?7 = 0) OR
        (status = 'pending_confirmation' AND ?7 = 1 AND (
            NOT EXISTS (
              SELECT 1 FROM waitlist_email_outbox
              WHERE id = subscriber.confirmation_job_id AND status IN ('queued','retry','sending')
            )
          )
        )
      )
    `).bind(job, expires, now, type, data.email, now - cooldown, resend ? 1 : 0,
      env.WAITLIST_CONSENT_VERSION),
    db.prepare(`
      INSERT OR IGNORE INTO waitlist_consent_history
      SELECT id,'pending_confirmation',consent_at,consent_version,consent_at,marketing_consent
      FROM waitlist_subscribers WHERE normalized_email=? AND confirmation_job_id=?
        AND consent_at IS NOT NULL
    `).bind(data.email,job),
    db.prepare(`
      UPDATE waitlist_email_outbox
      SET status = 'cancelled', recipient_email = '', recipient_name = '', restaurant_name = '',
          lease_id = NULL, lease_until = NULL
      WHERE subscriber_id = (SELECT id FROM waitlist_subscribers
        WHERE type IN ('consumer', 'business') AND normalized_email = ?1 AND confirmation_job_id = ?2)
        AND id <> ?2 AND status IN ('queued','retry','sending')
    `).bind(data.email, job),
    db.prepare(`
      INSERT INTO waitlist_tokens (hash, subscriber_id, purpose, job_id, created_at, expires_at)
      SELECT ?1, id, 'confirm', ?3, ?4, ?5 FROM waitlist_subscribers
      WHERE type IN ('consumer', 'business') AND normalized_email = ?6 AND confirmation_job_id = ?3
      UNION ALL
      SELECT ?2, id, 'unsubscribe', ?3, ?4, NULL FROM waitlist_subscribers
      WHERE type IN ('consumer', 'business') AND normalized_email = ?6 AND confirmation_job_id = ?3
    `).bind(confirmHash, unsubscribeHash, job, now, expires, data.email),
    db.prepare(`
      INSERT INTO waitlist_email_outbox (
        id, subscriber_id, status, created_at, next_attempt_at,
        recipient_email, locale, recipient_name, restaurant_name, type, template_version
      )
      SELECT ?1, id, 'queued', ?2, ?2, email, locale, '', '', type, 2 FROM waitlist_subscribers
      WHERE type IN ('consumer', 'business') AND normalized_email = ?3 AND confirmation_job_id = ?1
    `).bind(job, now, data.email),
  );
  const results = await db.batch(batch);
  return results.at(-1).meta.changes === 1 ? {queuedJobId:job} : {};
}

// Resending must not invalidate a live link from the current enrollment.
// The unsubscribe boundary prevents old jobs from confirming a new enrollment.
const confirmationMatches = `(
  subscriber.confirmation_job_id IS token.job_id OR (
    token.created_at >= COALESCE(subscriber.consent_at, subscriber.created_at)
      AND token.created_at > COALESCE(subscriber.unsubscribed_at, -1)
  )
)`;

export async function confirm(db, rawToken, now, marketingConsent = false, notifyOwner = false) {
  const hash = await tokenDigest(rawToken);
  const followUpToken = randomToken();
  const grant = await tokenDigest(followUpToken);
  const batch = [
    db.prepare(`
      UPDATE waitlist_tokens AS token SET used_at = MAX(created_at, ?1), preferences_hash=?3, preferences_until=?4
      WHERE hash = ?2 AND purpose = 'confirm' AND used_at IS NULL AND expires_at > ?1
        AND EXISTS (SELECT 1 FROM waitlist_subscribers AS subscriber
          WHERE subscriber.id = token.subscriber_id AND subscriber.status = 'pending_confirmation'
            AND NOT EXISTS (SELECT 1 FROM waitlist_subscribers other
               WHERE other.normalized_email=subscriber.normalized_email AND other.status='suppressed')
            AND ${confirmationMatches})
      RETURNING subscriber_id
    `).bind(now, hash, grant, now+cooldown),
    db.prepare(`
      UPDATE waitlist_subscribers AS subscriber
      SET status = 'registered', confirmed_at = MAX(created_at, ?1),
          updated_at = MAX(updated_at, ?1), marketing_consent = ?3
      WHERE status = 'pending_confirmation' AND id = (
        SELECT token.subscriber_id FROM waitlist_tokens AS token WHERE token.hash = ?2 AND token.purpose = 'confirm'
          AND token.preferences_hash = ?4
          AND ${confirmationMatches}
      )
    `).bind(now, hash, marketingConsent ? 1 : 0, grant),
    db.prepare(`
      SELECT subscriber.type, subscriber.status, token.used_at, token.expires_at,
        subscriber.restaurant_name, subscriber.city,
        ${confirmationMatches} AS current_enrollment
      FROM waitlist_tokens AS token JOIN waitlist_subscribers AS subscriber ON subscriber.id = token.subscriber_id
      WHERE token.hash = ? AND token.purpose = 'confirm'
    `).bind(hash),
    db.prepare(`
      INSERT INTO waitlist_consent_history
        SELECT id,'registered',confirmed_at,consent_version,consent_at,marketing_consent
        FROM waitlist_subscribers WHERE id=(SELECT subscriber_id FROM waitlist_tokens WHERE preferences_hash=?)
    `).bind(grant),
    db.prepare(`
      UPDATE waitlist_email_outbox
      SET status = 'cancelled', recipient_email = '', recipient_name = '', restaurant_name = '',
          lease_id = NULL, lease_until = NULL
      WHERE status IN ('queued','retry','sending') AND subscriber_id IN (
        SELECT token.subscriber_id FROM waitlist_tokens AS token JOIN waitlist_subscribers AS subscriber
          ON subscriber.id = token.subscriber_id
        WHERE token.hash = ? AND token.purpose = 'confirm' AND token.used_at IS NOT NULL
          AND ${confirmationMatches} AND subscriber.status = 'registered'
      )
    `).bind(hash),
  ];
  if (notifyOwner) {
    batch.push(db.prepare(`
      INSERT INTO waitlist_owner_alerts (subscriber_id, type, created_at, due_at)
      SELECT subscriber.id, subscriber.type, subscriber.confirmed_at, ?2
      FROM waitlist_tokens token JOIN waitlist_subscribers subscriber ON subscriber.id = token.subscriber_id
      WHERE token.preferences_hash = ?1 AND subscriber.status = 'registered'
        AND lower(trim(subscriber.campaign)) NOT GLOB 'internal_release_test_*'
      ON CONFLICT(subscriber_id) DO NOTHING
    `).bind(grant, now));
  }
  const results = await db.batch(batch);
  const [token, , subscriber] = results;
  const row = subscriber.results?.[0];
  if (row?.status === 'unsubscribed' && row.used_at !== null && row.expires_at > now) {
    throw new ApiError(409, 'token_unsubscribed');
  }
  if (!row || !row.current_enrollment || (!optInStatuses.has(row.status) && row.status !== 'pending_confirmation')) {
    throw new ApiError(404, 'token_invalid');
  }
  if (!token.results?.length) {
    if (row.expires_at <= now) throw new ApiError(410, 'token_expired');
    if (optInStatuses.has(row.status)) throw new ApiError(409, 'token_used');
    throw new ApiError(404, 'token_invalid');
  }
  return {
    confirmed: true, type: row.type, followUpToken,
    ...(notifyOwner && results.at(-1).meta.changes === 1 ? {ownerAlertId:token.results[0].subscriber_id} : {}),
    ...(row.type === 'business' ? {restaurantName:row.restaurant_name, city:row.city} : {}),
  };
}

export async function unsubscribe(db, rawToken, now) {
  const hash = await tokenDigest(rawToken);
  const liveUnsubscribe = `
    hash=?2 AND purpose='unsubscribe' AND (expires_at IS NULL OR expires_at>?1)
    AND EXISTS (SELECT 1 FROM waitlist_subscribers s WHERE s.id=waitlist_tokens.subscriber_id
      AND (s.status IN ('unsubscribed','suppressed') OR (waitlist_tokens.used_at IS NULL
        AND (s.unsubscribed_at IS NULL OR waitlist_tokens.created_at>s.unsubscribed_at
          OR waitlist_tokens.job_id IS s.confirmation_job_id))))
  `;
  const [token] = await db.batch([
    db.prepare(`SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe}`).bind(now, hash),
    db.prepare(`
      INSERT OR IGNORE INTO waitlist_consent_history
      SELECT id,'registered',confirmed_at,consent_version,consent_at,marketing_consent
      FROM waitlist_subscribers WHERE id=(SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe})
        AND status IN ('registered','invited','converted') AND confirmed_at IS NOT NULL
    `).bind(now,hash),
    db.prepare(`
      UPDATE waitlist_subscribers
      SET status = CASE WHEN status = 'suppressed' THEN 'suppressed' ELSE 'unsubscribed' END,
          marketing_consent = 0, unsubscribed_at = MAX(created_at, ?1), updated_at = MAX(updated_at, ?1),
          confirmation_job_id = NULL, confirmation_expires_at = NULL
      WHERE status NOT IN ('unsubscribed','suppressed')
        AND id = (SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe})
    `).bind(now,hash),
    db.prepare(`
      INSERT OR IGNORE INTO waitlist_consent_history
      SELECT id,'unsubscribed',unsubscribed_at,consent_version,consent_at,marketing_consent
      FROM waitlist_subscribers WHERE id=(SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe})
        AND status='unsubscribed'
    `).bind(now,hash),
    db.prepare(`
      UPDATE waitlist_tokens SET used_at=MAX(?1,created_at)
      WHERE subscriber_id=(SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe})
        AND purpose='unsubscribe' AND used_at IS NULL
    `).bind(now,hash),
    db.prepare(`
      UPDATE waitlist_tokens SET preferences_hash=NULL,preferences_until=NULL
      WHERE subscriber_id=(SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe})
        AND preferences_hash IS NOT NULL
    `).bind(now,hash),
    db.prepare(`
      UPDATE waitlist_email_outbox
      SET status = 'cancelled', recipient_email = '', recipient_name = '', restaurant_name = '',
          lease_id = NULL, lease_until = NULL
      WHERE status IN ('queued','retry','sending') AND subscriber_id = (
        SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe}
      )
    `).bind(now, hash),
  ]);
  if (!token.results?.length) throw new ApiError(404, 'token_invalid');
  return {unsubscribed: true};
}

// Only the POST which consumed the email confirmation receives an edit grant.
// Legacy pre-confirmation profile tokens never become verified authority.
export async function updateProfile(db, data, now, type) {
  const hash = await tokenDigest(data.followUpToken);
  const [updated] = await db.batch([
    db.prepare(`
      UPDATE waitlist_subscribers AS subscriber SET
        first_name=COALESCE(?1,first_name), city=COALESCE(?2,city), platform=COALESCE(?3,platform),
        contact_name=COALESCE(?4,contact_name), phone=COALESCE(?5,phone),
        business_role=COALESCE(?6,business_role), branch_count=COALESCE(?7,branch_count),
        website_or_social=COALESCE(?8,website_or_social), updated_at=MAX(updated_at,?9),
        restaurant_name=COALESCE(?12,restaurant_name)
      WHERE type=?10 AND status='registered' AND id=(
        SELECT subscriber_id FROM waitlist_tokens
        WHERE preferences_hash=?11 AND preferences_until>?9 AND purpose='confirm' AND used_at IS NOT NULL
      ) AND NOT EXISTS (SELECT 1 FROM waitlist_subscribers other
        WHERE other.normalized_email=subscriber.normalized_email AND other.status='suppressed')
    `).bind(data.firstName || null,data.city || null,data.platform || null,
      data.contactName || null,data.phone || null,data.role || null,data.branchCount ?? null,
      data.websiteOrSocial || null,now,type,hash,data.restaurantName || null),
    db.prepare(`
      UPDATE waitlist_tokens SET preferences_hash=NULL,preferences_until=NULL
      WHERE preferences_hash=? AND subscriber_id IN (SELECT id FROM waitlist_subscribers
        WHERE id=waitlist_tokens.subscriber_id AND type=?)
    `).bind(hash,type),
  ]);
  if (updated.meta.changes !== 1) throw new ApiError(410,'profile_expired');
  return {updated:true};
}
