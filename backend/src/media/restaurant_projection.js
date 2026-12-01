import { FieldPath } from 'firebase-admin/firestore';
import { restaurantIdSchema } from './business_identity.js';
import { authenticatedRestaurant } from './public_discovery.js';

/** Refresh from current canonical state inside a transaction. Trigger event
 * snapshots can arrive out of order; never use them as projection input. */
export async function syncRestaurantProjection(db, rid) {
  restaurantIdSchema.parse(rid);
  const canonical = db.doc(`restaurants/${rid}`);
  const target = db.doc(`publicRestaurants/${rid}`);
  return db.runTransaction(async tx => {
    const snapshot = await tx.get(canonical);
    const projection = snapshot.exists ? authenticatedRestaurant(rid, snapshot.data()) : null;
    if (projection === null) {
      tx.delete(target);
      return false;
    }
    // Replace rather than merge: fields removed from canonical state or from
    // the allowlist must disappear from previously published projections.
    tx.set(target, projection);
    return true;
  });
}
export async function backfillRestaurantProjections(db, { apply = false, after } = {}) {
  const source = db.collection('restaurants').orderBy(FieldPath.documentId());
  const query = after ? source.startAfter(after) : source;
  const page = await query.limit(81).get();
  const docs = page.docs.slice(0, 80);
  let eligible = 0, updated = 0, invalid = 0;
  for (const doc of docs) {
    if (!restaurantIdSchema.safeParse(doc.id).success) {
      invalid++;
      continue;
    }
    if (authenticatedRestaurant(doc.id, doc.data()) !== null) eligible++;
    if (apply) {
      await syncRestaurantProjection(db, doc.id);
      updated++;
    }
  }
  return { scanned: docs.length, eligible, updated, invalid,
    next: page.size > 80 ? docs.at(-1).id : null };
}
