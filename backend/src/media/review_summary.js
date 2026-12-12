import { AggregateField } from 'firebase-admin/firestore';
import { isDiscoverableRestaurant, restaurantIdSchema } from './business_identity.js';
import { MediaError } from './config.js';
import { customerMenuItems } from './public_discovery.js';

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
    const source = itemId === undefined
      ? restaurant.collection('reviews')
      : restaurant.collection('menuItemReviews').where('itemId', '==', itemId);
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
  }, { readOnly: true });
}
