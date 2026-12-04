import { createHash, randomUUID } from 'node:crypto';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { secureUrl } from '../media/verification_templates.js';
import { buildWaitlistEmailTemplate } from './email_template.js';

export { buildWaitlistEmailTemplate };

const OUTBOX_COLLECTION = 'waitlistEmailOutbox';
const MAX_ATTEMPTS = 5;
const LEASE_MS = 2 * 60_000;
const activeStatuses = ['queued', 'retry', 'sending'];
const RESEND_ENDPOINT = 'https://api.resend.com/emails';

export function waitlistEmailConfiguration(env = process.env) {
  const from = env.WAITLIST_EMAIL_FROM || env.BUSINESS_EMAIL_FROM;
  const apiKey = env.RESEND_API_KEY;
  const siteUrl = env.WAITLIST_SITE_URL || 'https://dishcrave.online';
  const logoUrl = env.WAITLIST_EMAIL_LOGO_URL || `${siteUrl.replace(/\/$/, '')}/assets/dishcrave-logo.png`;

  if (!apiKey || !from) {
    return { ready: false, missing: [!apiKey && 'RESEND_API_KEY', !from && 'WAITLIST_EMAIL_FROM'].filter(Boolean) };
  }
  try {
    secureUrl(siteUrl);
    secureUrl(logoUrl);
    if (!/^[^\r\n]+@[^\r\n]+\.[^\r\n]+>?$/.test(from)) throw new Error('Invalid sender');
    return { ready: true, missing: [], from, apiKey, siteUrl: siteUrl.replace(/\/$/, ''), logoUrl };
  } catch {
    return { ready: false, missing: ['invalid_sender_or_public_https_url'] };
  }
}

export function queueWaitlistConfirmationEmail(tx, db, {
  entryId,
  type,
  email,
  locale,
  recipientName = '',
  restaurantName = '',
  confirmToken,
  unsubscribeToken,
  eventKey,
}) {
  const jobId = createHash('sha256').update(`${entryId}:${eventKey}`).digest('hex').slice(0, 40);
  tx.create(db.collection(OUTBOX_COLLECTION).doc(jobId), {
    entryId,
    type,
    recipientEmail: email,
    locale,
    recipientName,
    restaurantName,
    confirmToken,
    unsubscribeToken,
    status: 'queued',
    attempts: 0,
    nextAttemptAt: Timestamp.fromMillis(0),
    createdAt: FieldValue.serverTimestamp(),
  });
  return jobId;
}

export async function deliverWaitlistEmails(db, env = process.env, fetchImpl = fetch, { now = Date.now } = {}) {
  const cfg = waitlistEmailConfiguration(env);
  if (!cfg.ready) return { delivered: 0, skipped: true, missing: cfg.missing };

  const query = db.collection(OUTBOX_COLLECTION).where('status', 'in', activeStatuses).limit(20);
  let delivered = 0, processed = 0, cursor;
  // Page past delayed jobs rather than repeatedly fetching the same first 20.
  // Bound each invocation's work without requiring a new composite index.
  for (let page = 0; page < 10 && processed < 20; page++) {
    const snap = await (cursor ? query.startAfter(cursor) : query).get();
    if (snap.empty) break;
    cursor = snap.docs.at(-1);
    for (const doc of snap.docs) {
      if (processed >= 20) break;
      const currentMs = now();
      const job = doc.data();
      const dueAt = data => data.status === 'sending'
        ? (data.leaseUntil?.toMillis?.() ?? ((data.updatedAt?.toMillis?.() ?? 0) + LEASE_MS))
        : (data.nextAttemptAt?.toMillis?.() ?? 0);
      if (dueAt(job) > currentMs) continue;
      const leaseId = randomUUID();

    // Claim job atomically
    const claimed = await db.runTransaction(async tx => {
      const fresh = await tx.get(doc.ref);
      const data = fresh.data();
      if (!data || !activeStatuses.includes(data.status) || dueAt(data) > currentMs) return null;
      const tokenValid = typeof data.confirmToken === 'string' && /^[a-f0-9]{64}$/.test(data.confirmToken);
      const entryValid = typeof data.entryId === 'string' && /^[A-Za-z0-9_-]{8,128}$/.test(data.entryId);
      const entry = entryValid ? (await tx.get(db.collection('waitlistEntries').doc(data.entryId))).data() : null;
      const token = tokenValid ? (await tx.get(db.collection('waitlistConfirmations').doc(
        createHash('sha256').update(data.confirmToken).digest('hex')))).data() : null;
      const scrub = { confirmToken: FieldValue.delete(), unsubscribeToken: FieldValue.delete(),
        leaseId: FieldValue.delete(), leaseUntil: FieldValue.delete(), updatedAt: FieldValue.serverTimestamp() };
      if (!entry || entry.status !== 'pending_confirmation' || entry.confirmationStatus !== 'pending' ||
          entry.email !== data.recipientEmail || `${entry.type}_confirm` !== data.type ||
          !token || token.entryId !== data.entryId || token.type !== entry.type || token.usedAt ||
          (token.expiresAt?.toMillis?.() ?? 0) <= currentMs) {
        tx.update(doc.ref, { ...scrub, status: 'cancelled', recipientEmail: FieldValue.delete(),
          recipientName: FieldValue.delete(), restaurantName: FieldValue.delete(), lastError: FieldValue.delete() });
        return null;
      }
      if ((data.attempts ?? 0) >= MAX_ATTEMPTS) {
        tx.update(doc.ref, { ...scrub, status: 'failed' });
        return null;
      }
      tx.update(doc.ref, {
        status: 'sending',
        leaseId,
        leaseUntil: Timestamp.fromMillis(currentMs + LEASE_MS),
        attempts: (data.attempts ?? 0) + 1,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return data;
    });

    if (!claimed) continue;
    processed += 1;
    const finalize = updates => db.runTransaction(async tx => {
      const fresh = await tx.get(doc.ref);
      if (fresh.get('status') !== 'sending' || fresh.get('leaseId') !== leaseId) return false;
      tx.update(doc.ref, { ...updates, leaseId: FieldValue.delete(), leaseUntil: FieldValue.delete(),
        updatedAt: FieldValue.serverTimestamp() });
      return true;
    });
    let failure = 'delivery_error';

    try {
      const confirmUrl = `${cfg.siteUrl}/confirm/?token=${encodeURIComponent(claimed.confirmToken)}`;
      const unsubscribeUrl = `${cfg.siteUrl}/unsubscribe/?token=${encodeURIComponent(claimed.unsubscribeToken)}`;
      const template = buildWaitlistEmailTemplate({
        type: claimed.type,
        locale: claimed.locale,
        recipientName: claimed.recipientName,
        restaurantName: claimed.restaurantName,
        confirmUrl,
        unsubscribeUrl,
        logoUrl: cfg.logoUrl,
      });

      const response = await fetchImpl(RESEND_ENDPOINT, {
        method: 'POST',
        signal: AbortSignal.timeout(30_000),
        headers: {
          Authorization: `Bearer ${cfg.apiKey}`,
          'Content-Type': 'application/json',
          'Idempotency-Key': `waitlist-${doc.id}`,
        },
        body: JSON.stringify({
          from: cfg.from,
          to: [claimed.recipientEmail],
          subject: template.subject,
          html: template.html,
          text: template.text,
        }),
      });

      if (!response.ok) {
        failure = `Resend HTTP ${response.status}`;
        throw new Error(failure);
      }

      const result = await response.json().catch(() => ({}));
      if (await finalize({
        status: 'sent',
        providerId: result?.id || null,
        sentAt: FieldValue.serverTimestamp(),
        // Scrub raw tokens from outbox after successful delivery
        confirmToken: FieldValue.delete(),
        unsubscribeToken: FieldValue.delete(),
        lastError: FieldValue.delete(),
      })) delivered += 1;
    } catch {
      const attempts = (claimed.attempts ?? 0) + 1;
      const backoffMs = Math.min(3600_000, 60_000 * Math.pow(2, attempts - 1));
      await finalize({
        status: attempts >= MAX_ATTEMPTS ? 'failed' : 'retry',
        lastError: failure,
        nextAttemptAt: Timestamp.fromMillis(now() + backoffMs),
        ...(attempts >= MAX_ATTEMPTS ? { confirmToken: FieldValue.delete(), unsubscribeToken: FieldValue.delete() } : {}),
      });
    }
    }
    if (snap.size < 20) break;
  }

  return { delivered, skipped: false };
}
