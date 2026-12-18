import { safeSiteUrl } from './security.js';
import { buildWaitlistEmailTemplate } from '../../src/waitlist/email_template.js';
import { secureUrl } from '../../src/media/verification_templates.js';

const SEND_EMAIL_URL = 'https://api.resend.com/emails';
const MAX_ATTEMPTS = 5;
const MAX_JOBS = 5;
const MINUTE = 60_000;
const LEASE_MS = 2 * MINUTE;
// Resend remembers idempotency keys for 24 hours. Leave room for transport
// delays when recovering a request whose outcome was unknown.
const IDEMPOTENCY_MS = 23 * 60 * MINUTE;
const encoder = new TextEncoder();

const hex = (buffer) => Array.from(new Uint8Array(buffer), (value) =>
  value.toString(16).padStart(2, '0')).join('');

const sha256 = async (value) => hex(await crypto.subtle.digest('SHA-256', encoder.encode(value)));

export async function deriveEmailToken(secret, purpose, jobId) {
  if (typeof secret !== 'string' || secret.length < 32) throw new Error('Waitlist token secret is unavailable');
  if (!['confirm', 'unsubscribe'].includes(purpose)) throw new Error('Unknown email token purpose');
  const key = await crypto.subtle.importKey(
    'raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
  );
  return hex(await crypto.subtle.sign('HMAC', key, encoder.encode(`dishcrave/waitlist/v1/${purpose}/${jobId}`)));
}

function limit(value, maximum) {
  if (value === undefined) return maximum;
  if (!/^\d+$/.test(String(value))) return null;
  const amount = Number(value);
  return Number.isSafeInteger(amount) && amount >= 0 && amount <= maximum ? amount : null;
}

function emailConfiguration(env) {
  const from = env.WAITLIST_EMAIL_FROM;
  const apiKey = env.RESEND_API_KEY;
  const secret = env.TOKEN_SIGNING_SECRET;
  if (typeof apiKey !== 'string' || !apiKey.trim() ||
      typeof secret !== 'string' || secret.length < 32 ||
      typeof from !== 'string' || !/^[^\r\n]+@[^\r\n]+\.[^\r\n]+>?$/.test(from)) return null;

  // Hosted budgets are explicit and reserved separately for staging.
  if (!['production','staging'].includes(env.WAITLIST_MODE) ||
      !env.WAITLIST_EMAIL_DAILY_LIMIT || !env.WAITLIST_EMAIL_MONTHLY_LIMIT ||
      from !== 'Dishcrave <hello@mail.dishcrave.online>') return null;
  const staging = env.WAITLIST_MODE === 'staging';
  const daily = limit(env.WAITLIST_EMAIL_DAILY_LIMIT, staging ? 5 : 95);
  const monthly = limit(env.WAITLIST_EMAIL_MONTHLY_LIMIT, staging ? 15 : 2985);
  if (daily === null || monthly === null) return null;
  try {
    const site = safeSiteUrl(env);
    if (site.pathname !== '/' || site.search || site.hash) return null;
    const logo = secureUrl(env.WAITLIST_EMAIL_LOGO_URL || `${site.origin}/assets/dishcrave-logo.png`);
    if (logo.origin !== site.origin || logo.search || logo.hash) return null;
    return { from, apiKey, secret, site: site.origin, logo: logo.href, daily, monthly };
  } catch {
    return null;
  }
}

export function emailConfigurationReady(env) {
  const cfg = emailConfiguration(env);
  return Boolean(cfg?.daily && cfg?.monthly);
}

function emailBody(config, job, confirmation, unsubscribe) {
  const type = job.template_version >= 2 ? `&type=${job.type}` : '';
  const link = (path, token) => `${config.site}/${path}/?lang=${job.locale}${type}#token=${token}`;
  const template = buildWaitlistEmailTemplate({
    type: `${job.type}_confirm`,
    locale: job.locale,
    recipientName: job.recipient_name,
    restaurantName: job.restaurant_name,
    confirmUrl: link('confirm', confirmation),
    unsubscribeUrl: link('unsubscribe', unsubscribe),
    logoUrl: config.logo,
  });
  return JSON.stringify({
    from: config.from,
    to: [job.recipient_email],
    ...template,
  });
}

function calendar(now) {
  const value = new Date(now);
  const year = value.getUTCFullYear(), month = value.getUTCMonth();
  const day = value.toISOString().slice(0, 10);
  return {
    day,
    month: day.slice(0, 7),
    nextDay: Date.UTC(year, month, value.getUTCDate() + 1),
    nextMonth: Date.UTC(year, month + 1, 1),
  };
}

async function quotaWaitUntil(db, cfg, now) {
  const period = calendar(now);
  const quota = await db.prepare('SELECT * FROM waitlist_email_quota WHERE id = 1').first();
  return Math.max(
    quota?.paused_until ?? 0,
    quota?.day === period.day && quota.day_attempts >= cfg.daily ? period.nextDay : 0,
    quota?.month === period.month && quota.month_attempts >= cfg.monthly ? period.nextMonth : 0,
  );
}

export async function emailDeliveryState(env, now = Date.now()) {
  const cfg = emailConfiguration(env);
  if (!cfg?.daily || !cfg?.monthly) return 'delayed';
  try {
    return await quotaWaitUntil(env.DB, cfg, now) > now ? 'delayed' : 'queued';
  } catch {
    // A queue-read error must not turn a committed registration into a failure.
    return 'delayed';
  }
}

async function reserveAttempt(db, cfg, now) {
  const period = calendar(now);
  // Count every provider call, including ambiguous attempts, toward our cap.
  // Never rely on per-instance state for the free plan budget.
  return db.prepare(`
    INSERT INTO waitlist_email_quota (id, day, month, day_attempts, month_attempts)
    VALUES (1, ?, ?, 1, 1)
    ON CONFLICT(id) DO UPDATE SET
      day = excluded.day,
      month = excluded.month,
      day_attempts = CASE WHEN day = excluded.day THEN day_attempts + 1 ELSE 1 END,
      month_attempts = CASE WHEN month = excluded.month THEN month_attempts + 1 ELSE 1 END
    WHERE day <= excluded.day AND month <= excluded.month
      AND paused_until <= ?
      AND (day <> excluded.day OR day_attempts < ?)
      AND (month <> excluded.month OR month_attempts < ?)
    RETURNING id
  `).bind(period.day, period.month, now, cfg.daily, cfg.monthly).first();
}

async function claimJob(db, now, jobId) {
  const lease = crypto.randomUUID();
  const scope = jobId === null ? '' : 'AND id = ?';
  const parameters = [lease, now + LEASE_MS, now + LEASE_MS, now];
  if (jobId !== null) parameters.push(jobId);
  return db.prepare(`
    UPDATE waitlist_email_outbox
    SET status = 'sending', lease_id = ?, lease_until = ?, next_attempt_at = ?
    WHERE id = (
      SELECT id FROM waitlist_email_outbox
      WHERE status IN ('queued', 'retry', 'sending') AND next_attempt_at <= ?
      ${scope}
      ORDER BY next_attempt_at, id LIMIT 1
    )
    RETURNING *
  `).bind(...parameters).first();
}

const eligibleSql = `
  SELECT 1
  FROM waitlist_subscribers AS subscriber
  JOIN waitlist_tokens AS confirmation
    ON confirmation.hash = ? AND confirmation.subscriber_id = subscriber.id
  JOIN waitlist_tokens AS unsubscribe
    ON unsubscribe.hash = ? AND unsubscribe.subscriber_id = subscriber.id
  WHERE subscriber.id = waitlist_email_outbox.subscriber_id
    AND subscriber.status = 'pending_confirmation'
    AND NOT EXISTS (SELECT 1 FROM waitlist_subscribers other
      WHERE other.normalized_email=subscriber.normalized_email AND other.status='suppressed')
    AND subscriber.email = waitlist_email_outbox.recipient_email
    AND subscriber.confirmation_job_id = waitlist_email_outbox.id
    AND subscriber.confirmation_expires_at > ?
    AND confirmation.purpose = 'confirm' AND confirmation.job_id = waitlist_email_outbox.id
    AND confirmation.used_at IS NULL AND confirmation.expires_at > ?
    AND unsubscribe.purpose = 'unsubscribe' AND unsubscribe.job_id = waitlist_email_outbox.id
    AND unsubscribe.used_at IS NULL AND (unsubscribe.expires_at IS NULL OR unsubscribe.expires_at > ?)
`;

const leaseSql = "id = ? AND lease_id = ? AND status = 'sending'";

async function finishJob(db, job, status, { now, error = null, retryAt = 0, risk = null, providerId = null }) {
  const scrub = Number(status !== 'retry');
  const result = await db.prepare(`
    UPDATE waitlist_email_outbox
    SET status = ?, next_attempt_at = ?, last_error = ?, uncertain_since = ?,
        provider_id = ?, sent_at = ?, lease_id = NULL, lease_until = NULL,
        recipient_email = CASE WHEN ? THEN '' ELSE recipient_email END,
        recipient_name = CASE WHEN ? THEN '' ELSE recipient_name END,
        restaurant_name = CASE WHEN ? THEN '' ELSE restaurant_name END
    WHERE ${leaseSql}
  `).bind(status, retryAt, error, risk, providerId, status === 'sent' ? now : null,
    scrub, scrub, scrub, job.id, job.lease_id).run();
  return result.meta.changes === 1;
}

async function providerPayload(response) {
  if (!response.body) return null;
  const reader = response.body.getReader();
  const decoder = new TextDecoder();
  let size = 0, json = '';
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) return JSON.parse(json + decoder.decode());
      size += value.byteLength;
      if (size > 8192) {
        await reader.cancel();
        return null;
      }
      json += decoder.decode(value, { stream: true });
    }
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

async function send(config, job, body, fetchImpl) {
  try {
    const response = await fetchImpl(SEND_EMAIL_URL, {
      method: 'POST',
      redirect: 'manual',
      signal: AbortSignal.timeout(12_000),
      headers: {
        Authorization: `Bearer ${config.apiKey}`,
        'Content-Type': 'application/json',
        'Idempotency-Key': `dishcrave-waitlist/${job.id}`,
      },
      body,
    });
    const payload = await providerPayload(response);
    if (response.ok && typeof payload?.id === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(payload.id)) {
      return { accepted: true, id: payload.id };
    }
    return { status: response.status, name: payload?.name, retryAfter: response.headers.get('Retry-After') };
  } catch {
    return { status: 0 };
  }
}

function nextAttempt(result, now, attempts) {
  const { status, name } = result;
  const fallback = now + MINUTE * 2 ** (attempts - 1);
  const value = result.retryAfter || '';
  const headerTime = /^\d{1,8}$/.test(value) ? now + Number(value) * 1000 : Date.parse(value);
  const retryTime = Math.max(fallback,headerTime || 0);
  if (status === 429) {
    const { nextDay, nextMonth } = calendar(now);
    if (name === 'daily_quota_exceeded' || name === 'monthly_quota_exceeded') {
      const until = Math.max(headerTime || 0, name === 'daily_quota_exceeded' ? nextDay : nextMonth);
      return { error: name, retryAt: until, pauseUntil: until, rejected: true };
    }
    const until = retryTime;
    return { error: 'provider_rate_limit', retryAt: until, pauseUntil: until, rejected: true };
  }
  if (status === 401 || status === 403) {
    return { error: 'provider_configuration', retryAt: now + 15 * MINUTE, pauseUntil: now + 15 * MINUTE, rejected: true };
  }
  if (status === 0 || status === 408 || status >= 500 || (status >= 200 && status < 300)) {
    return { error: 'provider_uncertain', retryAt: retryTime, pauseUntil: retryTime };
  }
  if (status === 409 && name !== 'invalid_idempotent_request') {
    return { error: 'provider_uncertain', retryAt: fallback };
  }
  return { error: status === 409 ? 'provider_idempotency_conflict' : 'provider_rejected', retryAt: null };
}

export async function drainOutbox(env, { now = Date.now, fetchImpl = fetch, jobId = null } = {}) {
  const cfg = emailConfiguration(env);
  const summary = { accepted: 0, retried: 0, failed: 0, cancelled: 0, state: 'ready' };
  if (!cfg) return { ...summary, state: 'unconfigured' };
  if (cfg.daily === 0 || cfg.monthly === 0) return { ...summary, state: 'quota_paused' };
  const db = env.DB;
  const initialTime = now();
  if (await quotaWaitUntil(db, cfg, initialTime) > initialTime) return { ...summary, state: 'quota_paused' };

  const limit = jobId === null ? MAX_JOBS : 1;
  for (let index = 0; index < limit; index++) {
    const job = await claimJob(db, now(), jobId);
    if (!job) break;
    const record = async (outcome, options) => {
      if (await finishJob(db, job, outcome, { now: now(), ...options })) {
        const key = outcome === 'sent' ? 'accepted' : outcome === 'retry' ? 'retried' : outcome;
        summary[key] += 1;
      }
    };
    if (env.WAITLIST_MODE === 'staging' &&
        !env.WAITLIST_STAGING_RECIPIENTS?.split(',').includes(job.recipient_email)) {
      await record('failed',{error:'staging_recipient_required'});
      continue;
    }
    const uncertain = job.uncertain_since !== null;
    if (job.attempts >= MAX_ATTEMPTS || (uncertain && now() >= job.uncertain_since + IDEMPOTENCY_MS)) {
      await record('failed', { error: 'retry_window_closed', risk: job.uncertain_since });
      continue;
    }
    const [confirmation, unsubscribe] = await Promise.all([
      deriveEmailToken(cfg.secret, 'confirm', job.id),
      deriveEmailToken(cfg.secret, 'unsubscribe', job.id),
    ]);
    const [confirmHash, unsubscribeHash] = await Promise.all([sha256(confirmation), sha256(unsubscribe)]);
    const body = emailBody(cfg, job, confirmation, unsubscribe);
    const payloadHash = await sha256(body);
    if (job.payload_hash && job.payload_hash !== payloadHash) {
      await record('failed', { error: 'delivery_payload_changed', risk: job.uncertain_since });
      continue;
    }
    const verifiedAt = now();
    // Newly queued confirmations (not previously exposed to the recipient)
    // get their full validity window when dispatch starts, even after outages.
    // Never extend an ambiguous send or revive a withdrawn, used or replaced link.
    // Legacy outbox entries also use a 48h lifetime. A shorter window
    // may represent explicit revocation and must never be extended.
    if (!uncertain) {
      const expires = verifiedAt + 48*60*MINUTE;
      await db.batch([
        db.prepare(`
          UPDATE waitlist_tokens SET expires_at=MAX(expires_at,?1)
          WHERE hash=?2 AND job_id=?3 AND purpose='confirm' AND used_at IS NULL
            AND subscriber_id=?5 AND expires_at-created_at>=?6
            AND EXISTS (SELECT 1 FROM waitlist_email_outbox
              WHERE id=?3 AND lease_id=?4 AND status='sending' AND uncertain_since IS NULL)
            AND EXISTS (SELECT 1 FROM waitlist_subscribers s WHERE s.id=?5
              AND s.confirmation_job_id=?3 AND s.status='pending_confirmation'
              AND s.confirmation_expires_at-s.confirmation_queued_at>=?6
              AND NOT EXISTS (SELECT 1 FROM waitlist_subscribers other
                WHERE other.normalized_email=s.normalized_email AND other.status='suppressed'))
        `).bind(expires,confirmHash,job.id,job.lease_id,job.subscriber_id,48*60*MINUTE),
        db.prepare(`
          UPDATE waitlist_subscribers SET confirmation_expires_at=MAX(confirmation_expires_at,?1)
          WHERE id=?2 AND confirmation_job_id=?3 AND status='pending_confirmation'
            AND changes()=1
        `).bind(expires,job.subscriber_id,job.id),
      ]);
    }
    const matches = (time) => [confirmHash, unsubscribeHash, time, time, time];
    const valid = await db.prepare(`
      SELECT 1 FROM waitlist_email_outbox WHERE ${leaseSql} AND EXISTS (${eligibleSql})
    `).bind(job.id, job.lease_id, ...matches(verifiedAt)).first();
    if (!valid) {
      await record('cancelled', { error: 'entry_inactive' });
      continue;
    }
    if (!await reserveAttempt(db, cfg, verifiedAt)) {
      const next = await quotaWaitUntil(db, cfg, now());
      await record('retry', { error: 'local_quota_exhausted', retryAt: Math.max(next, now() + MINUTE), risk: job.uncertain_since });
      summary.state = 'quota_paused';
      break;
    }

    const attemptAt = now();
    const attempt = await db.prepare(`
      UPDATE waitlist_email_outbox
      SET attempts = attempts + 1, last_attempt_at = ?, uncertain_since = COALESCE(uncertain_since, ?),
          payload_hash = ?, lease_until = ?, next_attempt_at = ?
      WHERE ${leaseSql} AND lease_until > ? AND EXISTS (${eligibleSql})
      RETURNING attempts, uncertain_since
    `).bind(attemptAt, attemptAt, payloadHash, attemptAt + LEASE_MS, attemptAt + LEASE_MS,
      job.id, job.lease_id, attemptAt, ...matches(attemptAt)).first();
    if (!attempt) {
      await record('cancelled', { error: 'entry_inactive' });
      continue;
    }

    const result = await send(cfg, job, body, fetchImpl);
    if (result.accepted) {
      await record('sent', { providerId: result.id });
      continue;
    }
    const failedAt = now();
    const decision = nextAttempt(result, failedAt, attempt.attempts);
    const risk = decision.rejected ? job.uncertain_since : attempt.uncertain_since;
    const retryable = decision.retryAt !== null && attempt.attempts < MAX_ATTEMPTS &&
      (risk === null || decision.retryAt < risk + IDEMPOTENCY_MS);
    await record(retryable ? 'retry' : 'failed', {
      error: decision.error,
      retryAt: retryable ? decision.retryAt : 0,
      risk,
    });
    if (decision.pauseUntil) {
      await db.prepare('UPDATE waitlist_email_quota SET paused_until = MAX(paused_until, ?) WHERE id = 1')
        .bind(decision.pauseUntil).run();
      summary.state = 'provider_paused';
      break;
    }
  }
  return summary;
}
