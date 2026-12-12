import { createHash } from 'node:crypto';
import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { MediaError } from './config.js';
import { isDiscoverableRestaurant, optionalBusinessActor, resolveBusinessActor } from './business_identity.js';
import { assertContentWritable } from './moderation_state.js';

const identifier = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
export const itemReviewSchema = z.object({
  rating: z.number().int().min(1).max(5),
  text: z.string().trim().max(2000).default(''),
  expectedRevision: z.number().int().min(0),
  requestId: z.string().regex(/^[A-Za-z0-9_-]{8,100}$/),
  authorRestaurantId: optionalBusinessActor,
}).strict();
export const itemReviewId = (itemId, uid) => createHash('sha256').update(`${itemId}:${uid}`).digest('hex');

export function updateItemRating(tx, restaurant, stats, itemId, previous, next) {
  const delta = Number(next != null) - Number(previous != null);
  const score = (next ?? 0) - (previous ?? 0);
  const count = Math.max(0, (stats.get('count') || 0) + delta);
  const sum = Math.max(0, (stats.get('sum') || 0) + score);
  tx.set(stats.ref, { itemId, count, sum, average: count ? sum / count : null,
    updatedAt: FieldValue.serverTimestamp() });
  const itemReviewCount = Math.max(0, (restaurant.get('itemReviewCount') || 0) + delta);
  const itemRatingSum = Math.max(0, (restaurant.get('itemRatingSum') || 0) + score);
  tx.update(restaurant.ref, {
    itemReviewCount, itemRatingSum,
    itemRatingAverage: itemReviewCount ? itemRatingSum / itemReviewCount : null,
  });
}

/** One authoritative review per Firebase UID and menu item. Counters and the
 * review are committed together; retries cannot increment a second time. */
export function itemReviewService(db, { now = Date.now } = {}) {
  return async (uid, rid, itemId, input, remove = false) => {
    identifier.parse(uid); identifier.parse(rid); identifier.parse(itemId);
    const data = remove
      ? z.object({expectedRevision:z.number().int().min(1)}).strict().parse(input)
      : itemReviewSchema.parse(input);
    const root = db.doc(`restaurants/${rid}`);
    const ref = root.collection('menuItemReviews').doc(itemReviewId(itemId, uid));
    const stats = root.collection('menuItemStats').doc(itemId);
    return db.runTransaction(async tx => {
      const [restaurant, prior, aggregate, profile] = await Promise.all([
        tx.get(root), tx.get(ref), tx.get(stats), tx.get(db.doc(`users/${uid}`)),
      ]);
      if (!isDiscoverableRestaurant(restaurant.data()) || !profile.exists) throw new MediaError(404, 'Restaurant or account unavailable.');
      await assertContentWritable(db, tx, ref);
      if ((restaurant.data().managerUids || []).includes(uid) || restaurant.data().ownerUid === uid) {
        throw new MediaError(403, 'You cannot review your own restaurant.');
      }
      if (!remove && !(restaurant.data().menuItems || []).some(item => item.id === itemId)) {
        throw new MediaError(404, 'This menu item is no longer available.');
      }
      const old = prior.data();
      if (old?.authorRestaurantId && data.authorRestaurantId!=null && old.authorRestaurantId!==data.authorRestaurantId) {
        throw new MediaError(409,'The review author cannot change.');
      }
      const authorRestaurantId=(!remove||old?.authorRestaurantId)
        ? await resolveBusinessActor(db,tx,uid,profile.data(),old?.authorRestaurantId??data.authorRestaurantId)
        : null;
      if (!remove && old?.requestId === data.requestId) {
        if (old.rating !== data.rating || old.text !== data.text || (old.authorRestaurantId??null)!==authorRestaurantId) throw new MediaError(409, 'Review retry does not match.');
        return {saved:true, revision:old.revision};
      }
      if (remove && !old) return {deleted:true};
      if ((old?.revision || 0) !== data.expectedRevision) throw new MediaError(409, 'Your review changed. Reopen it before saving.');
      if (!remove && old?.updatedAt && now() - old.updatedAt.toMillis() < 5000) {
        throw new MediaError(429, 'Wait a moment before updating your review again.');
      }
      updateItemRating(tx, restaurant, aggregate, itemId, old?.rating, remove ? null : data.rating);
      if (remove) { tx.delete(ref); return {deleted:true}; }
      const revision = (old?.revision || 0) + 1;
      tx.set(ref, {uid, restaurantId:rid, itemId, rating:data.rating, text:data.text,
        ...(authorRestaurantId ? {authorRestaurantId} : {name:String(profile.data().displayName || 'Food lover').slice(0,120)}),
        revision, requestId:data.requestId, createdAt:old?.createdAt || FieldValue.serverTimestamp(),
        updatedAt:FieldValue.serverTimestamp()});
      return {saved:true, revision};
    });
  };
}
