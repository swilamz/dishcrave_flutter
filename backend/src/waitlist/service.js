import { randomBytes, randomUUID } from 'node:crypto';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import {
  businessRegistrationSchema,
  consumerProfileUpdateSchema,
  consumerRegistrationSchema,
  dedupKeyFor,
  sha256Hex,
  tokenActionSchema,
} from './validation.js';
import { queueWaitlistConfirmationEmail } from './emails.js';

const ENTRIES_COLLECTION = 'waitlistEntries';
const DEDUP_COLLECTION = 'waitlistDeduplication';
const CONFIRMATIONS_COLLECTION = 'waitlistConfirmations';
const UNSUBSCRIBES_COLLECTION = 'waitlistUnsubscribes';
const FOLLOWUPS_COLLECTION = 'waitlistFollowUps';

const CONFIRM_TTL_MS = 48 * 60 * 60 * 1000; // 48 hours
const FOLLOWUP_TTL_MS = 15 * 60 * 1000; // 15 minutes
const RESEND_COOLDOWN_MS = 15 * 60 * 1000; // 15 minutes

export class WaitlistError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

function parseInput(schema, payload) {
  const result = schema.safeParse(payload);
  if (!result.success) {
    throw new WaitlistError(400, 'invalid_input', 'Please check the submitted fields and try again.');
  }
  return result.data;
}

function randomTokenHex() {
  return randomBytes(32).toString('hex');
}

/**
 * Registers a consumer on the waitlist with transactional deduplication,
 * anti-enumeration response, and double opt-in confirmation token.
 */
export async function registerConsumer(db, payload, { now = Date.now, source = 'website' } = {}) {
  const data = parseInput(consumerRegistrationSchema, payload);
  if (data.honeypot && data.honeypot.trim().length > 0) {
    // Silent bot acceptance without storing data
    return {
      accepted: true,
      confirmationRequired: true,
      followUpToken: randomTokenHex(),
    };
  }

  const currentMs = now();
  const dedupKey = dedupKeyFor('consumer', data.email);
  const dedupRef = db.collection(DEDUP_COLLECTION).doc(dedupKey);
  const dummyFollowUp = randomTokenHex();

  return db.runTransaction(async tx => {
    const existingDedup = await tx.get(dedupRef);
    if (existingDedup.exists) {
      const entryId = existingDedup.data()?.entryId;
      if (entryId) {
        const entryRef = db.collection(ENTRIES_COLLECTION).doc(entryId);
        const entrySnap = await tx.get(entryRef);
        const entry = entrySnap.data();
        // Only resend confirmation if still pending_confirmation and outside cooldown.
        // Never resend welcome/confirmation emails for already confirmed/registered/unsubscribed users.
        if (entry && entry.status === 'pending_confirmation' && entry.confirmationStatus === 'pending') {
          const lastSent = entry.lastConfirmationSentAt?.toMillis?.() ?? 0;
          if (currentMs - lastSent >= RESEND_COOLDOWN_MS) {
            const confirmToken = randomTokenHex();
            const unsubToken = randomTokenHex();
            tx.set(db.collection(CONFIRMATIONS_COLLECTION).doc(sha256Hex(confirmToken)), {
              entryId,
              type: 'consumer',
              createdAt: FieldValue.serverTimestamp(),
              expiresAt: Timestamp.fromMillis(currentMs + CONFIRM_TTL_MS),
              usedAt: null,
            });
            tx.set(db.collection(UNSUBSCRIBES_COLLECTION).doc(sha256Hex(unsubToken)), {
              entryId,
              createdAt: FieldValue.serverTimestamp(),
            });
            tx.update(entryRef, {
              lastConfirmationSentAt: Timestamp.fromMillis(currentMs),
              updatedAt: FieldValue.serverTimestamp(),
            });
            queueWaitlistConfirmationEmail(tx, db, {
              entryId,
              type: 'consumer_confirm',
              email: entry.email,
              locale: data.locale || entry.locale || 'en',
              recipientName: entry.firstName || '',
              confirmToken,
              unsubscribeToken: unsubToken,
              eventKey: `resend-${Math.floor(currentMs / RESEND_COOLDOWN_MS)}`,
            });
          }
        }
      }
      // Identical response shape to prevent email enumeration
      return {
        accepted: true,
        confirmationRequired: true,
        followUpToken: dummyFollowUp,
      };
    }

    const entryId = randomUUID();
    const confirmToken = randomTokenHex();
    const unsubToken = randomTokenHex();
    const followUpToken = randomTokenHex();

    tx.create(db.collection(ENTRIES_COLLECTION).doc(entryId), {
      type: 'consumer',
      email: data.email,
      normalizedEmail: data.email,
      dedupKey,
      firstName: data.firstName || '',
      city: data.city || '',
      platform: data.platform || '',
      status: 'pending_confirmation',
      confirmationStatus: 'pending',
      invitationStatus: 'not_invited',
      locale: data.locale,
      marketingConsent: Boolean(data.marketingConsent),
      source: data.source || source,
      lastConfirmationSentAt: Timestamp.fromMillis(currentMs),
      confirmedAt: null,
      unsubscribedAt: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });

    tx.create(dedupRef, {
      entryId,
      type: 'consumer',
      createdAt: FieldValue.serverTimestamp(),
    });

    tx.create(db.collection(CONFIRMATIONS_COLLECTION).doc(sha256Hex(confirmToken)), {
      entryId,
      type: 'consumer',
      createdAt: FieldValue.serverTimestamp(),
      expiresAt: Timestamp.fromMillis(currentMs + CONFIRM_TTL_MS),
      usedAt: null,
    });

    tx.create(db.collection(UNSUBSCRIBES_COLLECTION).doc(sha256Hex(unsubToken)), {
      entryId,
      createdAt: FieldValue.serverTimestamp(),
    });

    tx.create(db.collection(FOLLOWUPS_COLLECTION).doc(sha256Hex(followUpToken)), {
      entryId,
      expiresAt: Timestamp.fromMillis(currentMs + FOLLOWUP_TTL_MS),
      usedAt: null,
    });

    queueWaitlistConfirmationEmail(tx, db, {
      entryId,
      type: 'consumer_confirm',
      email: data.email,
      locale: data.locale,
      recipientName: data.firstName || '',
      confirmToken,
      unsubscribeToken: unsubToken,
      eventKey: 'initial',
    });

    return {
      accepted: true,
      confirmationRequired: true,
      followUpToken,
    };
  });
}

/**
 * Allows optional post-registration profile enrichment (firstName, city, platform)
 * using the short-lived opaque followUpToken without exposing email or enabling enumeration.
 */
export async function updateConsumerOptionalProfile(db, payload, { now = Date.now } = {}) {
  const data = parseInput(consumerProfileUpdateSchema, payload);
  const currentMs = now();
  const followUpRef = db.collection(FOLLOWUPS_COLLECTION).doc(sha256Hex(data.followUpToken));

  return db.runTransaction(async tx => {
    const snap = await tx.get(followUpRef);
    if (!snap.exists) {
      return { updated: true };
    }
    const followUp = snap.data();
    const expiresMs = followUp?.expiresAt?.toMillis?.() ?? 0;
    if (followUp.usedAt || expiresMs <= currentMs) {
      return { updated: true };
    }

    const entryRef = db.collection(ENTRIES_COLLECTION).doc(followUp.entryId);
    const entrySnap = await tx.get(entryRef);
    if (entrySnap.exists && entrySnap.get('type') === 'consumer' && entrySnap.get('status') !== 'unsubscribed') {
      const updates = { updatedAt: FieldValue.serverTimestamp() };
      if (data.firstName !== undefined) updates.firstName = data.firstName;
      if (data.city !== undefined) updates.city = data.city;
      if (data.platform !== undefined) updates.platform = data.platform;
      tx.update(entryRef, updates);
    }
    tx.update(followUpRef, { usedAt: FieldValue.serverTimestamp() });
    return { updated: true };
  });
}

/**
 * Registers a restaurant/business interest entry independently of consumer waitlist
 * and strictly isolated from DishCrave's verified restaurant ownership records.
 */
export async function registerBusiness(db, payload, { now = Date.now, source = 'website_business' } = {}) {
  const data = parseInput(businessRegistrationSchema, payload);
  if (data.honeypot && data.honeypot.trim().length > 0) {
    return { accepted: true, confirmationRequired: true };
  }

  const currentMs = now();
  const dedupKey = dedupKeyFor('business', data.email);
  const dedupRef = db.collection(DEDUP_COLLECTION).doc(dedupKey);

  return db.runTransaction(async tx => {
    const existingDedup = await tx.get(dedupRef);
    if (existingDedup.exists) {
      const entryId = existingDedup.data()?.entryId;
      if (entryId) {
        const entryRef = db.collection(ENTRIES_COLLECTION).doc(entryId);
        const entrySnap = await tx.get(entryRef);
        const entry = entrySnap.data();
        if (entry && entry.status === 'pending_confirmation' && entry.confirmationStatus === 'pending') {
          const lastSent = entry.lastConfirmationSentAt?.toMillis?.() ?? 0;
          if (currentMs - lastSent >= RESEND_COOLDOWN_MS) {
            const confirmToken = randomTokenHex();
            const unsubToken = randomTokenHex();
            tx.set(db.collection(CONFIRMATIONS_COLLECTION).doc(sha256Hex(confirmToken)), {
              entryId,
              type: 'business',
              createdAt: FieldValue.serverTimestamp(),
              expiresAt: Timestamp.fromMillis(currentMs + CONFIRM_TTL_MS),
              usedAt: null,
            });
            tx.set(db.collection(UNSUBSCRIBES_COLLECTION).doc(sha256Hex(unsubToken)), {
              entryId,
              createdAt: FieldValue.serverTimestamp(),
            });
            tx.update(entryRef, {
              lastConfirmationSentAt: Timestamp.fromMillis(currentMs),
              updatedAt: FieldValue.serverTimestamp(),
            });
            queueWaitlistConfirmationEmail(tx, db, {
              entryId,
              type: 'business_confirm',
              email: entry.email,
              locale: data.locale || entry.locale || 'en',
              recipientName: entry.contactName || '',
              restaurantName: entry.restaurantName || '',
              confirmToken,
              unsubscribeToken: unsubToken,
              eventKey: `resend-${Math.floor(currentMs / RESEND_COOLDOWN_MS)}`,
            });
          }
        }
      }
      return { accepted: true, confirmationRequired: true };
    }

    const entryId = randomUUID();
    const confirmToken = randomTokenHex();
    const unsubToken = randomTokenHex();

    tx.create(db.collection(ENTRIES_COLLECTION).doc(entryId), {
      type: 'business',
      email: data.email,
      normalizedEmail: data.email,
      dedupKey,
      restaurantName: data.restaurantName,
      contactName: data.contactName,
      phone: data.phone || '',
      city: data.city,
      role: data.role,
      branchCount: data.branchCount ?? null,
      websiteOrSocial: data.websiteOrSocial || '',
      // Explicitly never grants ownership or verified status
      verificationAccess: 'none',
      status: 'pending_confirmation',
      confirmationStatus: 'pending',
      invitationStatus: 'not_invited',
      locale: data.locale,
      marketingConsent: Boolean(data.marketingConsent),
      source: data.source || source,
      lastConfirmationSentAt: Timestamp.fromMillis(currentMs),
      confirmedAt: null,
      unsubscribedAt: null,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });

    tx.create(dedupRef, {
      entryId,
      type: 'business',
      createdAt: FieldValue.serverTimestamp(),
    });

    tx.create(db.collection(CONFIRMATIONS_COLLECTION).doc(sha256Hex(confirmToken)), {
      entryId,
      type: 'business',
      createdAt: FieldValue.serverTimestamp(),
      expiresAt: Timestamp.fromMillis(currentMs + CONFIRM_TTL_MS),
      usedAt: null,
    });

    tx.create(db.collection(UNSUBSCRIBES_COLLECTION).doc(sha256Hex(unsubToken)), {
      entryId,
      createdAt: FieldValue.serverTimestamp(),
    });

    queueWaitlistConfirmationEmail(tx, db, {
      entryId,
      type: 'business_confirm',
      email: data.email,
      locale: data.locale,
      recipientName: data.contactName,
      restaurantName: data.restaurantName,
      confirmToken,
      unsubscribeToken: unsubToken,
      eventKey: 'initial',
    });

    return { accepted: true, confirmationRequired: true };
  });
}

export async function confirmWaitlistToken(db, payload, { now = Date.now } = {}) {
  const { token } = parseInput(tokenActionSchema, payload);
  const currentMs = now();
  const tokenRef = db.collection(CONFIRMATIONS_COLLECTION).doc(sha256Hex(token));

  return db.runTransaction(async tx => {
    const snap = await tx.get(tokenRef);
    if (!snap.exists) {
      throw new WaitlistError(404, 'token_invalid', 'This confirmation link is invalid or has expired.');
    }
    const record = snap.data();
    if (record.usedAt) {
      throw new WaitlistError(409, 'token_used', 'This confirmation link has already been used.');
    }
    const expiresMs = record.expiresAt?.toMillis?.() ?? 0;
    if (expiresMs <= currentMs) {
      throw new WaitlistError(410, 'token_expired', 'This confirmation link has expired. Please register again.');
    }

    const entryRef = db.collection(ENTRIES_COLLECTION).doc(record.entryId);
    const entrySnap = await tx.get(entryRef);
    if (!entrySnap.exists) {
      throw new WaitlistError(404, 'token_invalid', 'This registration could not be found.');
    }
    const entry = entrySnap.data();
    if (entry.type !== record.type || entry.status === 'unsubscribed') {
      throw new WaitlistError(409, 'token_invalid', 'This registration is no longer awaiting confirmation.');
    }
    if (entry.confirmationStatus === 'confirmed') {
      throw new WaitlistError(409, 'token_used', 'This confirmation link has already been used.');
    }
    tx.update(tokenRef, { usedAt: FieldValue.serverTimestamp() });
    tx.update(entryRef, {
      confirmationStatus: 'confirmed',
      confirmedAt: FieldValue.serverTimestamp(),
      status: entry.status === 'pending_confirmation' ? 'registered' : entry.status,
      updatedAt: FieldValue.serverTimestamp(),
    });

    return { confirmed: true, type: record.type };
  });
}

export async function unsubscribeWaitlistToken(db, payload) {
  const { token } = parseInput(tokenActionSchema, payload);
  const unsubRef = db.collection(UNSUBSCRIBES_COLLECTION).doc(sha256Hex(token));

  return db.runTransaction(async tx => {
    const snap = await tx.get(unsubRef);
    if (!snap.exists) {
      throw new WaitlistError(404, 'token_invalid', 'This unsubscribe link is invalid.');
    }
    const { entryId } = snap.data();
    const entryRef = db.collection(ENTRIES_COLLECTION).doc(entryId);
    const entrySnap = await tx.get(entryRef);
    if (entrySnap.exists && entrySnap.get('status') !== 'unsubscribed') {
      tx.update(entryRef, {
        status: 'unsubscribed',
        marketingConsent: false,
        unsubscribedAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
    return { unsubscribed: true };
  });
}
