const minute = 60_000;
const leaseDuration = 2 * minute;
const maxAttempts = 4;
const terminalErrors = new Set([400,401,403,404]);

export const telegramToken = /^[0-9]{5,20}:[A-Za-z0-9_-]{25,100}$/;
export const telegramPrivateChat = /^[1-9][0-9]{0,18}$/;

export function ownerAlertsEnabled(env) {
  return env.WAITLIST_MODE === 'production'
    && telegramToken.test(env.WAITLIST_TELEGRAM_BOT_TOKEN ?? '')
    && telegramPrivateChat.test(env.WAITLIST_TELEGRAM_CHAT_ID ?? '');
}

async function claimAlert(db, now, subscriberId) {
  const lease = crypto.randomUUID();
  const scope = subscriberId === null ? '' : 'AND subscriber_id = ?';
  const params = [lease, now + leaseDuration, now];
  if (subscriberId !== null) params.push(subscriberId);
  return db.prepare(`
    UPDATE waitlist_owner_alerts
    SET state = 'sending', lease = ?, due_at = ?, attempts = attempts + 1
    WHERE subscriber_id = (
      SELECT subscriber_id FROM waitlist_owner_alerts
      WHERE state IN ('pending','sending') AND due_at <= ? ${scope}
      ORDER BY due_at, subscriber_id LIMIT 1
    )
    RETURNING subscriber_id, type, created_at, lease, attempts
  `).bind(...params).first();
}

export async function confirmedWaitlistTotal(db) {
  const {total} = await db.prepare(
    'SELECT count(DISTINCT normalized_email) AS total FROM waitlist_verified_interests',
  ).first();
  return total;
}

async function sendAlert(env, job, fetchImpl) {
  const list = job.type === 'business' ? 'Restaurant' : 'Consumer';
  const total = await confirmedWaitlistTotal(env.DB);
  const when = new Intl.DateTimeFormat('en-GB', {
    timeZone:'Africa/Cairo', dateStyle:'medium', timeStyle:'short',
  }).format(job.created_at);
  const signal = AbortSignal.timeout(7000);
  try {
    const response = await fetchImpl(
      `https://api.telegram.org/bot${env.WAITLIST_TELEGRAM_BOT_TOKEN}/sendMessage`, {
        method:'POST', redirect:'manual', signal,
        headers:{'Content-Type':'application/json'},
        body:JSON.stringify({
          chat_id:env.WAITLIST_TELEGRAM_CHAT_ID,
          text:`New Dishcrave waitlist signup confirmed\nList: ${list}\nTotal confirmed: ${total.toLocaleString('en-GB')}\nConfirmed: ${when} (Cairo time)`,
        }),
      }
    );
    const result = await response.json().catch(() => null);
    if (response.ok && result?.ok === true && Number.isInteger(result.result?.message_id)) return {};
    const status = result?.error_code ?? response.status;
    if (status === 429) {
      const seconds = Number(result?.parameters?.retry_after);
      return {error:'rate_limited', pause: Number.isFinite(seconds) && seconds > 0
        ? Math.min(86_400, seconds) * 1000 : minute};
    }
    if (!Number.isInteger(status) || status < 300 || status > 599) {
      return {error:'telegram_invalid_response'};
    }
    return {error:`telegram_http_${status}`, terminal:terminalErrors.has(status)};
  } catch (error) {
    // Exception messages can include the URL, which contains the credential.
    if (signal.aborted) return {error:'telegram_timeout'};
    if (/illegal invocation/i.test(error?.message ?? '')) return {error:'telegram_invocation'};
    return {error:'telegram_transport'};
  }
}

export async function drainOwnerAlerts(env, {
  subscriberId = null, now = Date.now, fetchImpl = (url, options) => fetch(url, options),
} = {}) {
  if (!ownerAlertsEnabled(env)) return;
  const db = env.DB;
  const batchSize = subscriberId === null ? 3 : 1;
  for (let i = 0; i < batchSize; i++) {
    const job = await claimAlert(db, now(), subscriberId);
    if (!job) return;
    const result = job.attempts > maxAttempts
      ? {error:'retry_limit'} : await sendAlert(env, job, fetchImpl);
    const time = now();
    const retry = result.error && !result.terminal && job.attempts < maxAttempts;
    const due = retry ? time + Math.max(minute * 2 ** (job.attempts - 1), result.pause ?? 0) : time;
    const state = !result.error ? 'sent' : retry ? 'pending' : 'failed';
    await db.prepare(`
      UPDATE waitlist_owner_alerts
      SET state = ?, due_at = ?, sent_at = ?, last_error = ?, lease = NULL
      WHERE subscriber_id = ? AND state = 'sending' AND lease = ?
    `).bind(state, due, state === 'sent' ? time : null, result.error ?? null, job.subscriber_id, job.lease).run();
    if (result.error === 'rate_limited') {
      await db.prepare(`
        UPDATE waitlist_owner_alerts SET due_at = MAX(due_at, ?)
        WHERE state = 'pending' AND due_at < ?
      `).bind(time + result.pause,time + result.pause).run();
      return;
    }
  }
}
