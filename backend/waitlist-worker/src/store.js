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
      WHERE type IN ('consumer', 'business') AND normalized_email = ?3
    )
  `).bind(
    id, type, data.email, data.locale, data.firstName ?? '', data.city ?? '', data.platform ?? '',
    data.restaurantName ?? '', data.contactName ?? '', data.phone ?? '', data.role ?? '',
    data.branchCount ?? null, data.websiteOrSocial ?? '', data.source || (type === 'business' ? 'website_business' : 'website'),
    data.campaign ?? '', now, consentVersion, job, expires,
  );
}

export async function signup(db, env, type, data, { now, resend = false }) {
  const followUpToken = type === 'consumer' && !resend ? randomToken() : null;
  const accepted = {
    accepted: true,
    confirmationRequired: true,
    ...(followUpToken ? {followUpToken} : {}),
  };
  if (data.honeypot) return accepted;

  const subscriberId = crypto.randomUUID();
  const job = crypto.randomUUID();
  const expires = now + confirmationTtl;
  const [confirmHash, unsubscribeHash, followUpHash] = await Promise.all([
    deriveEmailToken(env.TOKEN_SIGNING_SECRET, 'confirm', job).then(tokenDigest),
    deriveEmailToken(env.TOKEN_SIGNING_SECRET, 'unsubscribe', job).then(tokenDigest),
    followUpToken ? tokenDigest(followUpToken) : null,
  ]);

  const batch = [];
  if (!resend) {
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
      WHERE subscriber.id = (
        SELECT id FROM waitlist_subscribers
        WHERE type IN ('consumer', 'business') AND normalized_email = ?5
          AND ((?7 = 0 AND type = ?4) OR (?7 = 1 AND status = 'pending_confirmation'))
        ORDER BY type = ?4 DESC
        LIMIT 1
      )
      AND COALESCE(confirmation_queued_at, 0) <= ?6
      AND (
        (status = 'unsubscribed' AND ?7 = 0) OR
        (status = 'pending_confirmation' AND ?7 = 1 AND (
            confirmation_expires_at IS NULL OR confirmation_expires_at <= ?3 OR NOT EXISTS (
              SELECT 1 FROM waitlist_email_outbox
              WHERE id = subscriber.confirmation_job_id AND status IN ('queued','retry','sending')
            )
          )
        )
      )
    `).bind(job, expires, now, type, data.email, now - cooldown, resend ? 1 : 0,
      env.WAITLIST_CONSENT_VERSION),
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
        recipient_email, locale, recipient_name, restaurant_name, type
      )
      SELECT ?1, id, 'queued', ?2, ?2, email, locale, '', '', type FROM waitlist_subscribers
      WHERE type IN ('consumer', 'business') AND normalized_email = ?3 AND confirmation_job_id = ?1
    `).bind(job, now, data.email),
  );
  const outboxIndex = batch.length - 1;
  if (followUpHash) {
    batch.push(db.prepare(`
      INSERT INTO waitlist_tokens (hash, subscriber_id, purpose, job_id, created_at, expires_at)
      SELECT ?, id, 'profile', ?, ?, ? FROM waitlist_subscribers WHERE id = ?
    `).bind(followUpHash, job, now, now + cooldown, subscriberId));
  }

  const results = await db.batch(batch);
  if (results[outboxIndex].meta.changes === 1) {
    if (!resend && results[0].meta.changes === 0) {
      return {accepted: true, confirmationRequired: true, queuedJobId: job};
    }
    return {...accepted, queuedJobId: job};
  }
  return resend ? accepted : {accepted: true, confirmationRequired: true, alreadyJoined: true};
}

// Resending must not invalidate a live link from the current enrollment.
// The unsubscribe boundary prevents old jobs from confirming a new enrollment.
const confirmationMatches = `(
  subscriber.confirmation_job_id IS token.job_id OR (
    token.created_at >= COALESCE(subscriber.consent_at, subscriber.created_at)
      AND token.created_at > COALESCE(subscriber.unsubscribed_at, -1)
  )
)`;

export async function confirm(db, rawToken, now, marketingConsent = false) {
  const hash = await tokenDigest(rawToken);
  const [token, , subscriber] = await db.batch([
    db.prepare(`
      UPDATE waitlist_tokens AS token SET used_at = MAX(created_at, ?1)
      WHERE hash = ?2 AND purpose = 'confirm' AND used_at IS NULL AND expires_at > ?1
        AND EXISTS (SELECT 1 FROM waitlist_subscribers AS subscriber
          WHERE subscriber.id = token.subscriber_id AND subscriber.status = 'pending_confirmation'
            AND ${confirmationMatches})
      RETURNING subscriber_id
    `).bind(now, hash),
    db.prepare(`
      UPDATE waitlist_subscribers AS subscriber
      SET status = 'registered', confirmed_at = MAX(created_at, ?1),
          updated_at = MAX(updated_at, ?1), marketing_consent = ?3
      WHERE status = 'pending_confirmation' AND id = (
        SELECT token.subscriber_id FROM waitlist_tokens AS token WHERE token.hash = ?2 AND token.purpose = 'confirm'
          AND token.used_at = MAX(token.created_at, ?1)
          AND ${confirmationMatches}
      )
    `).bind(now, hash, marketingConsent ? 1 : 0),
    db.prepare(`
      SELECT subscriber.type, subscriber.status, token.used_at, token.expires_at,
        ${confirmationMatches} AS current_enrollment
      FROM waitlist_tokens AS token JOIN waitlist_subscribers AS subscriber ON subscriber.id = token.subscriber_id
      WHERE token.hash = ? AND token.purpose = 'confirm'
    `).bind(hash),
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
  ]);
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
  return {confirmed: true, type: row.type};
}

export async function unsubscribe(db, rawToken, now) {
  const hash = await tokenDigest(rawToken);
  const liveUnsubscribe = `hash = ?2 AND purpose = 'unsubscribe' AND (expires_at IS NULL OR expires_at > ?1)`;
  const [token] = await db.batch([
    db.prepare(`SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe}`).bind(now, hash),
    db.prepare(`
      UPDATE waitlist_subscribers
      SET status = CASE WHEN status = 'suppressed' THEN 'suppressed' ELSE 'unsubscribed' END,
          marketing_consent = 0, unsubscribed_at = MAX(created_at, ?1), updated_at = MAX(updated_at, ?1),
          confirmation_job_id = NULL, confirmation_expires_at = NULL
      WHERE status NOT IN ('unsubscribed','suppressed')
        AND id = (SELECT subscriber_id FROM waitlist_tokens WHERE ${liveUnsubscribe})
    `).bind(now, hash),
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

export async function updateConsumer(db, data, now) {
  const hash = await tokenDigest(data.followUpToken);
  await db.batch([
    db.prepare(`
      UPDATE waitlist_subscribers AS subscriber
      SET first_name = COALESCE(?1, first_name), city = COALESCE(?2, city),
          platform = COALESCE(?3, platform), updated_at = MAX(updated_at, ?4)
      WHERE type = 'consumer' AND status = 'pending_confirmation'
        AND id = (SELECT token.subscriber_id FROM waitlist_tokens AS token
          WHERE token.hash = ?5 AND token.purpose = 'profile' AND token.used_at IS NULL
            AND token.expires_at > ?4
            AND subscriber.confirmation_job_id IS token.job_id)
    `).bind(data.firstName ?? null, data.city ?? null, data.platform ?? null, now, hash),
    db.prepare(`
      UPDATE waitlist_tokens SET used_at = MAX(created_at, ?1)
      WHERE hash = ?2 AND purpose = 'profile' AND used_at IS NULL AND expires_at > ?1
    `).bind(now, hash),
  ]);
  return {updated: true};
}
