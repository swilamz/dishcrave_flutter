import { AggregateField } from 'firebase-admin/firestore';
import { isDiscoverableRestaurant, restaurantIdSchema } from './business_identity.js';
import { MediaError } from './config.js';
import { checkedCustomerRating, fromDistribution } from './customer_rating.js';
import { authenticatedRestaurant, customerMenuItems } from './public_discovery.js';

const fields = { count: AggregateField.count(), sum: AggregateField.sum('rating') };

export async function customerReviewSummary(db, restaurantId, itemId) {
  restaurantIdSchema.parse(restaurantId);
  if (itemId !== undefined) restaurantIdSchema.parse(itemId);
  const restaurant = db.doc(`restaurants/${restaurantId}`);
  return db.runTransaction(async tx => {
    const listing = (await tx.get(restaurant)).data();
    if (!isDiscoverableRestaurant(listing) ||
        (itemId !== undefined && !customerMenuItems(listing).some(item => item.id === itemId))) {
      throw new MediaError(404, 'Reviews are unavailable.', 'review_summary_unavailable');
    }
    if (itemId !== undefined) return readCustomerItemRating(tx, restaurant, itemId);
    // A small legacy listing can be summarized exactly without composite indexes.
    // On overflow use the indexed aggregate over the full collection.
    const limit = 11;
    const sample = await tx.get(restaurant.collection('reviews').select('rating', 'authorRestaurantId').limit(limit));
    if (sample.size === limit) return readCustomerRating(tx, restaurant);
    const buckets = [0, 0, 0, 0, 0];
    for (const row of sample.docs) adjust(buckets, row.data(), 1);
    return fromDistribution(buckets);
  }, { readOnly: true });
}

export async function readCustomerItemRating(tx, restaurant, itemId) {
  const source = restaurant.collection('menuItemReviews').where('itemId', '==', itemId);
  const valid = source.where('rating', '>=', 1).where('rating', '<=', 5).orderBy('rating');
  // The total includes early customer records without an authorRestaurantId.
  // Subtract every non-null business attribution at the same read snapshot.
  const [total, other] = await Promise.all([
    tx.get(valid.aggregate(fields)),
    tx.get(valid.where('authorRestaurantId', '!=', null).orderBy('authorRestaurantId').aggregate(fields)),
  ]);
  const count = total.data().count - other.data().count;
  if (count === 0) return { count: 0, average: null };
  const average = (total.data().sum - other.data().sum) / count;
  if (!Number.isSafeInteger(count) || count < 0 || !Number.isFinite(average) || average < 1 || average > 5) {
    throw new MediaError(503, 'Cannot summarize reviews right now.');
  }
  return { count, average };
}

// This indexed audit also initializes the first write for legacy restaurants.
// Equality excludes fractional and malformed ratings. Counting all minus
// attributed records retains older customers with a missing attribution field.
export async function readCustomerRating(tx, restaurant) {
  const distribution = await Promise.all([1, 2, 3, 4, 5].map(async stars => {
    const rows = restaurant.collection('reviews').where('rating', '==', stars);
    const [all, attributed] = await Promise.all([
      tx.get(rows.count()),
      tx.get(rows.where('authorRestaurantId', '!=', null).count()),
    ]);
    return all.data().count - attributed.data().count;
  }));
  const rating = fromDistribution(distribution);
  if (!rating) throw new MediaError(503, 'Cannot summarize reviews right now.');
  return rating;
}

function adjust(buckets, review, delta) {
  if (review?.authorRestaurantId == null && Number.isInteger(review?.rating) &&
      review.rating >= 1 && review.rating <= 5) buckets[review.rating - 1] += delta;
}

// Every writer first reads the canonical parent, serializing concurrent changes.
// Return the write phase separately for migrations touching multiple parents.
export async function planRatingChange(db, tx, listing, removed, added = []) {
  if (!listing.exists) return () => {};
  const stored = checkedCustomerRating(listing.get('customerRating'));
  const { distribution } = stored ?? await readCustomerRating(tx, listing.ref);
  for (const review of removed) adjust(distribution, review, -1);
  for (const review of added) adjust(distribution, review, 1);
  const customerRating = fromDistribution(distribution);
  if (!customerRating) throw new MediaError(409, 'Reconcile restaurant ratings before proceeding.');
  const target = db.collection('publicRestaurants').doc(listing.id);
  const projection = authenticatedRestaurant(listing.id, { ...listing.data(), customerRating });
  return () => {
    tx.update(listing.ref, { customerRating });
    if (projection) tx.set(target, projection);
    else tx.delete(target);
  };
}
