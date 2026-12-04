import { createHash } from 'node:crypto';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';

const RATE_LIMIT_COLLECTION = 'waitlistRateLimits';

export function hashClientIp(ip) {
  const raw = typeof ip === 'string' && ip.trim() ? ip.trim() : 'unknown';
  return createHash('sha256').update(`waitlist-ip:${raw}`).digest('hex').slice(0, 32);
}

/**
 * Distributed fixed-window rate limiter backed by Firestore transactions.
 * Works across multiple horizontally-scaled Cloud Function instances.
 */
export async function checkRateLimit(db, {
  scope,
  clientIp,
  maxRequests = 10,
  windowMs = 60_000,
  now = Date.now,
}) {
  const currentMs = now();
  const windowId = Math.floor(currentMs / windowMs);
  const ipHash = hashClientIp(clientIp);
  const docId = `${scope}_${ipHash}_${windowId}`;
  const ref = db.collection(RATE_LIMIT_COLLECTION).doc(docId);

  const allowed = await db.runTransaction(async tx => {
    const snap = await tx.get(ref);
    const count = snap.exists ? (snap.data()?.count ?? 0) : 0;
    if (count >= maxRequests) {
      return false;
    }
    tx.set(ref, {
      scope,
      ipHash,
      windowId,
      count: count + 1,
      expiresAt: Timestamp.fromMillis((windowId + 2) * windowMs),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });
    return true;
  });

  return {
    allowed,
    retryAfterSeconds: Math.max(1, Math.ceil(((windowId + 1) * windowMs - currentMs) / 1000)),
  };
}
