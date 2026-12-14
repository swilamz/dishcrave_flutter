import { planRatingChange } from './review_summary.js';
import { createHash } from 'node:crypto';
import { AggregateField, FieldPath, FieldValue } from 'firebase-admin/firestore';
import { updateItemRating } from './item_reviews.js';
import { deletedContentMarker, moderationArchive } from './moderation_state.js';
import { readEngagement, updateEngagement } from './post_engagement.js';

const closedField = FieldValue.delete();
const removedAt = FieldValue.serverTimestamp;
const recordLimit = 20;
const scanLimit = 80;
const safeSegment = /^[A-Za-z0-9_-]{1,128}$/;
const targetTypes = {
  post: /^posts\/[^/]+$/,
  comment: /^posts\/[^/]+\/comments\/[^/]+$/,
  restaurant_review: /^restaurants\/[^/]+\/reviews\/[^/]+$/,
  item_review: /^restaurants\/[^/]+\/menuItemReviews\/[^/]+$/,
};
const authorFields = {
  post: ['authorUid', 'authorName', 'authorHandle', 'publishKey'],
  comment: ['uid', 'name'],
  restaurant_review: ['uid', 'name'],
  item_review: ['uid', 'name', 'requestId'],
};

function detached(data, type) {
  return Object.fromEntries(Object.entries(data).filter(([field]) =>
    !authorFields[type].includes(field)));
}

function targetFor(ref, type, data) {
  const [, parent] = ref.path.split('/');
  return {
    type, id: ref.id,
    ...(type === 'comment' ? { postId: parent } : {}),
    ...(type.endsWith('review') ? { restaurantId: parent } : {}),
    ...(type === 'item_review' && safeSegment.test(data.itemId ?? '') ? { itemId: data.itemId } : {}),
  };
}

function archivedPath(target) {
  switch (target?.type) {
    case 'post': return safeSegment.test(target.id ?? '') ? `posts/${target.id}` : null;
    case 'comment': return [target.postId, target.id].every(value => safeSegment.test(value ?? ''))
      ? `posts/${target.postId}/comments/${target.id}` : null;
    case 'restaurant_review':
    case 'item_review': {
      if (![target.restaurantId, target.id].every(value => safeSegment.test(value ?? ''))) return null;
      const group = target.type === 'item_review' ? 'menuItemReviews' : 'reviews';
      return `restaurants/${target.restaurantId}/${group}/${target.id}`;
    }
    default: return null;
  }
}

function recordMatchesTarget(actual, expected) {
  return Object.entries(expected).every(([key, value]) => actual?.[key] === value);
}

function withinRoot(db, query, root) {
  // Bound collection-group work to the canonical top-level namespace.
  return query.orderBy(FieldPath.documentId())
    .startAt(db.doc(`${root}/-`)).endBefore(db.doc(`${root}\u0001/-`));
}

async function applyPage(query, apply) {
  const page = await query.limit(recordLimit).get();
  for (const row of page.docs) await apply(row.ref);
  return page.size < recordLimit;
}

async function deletePage(db, query) {
  const page = await query.limit(recordLimit).get();
  if (page.empty) return 0;
  const batch = db.batch();
  for (const row of page.docs) batch.delete(row.ref);
  await batch.commit();
  return page.size;
}

// Source rows and the aggregate change share the same transaction. Held posts
// keep their totals for a later restore. A missing parent needs no new summary.
async function removeEngagement(db, tx, post, ref, key) {
  const summary = post.collection('engagement').doc('summary');
  const [active, held, current] = await tx.getAll(post, moderationArchive(db, post), summary);
  let state;
  if (active.exists || held.exists) {
    state = await readEngagement(db, tx, post, current);
    if (state[key] < 1) {
      const source = key === 'comments'
        ? post.collection('comments')
        : db.collection('postInteractions').where('postId', '==', post.id).where('kind', '==', 'like');
      state[key] = (await tx.get(source.count())).data().count;
    }
  }
  tx.delete(ref);
  if (state) updateEngagement(tx, summary, state, key, -1);
}

async function removeItemRating(tx, restaurant, data) {
  const { itemId, rating } = data;
  if (!safeSegment.test(itemId ?? '') || !Number.isInteger(rating) || rating < 1 || rating > 5) return;
  const stats = restaurant.collection('menuItemStats').doc(itemId);
  const [listing, totals] = await tx.getAll(restaurant, stats);
  if (!listing.exists) return;
  const reviews = restaurant.collection('menuItemReviews');
  const rollup = query => tx.get(query.aggregate({
    count: AggregateField.count(),
    sum: AggregateField.sum('rating'),
  }));
  const validTotals = (count, sum) =>
    Number.isSafeInteger(count) && count >= 1 && Number.isSafeInteger(sum) && sum >= rating;
  let itemState = totals, listingState = listing;
  if (!validTotals(totals.get('count'), totals.get('sum'))) {
    const { count, sum } = (await rollup(reviews.where('itemId', '==', itemId))).data();
    itemState = { ref: stats, get: key => key === 'count' ? count : sum };
  }
  if (!validTotals(listing.get('itemReviewCount'), listing.get('itemRatingSum'))) {
    const { count, sum } = (await rollup(reviews)).data();
    listingState = { ref: restaurant, get: key => key === 'itemReviewCount' ? count : sum };
  }
  updateItemRating(tx, listingState, itemState, itemId, rating, null);
}

export function accountClosureContentSteps(db) {
  const jobs = db.collection('accountClosureJobs');
  const cases = db.collection('moderationReports');
  const archives = db.collection('moderationContent');
  const interactions = db.collection('postInteractions');
  const work = uid => jobs.doc(uid).collection('contentWork');
  const erasedPosts = uid => jobs.doc(uid).collection('contentPosts');
  const pathKey = ref => createHash('sha256').update(ref.path).digest('hex');
  const targetWork = (uid, ref) => work(uid).doc(pathKey(ref));
  const identityRows = (group, field, uid, root) =>
    withinRoot(db, db.collectionGroup(group).where(field, '==', uid), root);

  async function existingRefs(refs) {
    const unique = new Map(refs.map(ref => [ref.path, ref]));
    if (unique.size === 0) return new Set();
    const snapshots = await db.getAll(...unique.values());
    return new Set(snapshots.filter(row => row.exists).map(row => row.ref.path));
  }

  function markTarget(tx, uid, ref, target, replacement = null) {
    tx.set(targetWork(uid, ref), {
      target, replacement,
      mode: target.type === 'comment' && !replacement ? 'unlink-comment' : 'scrub-cases',
    });
  }

  function markDeleted(tx, uid, ref, target) {
    if (target.type === 'post') tx.set(erasedPosts(uid).doc(ref.id), { drained: false });
    if (['post', 'comment'].includes(target.type)) {
      tx.set(deletedContentMarker(db, ref), { deletedAt: removedAt() });
    }
    markTarget(tx, uid, ref, target);
  }

  async function closePost(uid, ref) {
    await db.runTransaction(async tx => {
      const post = (await tx.get(ref)).data();
      if (post?.authorUid !== uid) return;
      if (post.authorRestaurantId) {
        tx.set(ref, detached(post, 'post'));
      } else {
        tx.delete(ref);
        markDeleted(tx, uid, ref, targetFor(ref, 'post', post));
      }
    });
  }

  async function closeArchive(uid, archive) {
    await db.runTransaction(async tx => {
      const row = (await tx.get(archive)).data();
      const data = row?.data, target = row?.target;
      if (data?.authorUid !== uid && data?.uid !== uid) return;
      const path = archivedPath(target);
      if (!path) throw new Error('A moderated subject path needs review.');
      const record = db.doc(path);
      if (data.authorRestaurantId && target.type.endsWith('review')) {
        const replacement = record.parent.doc();
        const replacedTarget = { ...target, id: replacement.id };
        tx.create(moderationArchive(db, replacement), {
          ...row, target: replacedTarget, data: detached(data, target.type),
        });
        tx.delete(archive);
        markTarget(tx, uid, record, target, replacedTarget);
      } else if (data.authorRestaurantId) {
        tx.update(archive, { data: detached(data, target.type) });
      } else {
        tx.delete(archive);
        markDeleted(tx, uid, record, target);
      }
    });
  }

  async function closeComment(uid, ref) {
    if (!targetTypes.comment.test(ref.path)) return;
    await db.runTransaction(async tx => {
      const comment = (await tx.get(ref)).data();
      if (comment?.uid !== uid) return;
      if (comment.authorRestaurantId) {
        tx.set(ref, detached(comment, 'comment'));
      } else {
        await removeEngagement(db, tx, ref.parent.parent, ref, 'comments');
        markDeleted(tx, uid, ref, targetFor(ref, 'comment', comment));
      }
    });
  }

  async function closeReview(uid, ref, type) {
    if (!targetTypes[type].test(ref.path)) return;
    await db.runTransaction(async tx => {
      const review = (await tx.get(ref)).data();
      if (!review || (review.uid ?? (type === 'restaurant_review' ? ref.id : null)) !== uid) return;
      const target = targetFor(ref, type, review);
      if (review.authorRestaurantId) {
        // These document IDs were based on a personal UID. Keep the historic
        // restaurant attribution and give the retained review an opaque key.
        const replacement = ref.parent.doc();
        tx.create(replacement, detached(review, type));
        markTarget(tx, uid, ref, target, { ...target, id: replacement.id });
      } else {
        if (type === 'item_review') await removeItemRating(tx, ref.parent.parent, review);
        if (type === 'restaurant_review') {
          const saveRating = await planRatingChange(db, tx, await tx.get(ref.parent.parent), [review]);
          saveRating();
        }
        markDeleted(tx, uid, ref, target);
      }
      tx.delete(ref);
    });
  }

  async function drainClosedPost(uid) {
    const marker = (await erasedPosts(uid).where('drained', '==', false).limit(1).get()).docs[0];
    if (!marker) return true;
    const post = db.collection('posts').doc(marker.id);
    // The post vanished atomically with this marker. Existing write paths
    // require it to be available, so repeated pages converge without offsets.
    return db.runTransaction(async tx => {
      if ((await tx.get(post)).exists) throw new Error('A deleted post path is already occupied.');
      for (const query of [
        interactions.where('postId', '==', post.id),
        post.collection('comments'),
        post.collection('engagement'),
        archives.where('target.postId', '==', post.id),
      ]) {
        const page = await tx.get(query.limit(recordLimit));
        if (page.empty) continue;
        for (const row of page.docs) tx.delete(row.ref);
        return false;
      }
      tx.update(marker.ref, { drained: true });
      return false;
    });
  }

  async function repairClosedComment(uid) {
    const marker = (await work(uid).where('mode', '==', 'unlink-comment').limit(1).get()).docs[0];
    if (!marker) return true;
    const { postId, id } = marker.get('target');
    const comments = db.doc(`posts/${postId}`).collection('comments');
    for (const key of ['parentId', 'replyToId']) {
      const page = await comments.where(key, '==', id).limit(recordLimit).get();
      if (page.empty) continue;
      for (const row of page.docs) {
        await db.runTransaction(async tx => {
          const current = await tx.get(row.ref);
          if (current.get(key) !== id) return;
          tx.update(row.ref, {
            ...(key === 'parentId' ? { parentId: null } : {}),
            replyToId: closedField,
          });
        });
      }
      return false;
    }
    await marker.ref.update({ mode: 'scrub-cases' });
    return false;
  }

  async function redactCase(ref, apply) {
    await db.runTransaction(async tx => {
      const current = (await tx.get(ref)).data();
      if (!current) return;
      const change = apply(current);
      if (!change) return;
      // The decision state machine permits one initial decision and one
      // optional restore. Retain transition facts while clearing linked PII.
      const decisions = await tx.get(ref.collection('decisions').limit(3));
      if (decisions.size > 2) throw new Error('Unexpected moderation decision history size.');
      const { target, eraseSubject, eraseReporter } = change;
      tx.update(ref, {
        ...(target ? { target, subjectVersion: closedField } : {}),
        ...(eraseSubject ? { subjectUid: closedField, evidence: {} } : {}),
        ...(eraseReporter ? { reporterUid: closedField } : {}),
        explanation: '', privacyRedactedAt: removedAt(), revision: FieldValue.increment(1),
      });
      for (const decision of decisions.docs) {
        tx.update(decision.ref, {
          ...(target ? { target, subjectVersion: closedField } : {}),
          reason: '', privacyRedactedAt: removedAt(),
        });
      }
    });
  }

  function eraseTarget(target, ref, eraseParent = false) {
    return {
      ...target, id: ref.id,
      ...(eraseParent ? { postId: ref.id } : {}),
    };
  }

  async function redactTargets(uid) {
    const marker = (await work(uid).where('mode', '==', 'scrub-cases').limit(1).get()).docs[0];
    if (!marker) return true;
    const { target, replacement } = marker.data();
    let exact = cases;
    for (const [key, value] of Object.entries(target)) {
      if (value !== undefined) exact = exact.where(`target.${key}`, '==', value);
    }
    const exactDone = await applyPage(exact, ref => redactCase(ref, current => {
      if (!recordMatchesTarget(current.target, target)) return null;
      return {
        target: replacement ?? eraseTarget(current.target, ref),
        eraseSubject: !replacement,
        eraseReporter: current.reporterUid === uid,
      };
    }));
    if (!exactDone) return false;
    if (target.type === 'post' && !replacement) {
      const commentsDone = await applyPage(cases.where('target.postId', '==', target.id),
        ref => redactCase(ref, current => current.target?.postId === target.id ? {
          target: eraseTarget(current.target, ref, true), eraseSubject: true,
          eraseReporter: current.reporterUid === uid,
        } : null));
      if (!commentsDone) return false;
    }
    await marker.ref.update({ mode: 'done' });
    return false;
  }

  async function scanRecords(uid, group, root, apply) {
    const progress = work(uid).doc(`scan-${group}`);
    const previous = (await progress.get()).get('cursor');
    // Existing edges use names for identity; no denormalized UID is present.
    // Advance by durable document-name cursors even when that row was erased.
    let query = withinRoot(db, db.collectionGroup(group), root);
    if (previous) query = query.startAfter(db.doc(previous));
    const page = await query.select().limit(scanLimit).get();
    if (page.empty) return true;
    await apply(page.docs);
    await progress.set({ cursor: page.docs.at(-1).ref.path });
    return page.size < scanLimit;
  }

  return {
    closePosts: uid => applyPage(db.collection('posts').where('authorUid', '==', uid),
      ref => closePost(uid, ref)),
    closeHeldContent: async uid => {
      const posts = await applyPage(archives.where('data.authorUid', '==', uid), ref => closeArchive(uid, ref));
      return posts && applyPage(archives.where('data.uid', '==', uid), ref => closeArchive(uid, ref));
    },
    drainClosedPosts: drainClosedPost,
    closeComments: uid => applyPage(identityRows('comments', 'uid', uid, 'posts'),
      ref => closeComment(uid, ref)),
    repairClosedComments: repairClosedComment,
    closePostInteractions: uid => applyPage(interactions.where('uid', '==', uid), ref =>
      db.runTransaction(async tx => {
        const edge = (await tx.get(ref)).data();
        if (edge?.uid !== uid) return;
        if (edge.kind === 'like' && safeSegment.test(edge.postId ?? '')) {
          await removeEngagement(db, tx, db.collection('posts').doc(edge.postId), ref, 'likes');
        } else {
          tx.delete(ref);
        }
      })),
    closeReviews: uid => applyPage(identityRows('reviews', 'uid', uid, 'restaurants'),
      ref => closeReview(uid, ref, 'restaurant_review')),
    closeItemReviews: uid => applyPage(identityRows('menuItemReviews', 'uid', uid, 'restaurants'),
      ref => closeReview(uid, ref, 'item_review')),
    closeLegacyReviews: uid => scanRecords(uid, 'reviews', 'restaurants', async rows => {
      for (const row of rows) {
        if (row.id === uid) await closeReview(uid, row.ref, 'restaurant_review');
      }
    }),
    redactModerationTargets: redactTargets,
    scrubModerationCases: async uid => {
      const subjects = await applyPage(cases.where('subjectUid', '==', uid), ref =>
        redactCase(ref, current => current.subjectUid === uid ? {
          target: eraseTarget(current.target, ref), eraseSubject: true,
          eraseReporter: current.reporterUid === uid,
        } : null));
      return subjects && applyPage(cases.where('reporterUid', '==', uid), ref =>
        redactCase(ref, current => current.reporterUid === uid ? { eraseReporter: true } : null));
    },
    scrubModerationDecisions: uid => applyPage(identityRows('decisions', 'actorUid', uid, 'moderationReports'),
      ref => db.runTransaction(async tx => {
        if (!/^moderationReports\/[^/]+\/decisions\/[^/]+$/.test(ref.path)) return;
        const current = await tx.get(ref);
        if (current.get('actorUid') !== uid) return;
        tx.update(ref, { actorUid: closedField, reason: '', privacyRedactedAt: removedAt() });
      })),
    clearReportQuota: async uid => {
      await db.collection('moderationReportLimits').doc(uid).delete();
      return true;
    },
    scanLegacyCommentLikes: uid => scanRecords(uid, 'likes', 'posts', async rows => {
      const leaves = rows.filter(row => /^posts\/[^/]+\/comments\/[^/]+\/likes\/[^/]+$/.test(row.ref.path));
      const lookup = leaves.flatMap(row => [
        erasedPosts(uid).doc(row.ref.path.split('/')[1]),
        targetWork(uid, row.ref.parent.parent),
      ]);
      const markers = await existingRefs(lookup);
      const batch = db.batch();
      leaves.forEach((row, index) => {
        if (row.id === uid || markers.has(lookup[index * 2].path) || markers.has(lookup[index * 2 + 1].path)) {
          batch.delete(row.ref);
        }
      });
      await batch.commit();
    }),
    scanLegacySavedPosts: async uid => {
      if ((await deletePage(db, db.doc(`users/${uid}`).collection('savedPosts'))) === recordLimit) return false;
      if ((await erasedPosts(uid).limit(1).get()).empty) return true;
      return scanRecords(uid, 'savedPosts', 'users', async rows => {
        const saves = rows.filter(row => /^users\/[^/]+\/savedPosts\/[^/]+$/.test(row.ref.path));
        const lookup = saves.map(row => erasedPosts(uid).doc(row.id));
        const removed = await existingRefs(lookup);
        const batch = db.batch();
        saves.forEach((row, index) => {
          if (removed.has(lookup[index].path)) batch.delete(row.ref);
        });
        await batch.commit();
      });
    },
  };
}
