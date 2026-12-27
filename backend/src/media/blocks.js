import { createHash } from 'node:crypto';
import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { MediaError } from './config.js';
import { closureJob } from './account_closure.js';

const uidSchema = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
export const maximumBlocks = 500;

const directedBlock = (db, blocker, target) => db.doc(`users/${blocker}/blockedUsers/${target}`);
const hasPeer = (uid, target) => uid !== target && uidSchema.safeParse(target).success;
const cleanupCollection = 'blockNotificationCleanup';
const cleanupPage = 50;

export function followNotificationId(type, target, actor) {
  return createHash('sha256').update(`${type}:${target}:${actor}`).digest('hex');
}

/** Check both directed edges against the same snapshot as the interaction. */
export async function hasPersonalBlock(db, reader, uid, target) {
  if (!hasPeer(uid, target) || !uidSchema.safeParse(uid).success) return false;
  const edges = await reader.getAll(directedBlock(db, uid, target), directedBlock(db, target, uid));
  return edges.some(edge => edge.exists);
}

export async function assertPersonalInteraction(db, transaction, uid, target) {
  if (!hasPeer(uid, target)) return;
  const states = await transaction.getAll(directedBlock(db, uid, target),
    directedBlock(db, target, uid), closureJob(db, target));
  if (states.some(snapshot => snapshot.exists)) {
    throw new MediaError(403, 'This interaction is unavailable.', 'personal_interaction_unavailable');
  }
}

export async function eligibleNotificationRecipients(db, transaction, uid, recipients, preference) {
  const peers = [...new Set(recipients)].filter(target => hasPeer(uid, target));
  if (peers.length === 0) return [];
  const edges = await transaction.getAll(...peers.flatMap(target => [
    directedBlock(db, uid, target),
    directedBlock(db, target, uid),
    closureJob(db, target),
  ]));
  const accessible = peers.filter((_, index) => !edges[index * 3].exists && !edges[index * 3 + 1].exists && !edges[index * 3 + 2].exists);
  if (!preference || accessible.length === 0) return accessible;
  const preferences = await transaction.getAll(...accessible.map(target => db.doc(`users/${target}/preferences/notifications`)));
  return accessible.filter((_, index) => preferences[index].get(preference) !== false);
}

const decrement = (snapshot, field) => Math.max(0, (snapshot.data()?.[field] ?? 0) - 1);

function reconcileFollow(tx, following, follower, notice, unread) {
  if (following.exists) tx.delete(following.ref);
  if (follower.exists) tx.delete(follower.ref);
  if (notice.exists) {
    tx.delete(notice.ref);
    if (notice.data().read === false && unread.exists) {
      tx.update(unread.ref, { unread: decrement(unread, 'unread') });
    }
  }
}

function reconcileProfile(tx, profile, followed, follower) {
  if (!profile.exists) return;
  const counters = {};
  if (followed.exists) counters.followingCount = decrement(profile, 'followingCount');
  if (follower.exists) counters.followerCount = decrement(profile, 'followerCount');
  if (Object.keys(counters).length) tx.update(profile.ref, counters);
}

export function blockService(db) {
  return {
    async set(uid, target, body) {
      if (!uidSchema.safeParse(uid).success) throw new MediaError(401, 'Sign in to continue.');
      const parsed = z.strictObject({ blocked: z.boolean() }).safeParse(body);
      if (!parsed.success || !hasPeer(uid, target)) {
        throw new MediaError(400, 'Select another personal account.');
      }
      const { blocked } = parsed.data;
      const edge = directedBlock(db, uid, target);
      const state = db.doc(`users/${uid}/safetyState/blocks`);
      return db.runTransaction(async tx => {
        const [existing, quota] = await tx.getAll(edge, state);
        if (existing.exists === blocked) return { blocked };
        const count = quota.data()?.count ?? 0;
        const invalidate = () => {
          for (const member of [uid,target]) tx.set(db.doc('users/'+member+'/safetyState/visibility'),
            {updatedAt:FieldValue.serverTimestamp()});
        };
        if (!blocked) {
          invalidate();
          tx.delete(edge);
          tx.set(state, { count: Math.max(0, count - 1) });
          return { blocked };
        }
        if (count >= maximumBlocks) {
          throw new MediaError(409, 'Your blocked account list is full.', 'block_limit');
        }
        const source = `users/${uid}`;
        const destination = `users/${target}`;
        const [actor, person, closing, follows, reverse, followedBy, reverseBy,
          ownPublic, otherPublic, sentNotice, receivedNotice, ownUnread, otherUnread] = await tx.getAll(
          db.doc(source), db.doc(destination),
          closureJob(db, target),
          db.doc(`${source}/following/${target}`), db.doc(`${destination}/followers/${uid}`),
          db.doc(`${destination}/following/${uid}`), db.doc(`${source}/followers/${target}`),
          db.doc(`publicProfiles/${uid}`), db.doc(`publicProfiles/${target}`),
          db.doc(`${destination}/notifications/${followNotificationId('user', target, uid)}`),
          db.doc(`${source}/notifications/${followNotificationId('user', uid, target)}`),
          db.doc(`${source}/socialCounters/notifications`), db.doc(`${destination}/socialCounters/notifications`),
        );
        if (!actor.exists || !person.exists || closing.exists || person.data().accountKind === 'business') {
          throw new MediaError(404, 'This personal account is unavailable.', 'block_target_unavailable');
        }
        const profile = person.data();
        const name = typeof profile.displayName === 'string' ? profile.displayName.slice(0, 120) : '';
        const handle = typeof profile.handle === 'string' ? profile.handle.slice(0, 64) : '';
        invalidate();
        tx.create(edge, { name, handle, createdAt: FieldValue.serverTimestamp() });
        tx.set(state, { count: count + 1 });
        const pair = [uid, target].sort();
        const queueId = createHash('sha256').update(JSON.stringify(pair)).digest('hex');
        tx.set(db.collection(cleanupCollection).doc(queueId), {
          pair, queuedAt: FieldValue.serverTimestamp(),
        });
        reconcileFollow(tx, follows, reverse, sentNotice, otherUnread);
        reconcileFollow(tx, followedBy, reverseBy, receivedNotice, ownUnread);
        reconcileProfile(tx, ownPublic, follows, reverseBy);
        reconcileProfile(tx, otherPublic, followedBy, reverse);
        return { blocked };
      });
    },
    async reconcileNotifications() {
      const jobs = await db.collection(cleanupCollection).orderBy('queuedAt').limit(12).get();
      for (const job of jobs.docs) {
        await db.runTransaction(async tx => {
          const pending = await tx.get(job.ref);
          if (!pending.exists) return;
          const [first, second] = pending.data().pair;
          if (!await hasPersonalBlock(db, tx, first, second)) {
            tx.delete(job.ref);
            return;
          }
          const directions = [[first, second], [second, first]];
          const [groups, counters] = await Promise.all([
            Promise.all(directions.map(([owner, actor]) => tx.get(
              db.collection(`users/${owner}/notifications`).where('actorUid', '==', actor)
                .where('read', '==', false).limit(cleanupPage),
            ))),
            tx.getAll(...directions.map(([owner]) => db.doc(`users/${owner}/socialCounters/notifications`))),
          ]);
          groups.forEach((group, index) => {
            const counter = counters[index];
            for (const notice of group.docs) tx.update(notice.ref, { read: true });
            if (group.size && counter.exists) {
              tx.update(counter.ref, { unread: Math.max(0, (counter.get('unread') ?? 0) - group.size) });
            }
          });
          if (groups.every(group => group.size < cleanupPage)) tx.delete(job.ref);
          else tx.update(job.ref, { queuedAt: FieldValue.serverTimestamp() });
        });
      }
    },
  };
}
