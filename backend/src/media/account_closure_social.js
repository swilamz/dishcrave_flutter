import { releaseOwnedHandle } from './profile_handles.js';
import { randomUUID } from 'node:crypto';
import { FieldPath, FieldValue } from 'firebase-admin/firestore';
import { isApprovedRestaurant } from './business_identity.js';
import { eventIdFor, jobIdFor } from './verification_emails.js';
import { emailTypes } from './verification_templates.js';

const pageSize = 24;
const collectionChild = (snapshot, root) => {
  const parts = snapshot.ref.path.split('/');
  return parts.length === 4 && parts[0] === root;
};

function subtractCounter(tx, snapshot, field, amount) {
  if (!snapshot.exists || amount === 0) return;
  const current = snapshot.get(field);
  const count = Number.isSafeInteger(current) && current >= 0 ? current : 0;
  tx.update(snapshot.ref, { [field]: Math.max(0, count - amount) });
}

async function existingPage(tx, query, edit) {
  const page = await tx.get(query.limit(pageSize));
  for (const record of page.docs) edit(record);
  return page.size < pageSize;
}

// Every update below removes the indexed field or document that matched.
// No offset is needed, even when an interrupted job runs the same step again.
function editMatching(db, query, edit) {
  return db.runTransaction(tx => existingPage(tx, query, record => edit(tx, record)));
}

async function scanPage(db, tx, uid, step, query) {
  const checkpoint = db.doc(`accountClosureJobs/${uid}/scans/${step}`);
  const state = await tx.get(checkpoint);
  let page = query.orderBy(FieldPath.documentId()).limit(pageSize);
  const after = state.get('after');
  if (after) page = page.startAfter(db.doc(after));
  return { checkpoint, page: await tx.get(page) };
}

function advanceScan(tx, scan) {
  if (scan.page.size < pageSize) {
    tx.delete(scan.checkpoint);
    return true;
  }
  tx.set(scan.checkpoint, { after: scan.page.docs.at(-1).ref.path });
  return false;
}

async function unlinkFollows(db, tx, uid, kind) {
  const outgoing = kind !== 'followers';
  const restaurant = kind === 'followingRestaurants';
  const page = await tx.get(db.collection(`users/${uid}/${kind}`).limit(pageSize));
  if (page.empty) return true;
  const mirrors = page.docs.map(edge => db.doc(restaurant ? `restaurants/${edge.id}/followers/${uid}` :
    `users/${edge.id}/${outgoing ? 'followers' : 'following'}/${uid}`));
  const peers = page.docs.map(edge => db.doc(restaurant ? `restaurants/${edge.id}` : `publicProfiles/${edge.id}`));
  const [mirrored, counters] = await Promise.all([tx.getAll(...mirrors), tx.getAll(...peers)]);
  for (const [index, edge] of page.docs.entries()) {
    tx.delete(edge.ref);
    if (mirrored[index].exists) tx.delete(mirrors[index]);
    // Following is the canonical edge on which the creation increment is based.
    const counted = outgoing || mirrored[index].exists;
    subtractCounter(tx, counters[index], outgoing ? 'followerCount' : 'followingCount', Number(counted));
  }
  return page.size < pageSize;
}

async function reconcileNotifications(db, tx, records, closeUid, keepBusiness) {
  const owners = [...new Set(records.map(record => record.ref.parent.parent.id))];
  if (owners.length === 0) return;
  const counters = await tx.getAll(...owners.map(owner => db.doc(`users/${owner}/socialCounters/notifications`)));
  const removed = new Map();
  for (const record of records) {
    const data = record.data();
    const owner = record.ref.parent.parent.id;
    const branded = keepBusiness && owner !== closeUid &&
      typeof data.actorRestaurantId === 'string' && data.actorRestaurantId.length > 0 &&
      ['followers', 'mentions', 'reviews'].includes(data.type) &&
      !(data.targetType === 'user' && data.targetId === closeUid);
    if (branded) {
      // The legacy review ID and follow path contain the initiating person's UID.
      // Keep branded activity without those keys or the person's private identity.
      const fields = ['type', 'actorRestaurantId', 'targetType', 'targetId', 'targetRestaurantId', 'targetName',
        'post', 'read', 'createdAt'];
      const retained = Object.fromEntries(fields.filter(key => data[key] !== undefined).map(key => [key, data[key]]));
      tx.create(record.ref.parent.doc(), { ...retained, recipientUid: owner });
    } else if (owner !== closeUid && data.read === false) {
      removed.set(owner, (removed.get(owner) ?? 0) + 1);
    }
    tx.delete(record.ref);
  }
  for (const [index, owner] of owners.entries()) {
    subtractCounter(tx, counters[index], 'unread', removed.get(owner) ?? 0);
  }
}

async function removeProfilePage(tx, roots, beforeDelete) {
  // The live data model uses one level of subcollections under these roots.
  // List the collection names first so older preferences and device records
  // are included without guessing their names. Never erase an unread page.
  const collections = (await Promise.all(roots.map(root => root.listCollections()))).flat();
  for (const collection of collections) {
    const page = await tx.get(collection.limit(pageSize));
    if (page.empty) continue;
    for (const record of page.docs) tx.delete(record.ref);
    return false;
  }
  await beforeDelete?.();
  for (const ref of roots) tx.delete(ref);
  return true;
}

export function accountClosureSocialSteps(db) {
  const remove = (tx, record) => tx.delete(record.ref);
  const removeField = field => (tx, record) => tx.update(record.ref, { [field]: FieldValue.delete() });

  return {
    restaurantMemberships: uid => db.runTransaction(async tx => {
      const restaurants = db.collection('restaurants');
      const pages = await Promise.all([
        tx.get(restaurants.where('ownerUid', '==', uid).limit(pageSize)),
        tx.get(restaurants.where('managerUids', 'array-contains', uid).limit(pageSize)),
        tx.get(restaurants.where('menuUpdatedBy', '==', uid).limit(pageSize)),
      ]);
      const matches = new Map(pages.flatMap(page => page.docs).map(record => [record.id, record]));
      for (const record of [...matches.values()].slice(0, pageSize)) {
        const data = record.data();
        const ownerRemoved = data.ownerUid === uid;
        const managers = Array.isArray(data.managerUids) ? data.managerUids : [];
        const managerRemoved = managers.includes(uid);
        const remaining = managers.filter(manager => manager !== uid);
        const needsReview = isApprovedRestaurant(data) &&
          (ownerRemoved || (managerRemoved && remaining.length === 0));
        const ownerless = needsReview && remaining.length === 0 && (ownerRemoved || data.ownerUid == null);
        const updates = {};
        if (ownerRemoved) updates.ownerUid = FieldValue.delete();
        if (managerRemoved || ownerless) updates.managerUids = remaining;
        if (ownerless) updates.managementReviewRequired = true;
        if (data.menuUpdatedBy === uid) {
          updates.menuUpdatedBy = FieldValue.delete();
          updates.lastMenuRequest = FieldValue.delete();
        }
        if (ownerRemoved && !isApprovedRestaurant(data)) {
          for (const field of ['applicant', 'evidence', 'email', 'phone', 'submissionHash']) {
            if (field in data) updates[field] = FieldValue.delete();
          }
        }
        tx.update(record.ref, updates);
        if (needsReview) {
          const state = remaining.length === 0 ? 'last_manager_closed' : 'owner_closed';
          tx.set(db.doc(`restaurantManagementReviews/${record.id}`), {
            restaurantId: record.id,
            accountClosure: {
              status: 'pending', reason: state,
              ...(ownerless ? { reviewId: randomUUID() } : {}),
              updatedAt: FieldValue.serverTimestamp(),
            },
          }, { mergeFields: ['restaurantId', 'accountClosure'] });
        }
      }
      return matches.size < pageSize;
    }),

    personalFollows: uid => db.runTransaction(async tx => {
      // One direction per commit. Reads for every affected counter precede writes.
      const outgoing = await tx.get(db.collection(`users/${uid}/following`).limit(1));
      if (!outgoing.empty) {
        await unlinkFollows(db, tx, uid, 'following');
        return false;
      }
      return unlinkFollows(db, tx, uid, 'followers');
    }),

    restaurantFollows: uid => db.runTransaction(tx => unlinkFollows(db, tx, uid, 'followingRestaurants')),

    authoredNotifications: uid => db.runTransaction(async tx => {
      const query = db.collectionGroup('notifications').where('actorUid', '==', uid);
      const page = await tx.get(query.limit(pageSize));
      if (page.docs.some(record => !collectionChild(record, 'users'))) {
        throw new Error('Unexpected notification collection path');
      }
      await reconcileNotifications(db, tx, page.docs, uid, true);
      return page.size < pageSize;
    }),

    blockRelationships: uid => db.runTransaction(async tx => {
      // Legacy block edges store the subject only as a document ID, so an
      // incoming edge has no queryable UID field. Read a stable bounded page.
      const scan = await scanPage(db, tx, uid, 'blockRelationships', db.collectionGroup('blockedUsers'));
      const incoming = scan.page.docs.filter(record => collectionChild(record, 'users') && record.id === uid);
      const quota = incoming.length === 0 ? [] : await tx.getAll(...incoming.map(edge =>
        edge.ref.parent.parent.collection('safetyState').doc('blocks')));
      for (const [index, edge] of incoming.entries()) {
        tx.delete(edge.ref);
        subtractCounter(tx, quota[index], 'count', 1);
      }
      return advanceScan(tx, scan);
    }),

    blockNotificationJobs: uid => editMatching(db, db.collection('blockNotificationCleanup').where('pair', 'array-contains', uid), remove),

    restaurantMetricEvents: uid => editMatching(db, db.collectionGroup('metricEvents').where('uid', '==', uid), (tx, record) => {
      if (!collectionChild(record, 'restaurants')) throw new Error('Unexpected restaurant metric event path');
      tx.delete(record.ref);
    }),

    businessVerificationNotifications: uid => db.runTransaction(async tx => {
      const application = await tx.get(db.doc(`businessApplications/${uid}`));
      const listing = application.get('claimRestaurantId');
      const targetIds = typeof listing === 'string' && listing !== uid ? [uid, listing] : [uid];
      const query = db.collectionGroup('notifications').where('targetId', 'in', targetIds);
      const scan = await scanPage(db, tx, uid, 'businessVerificationNotifications', query);
      const candidates = scan.page.docs.filter(record => collectionChild(record, 'users') &&
        record.get('type') === 'verification_admin' && /^verification_[a-f0-9]{64}$/.test(record.id));
      const matched = await Promise.all(candidates.map(async record => {
        const event = record.id.slice('verification_'.length);
        if (event === eventIdFor(uid, application.get('revision'), 'pending')) return true;
        const job = await tx.get(db.doc(`businessEmailOutbox/${jobIdFor(event, emailTypes.pending[0])}`));
        return job.get('applicationId') === uid;
      }));
      await reconcileNotifications(db, tx, candidates.filter((_, index) => matched[index]), uid, false);
      return advanceScan(tx, scan);
    }),

    businessApplication: uid => db.runTransaction(tx => removeProfilePage(tx, [db.doc(`businessApplications/${uid}`)])),

    businessEmailOutbox: uid => editMatching(db, db.collection('businessEmailOutbox').where('applicationId', '==', uid), remove),

    businessEmailByOwner: uid => editMatching(db, db.collection('businessEmailOutbox').where('ownerUid', '==', uid), remove),

    businessVerificationAudit: uid => editMatching(db, db.collection('businessVerificationAudit').where('applicationId', '==', uid), (tx, record) => {
      const data = record.data();
      // Preserve the fact and time of an administrative ruling in a private
      // record, without retaining evidence, free text or the old hashed key.
      const fields = ['status', 'revision', 'decidedAt'];
      const retained = Object.fromEntries(fields.filter(key => data[key] !== undefined).map(key => [key, data[key]]));
      tx.create(record.ref.parent.doc(), { ...retained, sourceAccountClosed: true });
      tx.delete(record.ref);
    }),

    businessAuditStaff: uid => editMatching(db, db.collection('businessVerificationAudit').where('adminUid', '==', uid), removeField('adminUid')),

    businessApplicationStaff: uid => editMatching(db, db.collection('businessApplications').where('adminUid', '==', uid), removeField('adminUid')),

    businessDecisionStaff: uid => editMatching(db, db.collectionGroup('decisions').where('adminUid', '==', uid), (tx, record) => {
      if (!collectionChild(record, 'businessApplications')) throw new Error('Unexpected business decision path');
      tx.update(record.ref, { adminUid: FieldValue.delete() });
    }),

    restaurantImportStaff: uid => editMatching(db, db.collection('restaurantImportAudit').where('operatorUid', '==', uid), removeField('operatorUid')),

    ownProfile: uid => db.runTransaction(tx => removeProfilePage(tx,
      [db.doc(`users/${uid}`), db.doc(`publicProfiles/${uid}`)], async () => {
        const user = await tx.get(db.doc(`users/${uid}`));
        await releaseOwnedHandle(db, tx, uid, user.get('handle'));
      })),
  };
}
