import { z } from 'zod';
import { MediaError } from './config.js';

export const restaurantIdSchema = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
export const optionalBusinessActor = restaurantIdSchema.nullable().optional();

export function isAvailableRestaurant(restaurant) {
  return !!restaurant &&
    (restaurant.suspended === false || restaurant.suspended == null) &&
    (restaurant.deleted === false || restaurant.deleted == null) &&
    restaurant.deletedAt == null &&
    !['suspended','deleted'].includes(restaurant.status) &&
    !['suspended','deleted'].includes(restaurant.verificationStatus);
}

export function isApprovedRestaurant(restaurant) {
  return isAvailableRestaurant(restaurant) &&
    restaurant.verificationStatus === 'approved';
}

export function isDiscoverableRestaurant(restaurant) {
  return isAvailableRestaurant(restaurant) &&
    !['pending', 'draft', 'rejected', 'changes_requested'].includes(restaurant.verificationStatus);
}

export function canManageRestaurant(restaurant, uid) {
  return isApprovedRestaurant(restaurant) &&
    Array.isArray(restaurant.managerUids) && restaurant.managerUids.includes(uid);
}

export async function managedRestaurantIds(db, uid, transaction) {
  const query = db.collection('restaurants').where('managerUids', 'array-contains', uid);
  const results = transaction ? await transaction.get(query) : await query.get();
  return results.docs
    .filter(doc => canManageRestaurant(doc.data(), uid))
    .map(doc => doc.id);
}

/**
 * Resolve a branded action against current authorization as part of the write
 * transaction. Omission is supported for older clients with a sole approved
 * business, but ambiguous and pending accounts cannot fall back to a person.
 */
export async function resolveBusinessActor(db, transaction, uid, profile, requestedId) {
  if (requestedId != null) {
    const id = restaurantIdSchema.parse(requestedId);
    const restaurant = await transaction.get(db.doc(`restaurants/${id}`));
    if (!canManageRestaurant(restaurant.data(), uid)) {
      throw new MediaError(403, 'Approved restaurant manager access required.');
    }
    return id;
  }
  if (profile?.accountKind !== 'business') return null;
  const ids = await managedRestaurantIds(db, uid, transaction);
  if (ids.length !== 1) {
    throw new MediaError(403, 'Select an approved restaurant to continue.');
  }
  return ids[0];
}

/** Existing lists and slots all store immutable media identifiers. */
export function restaurantMediaIds(data) {
  return [data?.logoId, data?.coverId, ...(data?.menuIds || []), ...(data?.photoIds || [])].filter(Boolean);
}

const optionalImage = z.string().uuid().nullable().optional();
export const restaurantMediaSchema = z.object({
  logoId: optionalImage,
  coverId: optionalImage,
  menuIds: z.array(z.string().uuid()).max(6).optional(),
  photoIds: z.array(z.string().uuid()).max(6).optional(),
}).strict().refine(data => Object.keys(data).length > 0);
