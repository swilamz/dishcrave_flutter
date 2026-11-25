import { createHash, randomUUID } from 'node:crypto';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { z } from 'zod';
import { canManageRestaurant } from './business_identity.js';
import { MediaError } from './config.js';

const recentSignInSeconds = 5 * 60;
const receiptLifetime = 30 * 24 * 60 * 60 * 1000;
const leaseDuration = 10 * 60 * 1000;
const receiptSchema = z.string().regex(/^[a-f0-9]{64}$/);
const requestSchema = z.strictObject({ confirm: z.literal(true), receipt: receiptSchema });
const statusSchema = z.strictObject({ receipt: receiptSchema });
const accountId = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
const jobsCollection = 'accountClosureJobs';
const receiptsCollection = 'accountClosureReceipts';

const receiptHash = secret => createHash('sha256').update(secret).digest('hex');
export const closureJob = (db, uid) => db.collection(jobsCollection).doc(uid);
const receiptDocument = (db, hash) => db.collection(receiptsCollection).doc(hash);

export async function isAccountClosing(db, uid, transaction) {
  const ref = closureJob(db, uid);
  const state = transaction ? await transaction.get(ref) : await ref.get();
  return state.exists;
}

export async function assertAccountActive(db, uid, transaction) {
  if (await isAccountClosing(db, uid, transaction)) {
    throw new MediaError(403, 'This account is closing.', 'account_closing');
  }
}

function parse(schema, input) {
  const result = schema.safeParse(input);
  if (!result.success) throw new MediaError(400, 'Check the account closure request.');
  return result.data;
}

function accountUid(actor) {
  const result = accountId.safeParse(actor?.uid);
  if (!result.success) throw new MediaError(401, 'Sign in to continue.');
  return result.data;
}

async function authUser(auth, uid) {
  try {
    return await auth.getUser(uid);
  } catch (error) {
    if (error.code === 'auth/user-not-found') return null;
    throw error;
  }
}

function matchingIdentity(account, job) {
  if (account && account.metadata.creationTime !== job.authCreationTime) {
    throw new MediaError(409, 'The authentication identity needs review.', 'closure_identity_changed');
  }
}

export function accountClosureService(db, auth, { now = Date.now } = {}) {
  return {
    assertActive: uid => assertAccountActive(db, uid),
    async preview(actor) {
      const uid = accountUid(actor);
      await assertAccountActive(db, uid);
      const restaurants = db.collection('restaurants');
      const [profile, memberships, owned] = await Promise.all([
        db.doc(`users/${uid}`).get(),
        restaurants.where('managerUids', 'array-contains', uid).limit(26).get(),
        restaurants.where('ownerUid', '==', uid).limit(26).get(),
      ]);
      const available = new Map([...memberships.docs, ...owned.docs].map(doc => [doc.id, doc.data()]));
      const rows = [...available.values()].filter(restaurant => canManageRestaurant(restaurant, uid) ||
        (restaurant.ownerUid === uid && restaurant.verificationStatus === 'approved'));
      return {
        accountKind: profile.get('accountKind') === 'business' ? 'business' : 'personal',
        managedRestaurants: rows.slice(0, 25).map(restaurant => ({
          name: typeof restaurant.name === 'string' ? restaurant.name.slice(0, 120) : '',
          needsManagementReview: restaurant.ownerUid === uid ||
            !restaurant.managerUids?.some(manager => manager !== uid),
        })),
        moreRestaurants: available.size > 25,
      };
    },
    async request(actor, body) {
      const uid = accountUid(actor);
      const { receipt } = parse(requestSchema, body);
      const serverTime = Math.floor(now() / 1000);
      if (!Number.isSafeInteger(actor.auth_time) || actor.auth_time > serverTime + 30 ||
          serverTime - actor.auth_time > recentSignInSeconds) {
        throw new MediaError(403, 'Confirm your sign-in to delete your account.', 'closure_recent_login');
      }
      const account = await authUser(auth, uid);
      if (account?.disabled !== false || !account.metadata?.creationTime) {
        throw new MediaError(401, 'Sign in to continue.');
      }
      const hash = receiptHash(receipt);
      const job = closureJob(db, uid);
      const statusRef = receiptDocument(db, hash);
      return db.runTransaction(async transaction => {
        const [existing, priorReceipt] = await transaction.getAll(job, statusRef);
        if (existing.exists) {
          if (existing.get('receiptHash') === hash && priorReceipt.exists) {
            return { receipt, status: priorReceipt.get('status') };
          }
          throw new MediaError(409, 'An account closure request already exists.', 'closure_in_progress');
        }
        if (priorReceipt.exists) throw new MediaError(409, 'Create a new confirmation receipt.', 'closure_receipt_conflict');
        transaction.create(job, {
          authCreationTime: account.metadata.creationTime,
          receiptHash: hash,
          status: 'requested',
          step: 'restrictAuthentication',
          consecutiveFailures: 0,
          requestedAt: FieldValue.serverTimestamp(),
          nextAttemptAt: Timestamp.fromMillis(now()),
        });
        transaction.create(statusRef, { status: 'requested' });
        return { receipt, status: 'requested' };
      });
    },
    async status(body) {
      const { receipt } = parse(statusSchema, body);
      const snapshot = await receiptDocument(db, receiptHash(receipt)).get();
      if (!snapshot.exists || snapshot.get('expiresAt')?.toMillis() <= now()) {
        throw new MediaError(404, 'This account closure receipt was not found.', 'closure_receipt_missing');
      }
      return { status: snapshot.get('status') };
    },
  };
}

// The restored database must already contain the independently preserved
// completion marker. This entry point is used by an isolated restore tool,
// never by the client API, and cannot create a closure for an ordinary UID.
export async function queueClosureReplay(db, auth, uid, now = Date.now()) {
  const ref = closureJob(db, parse(accountId, uid));
  const account = await authUser(auth, uid);
  return db.runTransaction(async transaction => {
    const snapshot = await transaction.get(ref);
    const job = snapshot.data();
    if (job?.replayOf && job?.nextAttemptAt) return job.status;
    if (job?.status !== 'completed' || !job.completedAt) {
      throw new MediaError(409, 'The restored project needs a trusted completion marker.');
    }
    const created = account ? Date.parse(account.metadata.creationTime) : null;
    if (account && (!Number.isFinite(created) || created > job.completedAt.toMillis())) {
      throw new MediaError(409, 'The restored Auth identity requires manual review.', 'closure_identity_changed');
    }
    transaction.set(ref, {
      replayOf: job.completedAt,
      authCreationTime: account?.metadata.creationTime ?? null,
      status: 'requested', step: 'restrictAuthentication', consecutiveFailures: 0,
      nextAttemptAt: Timestamp.fromMillis(now),
    });
    return 'requested';
  });
}

export function accountClosureWorker(db, auth, steps, {
  now = Date.now,
  inFlight = () => false,
  onFailure = () => {},
} = {}) {
  const operations = {
    restrictAuthentication: async (uid, job) => {
      const account = await authUser(auth, uid);
      matchingIdentity(account, job);
      if (account) {
        if (!account.disabled) await auth.updateUser(uid, { disabled: true });
        await auth.revokeRefreshTokens(uid);
      }
      return true;
    },
    awaitActiveRequests: async uid => !inFlight(uid),
    ...steps,
    deleteAuthentication: async (uid, job) => {
      const account = await authUser(auth, uid);
      matchingIdentity(account, job);
      if (account) {
        if (!account.disabled) throw new MediaError(409, 'The authentication restriction needs review.', 'closure_identity_changed');
        try {
          await auth.deleteUser(uid);
        } catch (error) {
          if (error.code !== 'auth/user-not-found') throw error;
        }
      }
      return true;
    },
  };
  const names = Object.keys(operations);
  let ticking = false;

  async function lease(ref) {
    return db.runTransaction(async transaction => {
      const snapshot = await transaction.get(ref);
      const job = snapshot.data();
      if (!job?.nextAttemptAt || job.nextAttemptAt.toMillis() > now()) return null;
      const leaseToken = randomUUID();
      transaction.update(ref, {
        leaseToken, status: 'processing',
        nextAttemptAt: Timestamp.fromMillis(now() + leaseDuration),
      });
      if (job.receiptHash && job.status !== 'processing') {
        transaction.update(receiptDocument(db, job.receiptHash), { status: 'processing' });
      }
      return { ...job, leaseToken };
    });
  }

  async function checkpoint(ref, job, done, error) {
    await db.runTransaction(async transaction => {
      const current = await transaction.get(ref);
      if (current.get('leaseToken') !== job.leaseToken) return;
      const receipt = job.receiptHash ? receiptDocument(db, job.receiptHash) : null;
      const failure = error?.errorCode === 'closure_identity_changed';
      if (failure) {
        transaction.update(ref, {
          status: 'failed', lastError: 'identity_changed', leaseToken: FieldValue.delete(),
          nextAttemptAt: FieldValue.delete(),
        });
        if (receipt) transaction.update(receipt, { status: 'failed' });
      } else if (error) {
        const attempts = (job.consecutiveFailures ?? 0) + 1;
        const delay = Math.min(60 * 60, 30 * 2 ** Math.min(attempts, 7));
        transaction.update(ref, {
          status: 'retrying', lastError: 'step_failed', consecutiveFailures: attempts,
          leaseToken: FieldValue.delete(), nextAttemptAt: Timestamp.fromMillis(now() + delay * 1000),
        });
        if (receipt) transaction.update(receipt, { status: 'retrying' });
      } else if (done && current.get('step') === 'deleteAuthentication') {
        // Retain only a tombstone for authorization and backup restore checks.
        // This deliberately drops the Auth timestamp, hash and progress data.
        transaction.set(ref, { status: 'completed', completedAt: job.replayOf ?? FieldValue.serverTimestamp() });
        if (receipt) transaction.set(receipt, { status: 'completed', expiresAt: Timestamp.fromMillis(now() + receiptLifetime) });
      } else {
        const next = done ? names[names.indexOf(job.step) + 1] : job.step;
        transaction.update(ref, {
          leaseToken: FieldValue.delete(), lastError: FieldValue.delete(), consecutiveFailures: 0,
          step: next, nextAttemptAt: Timestamp.fromMillis(now() + (job.step === 'awaitActiveRequests' && !done ? 1000 : 0)),
        });
      }
    });
  }

  return {
    async tick({ limit = 4, onlyUid } = {}) {
      if (ticking) return 0;
      ticking = true;
      try {
        const refs = onlyUid ? [closureJob(db, onlyUid)] : (await db.collection(jobsCollection)
          .where('nextAttemptAt', '<=', Timestamp.fromMillis(now())).orderBy('nextAttemptAt').limit(limit).get())
          .docs.map(record => record.ref);
        let processed = 0;
        for (const ref of refs) {
          const job = await lease(ref);
          if (!job) continue;
          let done = false;
          let error;
          try {
            done = await operations[job.step](ref.id, job);
            if (typeof done !== 'boolean') throw new TypeError('A closure step must report exhaustion.');
          } catch (failure) {
            error = failure;
            onFailure(job.step);
          }
          await checkpoint(ref, job, done, error);
          processed++;
        }
        return processed;
      } finally {
        ticking = false;
      }
    },
  };
}
