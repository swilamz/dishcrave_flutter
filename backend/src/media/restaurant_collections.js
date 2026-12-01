import { FieldPath, FieldValue, Timestamp } from 'firebase-admin/firestore';
import { z } from 'zod';
import { assertAccountActive } from './account_closure.js';
import { isDiscoverableRestaurant, restaurantIdSchema } from './business_identity.js';
import { MediaError } from './config.js';

const collectionId = z.string().regex(/^[A-Za-z0-9_-]{20,64}$/);
const name = z.string().trim().min(1).max(70).refine(value => !/[\p{Cc}\p{Cf}]/u.test(value));
const revision = z.number().int().positive().max(Number.MAX_SAFE_INTEGER);
const cursorPattern = /^(\d{1,12})\.(\d{1,9})\.([A-Za-z0-9_-]{20,64})$/;
const listSchema = z.strictObject({ after: z.string().regex(cursorPattern).optional() });
const createSchema = z.strictObject({ id: collectionId, name });
const editSchema = z.discriminatedUnion('action', [
  z.strictObject({ action: z.literal('rename'), expectedRevision: revision, name }),
  z.strictObject({ action: z.literal('add'), expectedRevision: revision, restaurantId: restaurantIdSchema }),
  z.strictObject({ action: z.literal('remove'), expectedRevision: revision, restaurantId: restaurantIdSchema }),
]);
const deleteSchema = z.strictObject({ expectedRevision: revision });
const maxItems = 100;
const pageSize = 20;

function ownerCollections(db, uid) {
  if (!uid) throw new MediaError(401, 'Sign in to manage saved places.');
  return db.collection(`users/${restaurantIdSchema.parse(uid)}/restaurantCollections`);
}

const deletedCollection = (db, uid, id) => db.doc(`users/${uid}/restaurantCollectionTombstones/${id}`);

function notifyChanges(db, tx, uid) {
  tx.set(db.doc(`users/${uid}/socialCounters/restaurantCollections`), {
    revision: FieldValue.increment(1),
  }, { merge: true });
}

function summary(doc) {
  return { id: doc.id, name: doc.get('name'), revision: doc.get('revision'), count: doc.get('count') };
}

function detail(doc) {
  return { ...summary(doc), restaurantIds: doc.get('restaurantIds') };
}

function missing() {
  return new MediaError(404, 'Collection unavailable.', 'collection_unavailable');
}

function checkRevision(actual, requested) {
  if (actual !== requested) throw new MediaError(409, 'Reload the updated collection.', 'collection_changed');
}

export function restaurantCollections(db) {
  return {
    async list(uid, input) {
      const owned = ownerCollections(db, uid);
      const { after } = listSchema.parse(input);
      let query = owned.orderBy('createdAt', 'desc').orderBy(FieldPath.documentId(), 'desc');
      if (after) {
        const [, seconds, nanos, id] = cursorPattern.exec(after);
        if (Number(seconds) > 253402300799) throw new MediaError(400, 'Invalid collection cursor.');
        query = query.startAfter(new Timestamp(Number(seconds), Number(nanos)), id);
      }
      const page = await query.select('name', 'revision', 'count', 'createdAt').limit(pageSize + 1).get();
      const shown = page.docs.slice(0, pageSize);
      const last = shown.at(-1);
      const boundary = last?.get('createdAt');
      return {
        collections: shown.map(summary),
        next: page.size > pageSize ? `${boundary.seconds}.${boundary.nanoseconds}.${last.id}` : null,
      };
    },
    async read(uid, id) {
      const doc = await ownerCollections(db, uid).doc(collectionId.parse(id)).get();
      if (!doc.exists) throw missing();
      return detail(doc);
    },
    async create(uid, input) {
      const owned = ownerCollections(db, uid);
      const { id, name } = createSchema.parse(input);
      const ref = owned.doc(id);
      return db.runTransaction(async tx => {
        await assertAccountActive(db, uid, tx);
        const [previous, deleted] = await tx.getAll(ref, deletedCollection(db, uid, id));
        if (deleted.exists) throw missing();
        if (previous.exists) return detail(previous);
        const record = { name, revision: 1, count: 0, restaurantIds: [] };
        tx.create(ref, { ...record, visibility: 'private',
          createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
        notifyChanges(db, tx, uid);
        return { id, ...record };
      });
    },
    async edit(uid, id, input) {
      const ref = ownerCollections(db, uid).doc(collectionId.parse(id));
      const data = editSchema.parse(input);
      return db.runTransaction(async tx => {
        await assertAccountActive(db, uid, tx);
        const doc = await tx.get(ref);
        if (!doc.exists) throw missing();
        const current = detail(doc);
        let newName = current.name, ids = current.restaurantIds;
        if (data.action === 'rename') {
          if (newName === data.name) return current;
          newName = data.name;
        } else if (data.action === 'add') {
          if (ids.includes(data.restaurantId)) return current;
          checkRevision(current.revision, data.expectedRevision);
          if (ids.length >= maxItems) throw new MediaError(409, 'This collection is full.', 'collection_full');
          const restaurant = await tx.get(db.doc(`restaurants/${data.restaurantId}`));
          if (!isDiscoverableRestaurant(restaurant.data())) {
            throw new MediaError(404, 'Restaurant unavailable.', 'restaurant_unavailable');
          }
          ids = [...ids, data.restaurantId];
        } else {
          if (!ids.includes(data.restaurantId)) return current;
          ids = ids.filter(value => value !== data.restaurantId);
        }
        checkRevision(current.revision, data.expectedRevision);
        const update = { name: newName, count: ids.length, restaurantIds: ids, revision: current.revision + 1 };
        tx.update(ref, { ...update, updatedAt: FieldValue.serverTimestamp() });
        notifyChanges(db, tx, uid);
        return { id, ...update };
      });
    },
    async remove(uid, id, input) {
      const ref = ownerCollections(db, uid).doc(collectionId.parse(id));
      const { expectedRevision } = deleteSchema.parse(input);
      await db.runTransaction(async tx => {
        await assertAccountActive(db, uid, tx);
        const doc = await tx.get(ref);
        if (!doc.exists) return;
        checkRevision(doc.get('revision'), expectedRevision);
        tx.delete(ref);
        tx.create(deletedCollection(db, uid, id), { deletedAt: FieldValue.serverTimestamp() });
        notifyChanges(db, tx, uid);
      });
      return { deleted: true };
    },
  };
}
