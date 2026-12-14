import { readCustomerRating } from './review_summary.js';
import { isDeepStrictEqual } from 'node:util';
import { FieldPath } from 'firebase-admin/firestore';
import { restaurantIdSchema } from './business_identity.js';
import { authenticatedRestaurant } from './public_discovery.js';

async function compareProjection(db, rid, { apply, orphansOnly = false, ratings = false }) {
  const source = db.doc(`restaurants/${rid}`);
  const target = db.doc(`publicRestaurants/${rid}`);
  const compare = async (tx) => {
    const [canonical, current] = await tx.getAll(source, target);
    if (orphansOnly && canonical.exists) return { action: 'skip', ratingChanged: false };
    const data = canonical.data();
    let ratingChanged = false;
    if (ratings && canonical.exists && !orphansOnly) {
      const customerRating = await readCustomerRating(tx, source);
      ratingChanged = !isDeepStrictEqual(data.customerRating, customerRating);
      data.customerRating = customerRating;
      if (apply && ratingChanged) tx.update(source, { customerRating });
    }
    const expected = canonical.exists ? authenticatedRestaurant(rid, data) : null;
    const result = action => ({ action, ratingChanged });
    if (expected === null) {
      if (!current.exists) return result('absent');
      if (apply) tx.delete(target);
      return result('remove');
    }
    if (current.exists && isDeepStrictEqual(expected, current.data())) return result('unchanged');
    if (apply) tx.set(target, expected);
    return result(current.exists ? 'replace' : 'create');
  };
  return apply ? db.runTransaction(compare) : db.runTransaction(compare, { readOnly: true });
}

/** Compare both records at the same snapshot and replace the whole allowlist.
 * The transaction re-reads canonical state even for delayed trigger events. */
export async function syncRestaurantProjection(db, rid) {
  restaurantIdSchema.parse(rid);
  const { action: result } = await compareProjection(db, rid, { apply: true });
  return result !== 'remove' && result !== 'absent';
}

export async function backfillRestaurantProjections(db, {
  apply = false, after, orphansOnly = false, ratings = false,
} = {}) {
  const collection = orphansOnly ? 'publicRestaurants' : 'restaurants';
  const source = db.collection(collection).orderBy(FieldPath.documentId()).select();
  const query = after ? source.startAfter(after) : source;
  const page = await query.limit(81).get();
  const docs = page.docs.slice(0, 80);
  const counts = { create: 0, replace: 0, remove: 0, unchanged: 0, absent: 0, skip: 0 };
  let invalid = 0, ratingChanges = 0;
  for (const doc of docs) {
    if (!restaurantIdSchema.safeParse(doc.id).success) {
      invalid++;
      continue;
    }
    const { action, ratingChanged } = await compareProjection(db, doc.id, { apply, orphansOnly, ratings });
    counts[action]++;
    if (ratingChanged) ratingChanges++;
  }
  return {
    scanned: docs.length, eligible: counts.create + counts.replace + counts.unchanged,
    updated: apply ? counts.create + counts.replace + counts.remove : 0,
    ...(ratings ? { ratingChanges } : {}),
    invalid, ...counts, next: page.size > 80 ? docs.at(-1).id : null,
  };
}
