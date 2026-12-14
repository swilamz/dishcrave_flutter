import assert from 'node:assert/strict';
import test, { after, before, beforeEach } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { accountClosureContentSteps } from '../src/media/account_closure_content.js';
import { itemReviewId } from '../src/media/item_reviews.js';
import { moderationCases } from '../src/media/moderation_cases.js';
import { assertContentWritable, deletedContentMarker, moderationArchive } from '../src/media/moderation_state.js';

const projectId = 'demo-dishcrave-closure-content';
const uid = 'departing-reviewer';
const peer = 'other-reviewer';
const business = 'independent-cafe';
const createdAt = new Date('2026-01-10T12:00:00Z');
let environment, app, db, steps;

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  environment = await initializeTestEnvironment({ projectId });
  app = initializeApp({ projectId }, projectId);
  db = getFirestore(app);
  steps = accountClosureContentSteps(db);
});

beforeEach(async () => environment.clearFirestore());
after(async () => {
  await environment?.cleanup();
  if (app) await deleteApp(app);
});

async function seed(entries) {
  const batch = db.batch();
  for (const [path, data] of Object.entries(entries)) batch.set(db.doc(path), data);
  await batch.commit();
}

const get = path => db.doc(path).get();
const archive = path => moderationArchive(db, db.doc(path));
const target = (type, id, context = {}) => ({ type, id, ...context });
const caseId = digit => digit.repeat(64);
const caseData = (target, extra = {}) => ({
  target, reporterUid: peer, reason: 'privacy', evidence: { text: 'Private snapshot' },
  explanation: 'Private explanation', status: 'pending', revision: 0, createdAt, ...extra,
});
const held = (caseId, target, data) => ({ caseId, target, data, heldAt: createdAt });

async function complete(...names) {
  for (const name of names) {
    let exhausted = false;
    for (let pass = 0; pass < 30; pass++) {
      if (await steps[name](uid)) {
        exhausted = true;
        break;
      }
    }
    assert.equal(exhausted, true, `${name} did not finish`);
  }
}

test('erases personal post trees, held copies, external likes and bookmarks while preserving branded posts', async () => {
  const own = 'person-post', hidden = 'hidden-person', branded = 'brand-post', other = 'someone-else';
  const hiddenBrand = 'hidden-brand';
  const hiddenComment = target('comment', 'held-child', { postId: own });
  const names = ['closePosts', 'closeHeldContent', 'drainClosedPosts',
    'redactModerationTargets', 'scanLegacyCommentLikes', 'scanLegacySavedPosts'];
  await seed({
    [`posts/${own}`]: { authorUid: uid, createdAt, caption: 'Personal meal' },
    [`posts/${branded}`]: {
      authorUid: uid, authorRestaurantId: business, publishKey: 'private-key',
      authorName: 'Former owner', authorHandle: 'old-handle', caption: 'Restaurant meal',
      media: [{ mediaId: 'branded-attachment' }], createdAt,
    },
    [`posts/${other}`]: { authorUid: peer, createdAt },
    [`posts/${own}/comments/my-comment`]: { uid, text: 'My comment', createdAt },
    [`posts/${own}/comments/peer-comment`]: { uid: peer, text: 'A reply', createdAt },
    [`posts/${own}/comments/peer-comment/likes/${peer}`]: { createdAt },
    [`posts/${own}/engagement/summary`]: { likes: 2, comments: 2, revision: 3 },
    [`posts/${hidden}/comments/peer-comment`]: { uid: peer, createdAt },
    [`posts/${branded}/comments/kept`]: { uid: peer, text: 'Retained', createdAt },
    [`posts/${branded}/comments/kept/likes/${peer}`]: { createdAt },
    [`postInteractions/${peer}_${own}_like`]: { uid: peer, kind: 'like', postId: own },
    [`postInteractions/my-${own}-like`]: { uid, kind: 'like', postId: own },
    [`postInteractions/my-${hidden}-like`]: { uid, kind: 'like', postId: hidden },
    [`postInteractions/kept`]: { uid: peer, kind: 'like', postId: branded },
    [`users/${peer}/savedPosts/${own}`]: { createdAt },
    [`users/${peer}/savedPosts/${hidden}`]: { createdAt },
    [`users/${uid}/savedPosts/${other}`]: { createdAt },
    [`users/${peer}/savedPosts/${branded}`]: { createdAt },
    [`moderationReports/${caseId('a')}`]: caseData(target('post', own), { subjectUid: uid }),
    [`moderationReports/${caseId('b')}`]: caseData(hiddenComment, { subjectUid: peer }),
    [archive(`posts/${hidden}`).path]: held(caseId('c'), target('post', hidden), {
      authorUid: uid, caption: 'Hidden personal post',
    }),
    [archive(`posts/${hiddenBrand}`).path]: held(caseId('d'), target('post', hiddenBrand), {
      authorUid: uid, authorRestaurantId: business, caption: 'Held business post', media: [{ mediaId: 'held-attachment' }],
    }),
    [archive(`posts/${own}/comments/held-child`).path]: held(caseId('b'), hiddenComment, {
      uid: peer, text: 'Held reply in deleted post',
    }),
  });
  await complete(...names);
  await complete(...names);
  for (const path of [
    `posts/${own}`, `posts/${hidden}`, `posts/${own}/comments/my-comment`,
    `posts/${own}/comments/peer-comment`, `posts/${own}/comments/peer-comment/likes/${peer}`,
    `posts/${own}/engagement/summary`, `posts/${hidden}/comments/peer-comment`,
    `postInteractions/${peer}_${own}_like`, `postInteractions/my-${own}-like`,
    `postInteractions/my-${hidden}-like`, `users/${peer}/savedPosts/${own}`,
    `users/${peer}/savedPosts/${hidden}`, `users/${uid}/savedPosts/${other}`,
    archive(`posts/${hidden}`).path, archive(`posts/${own}/comments/held-child`).path,
  ]) assert.equal((await get(path)).exists, false, path);
  const restaurantPost = (await get(`posts/${branded}`)).data();
  assert.equal(restaurantPost.authorRestaurantId, business);
  for (const field of ['authorUid', 'authorName', 'authorHandle', 'publishKey']) assert.equal(field in restaurantPost, false);
  assert.equal(restaurantPost.media[0].mediaId, 'branded-attachment');
  assert.equal((await archive(`posts/${hiddenBrand}`).get()).get('data.authorUid'), undefined);
  assert.equal((await archive(`posts/${hiddenBrand}`).get()).get('data.media')[0].mediaId, 'held-attachment');
  assert.equal((await get(`posts/${branded}/comments/kept/likes/${peer}`)).exists, true);
  assert.equal((await get('postInteractions/kept')).exists, true);
  assert.equal((await get(`users/${peer}/savedPosts/${branded}`)).exists, true);
  assert.equal((await get(`moderationReports/${caseId('a')}`)).get('target.id'), caseId('a'));
  assert.deepEqual((await get(`moderationReports/${caseId('b')}`)).get('evidence'), {});
  const ref = db.doc(`posts/${own}`);
  assert.deepEqual(Object.keys((await deletedContentMarker(db, ref).get()).data()), ['deletedAt']);
  await assert.rejects(assertContentWritable(db, db, ref), { status: 409 });
});

test('repairs independent replies and reconciles active or held post summaries exactly once', async () => {
  const post = 'shared-post', hidden = 'held-shared';
  const root = 'departing-root', reply = 'other-reply', nested = 'nested-reply';
  await seed({
    [`posts/${post}`]: { authorUid: peer, createdAt },
    [`posts/${post}/comments/${root}`]: { uid, createdAt },
    [`posts/${post}/comments/${root}/likes/${peer}`]: { createdAt },
    [`posts/${post}/comments/${reply}`]: { uid: peer, parentId: root, createdAt },
    [`posts/${post}/comments/${nested}`]: { uid: peer, parentId: root, replyToId: reply, createdAt },
    [`posts/${post}/comments/business-reply`]: { uid, authorRestaurantId: business, name: 'private', createdAt },
    [`posts/${post}/comments/${reply}/likes/${uid}`]: { createdAt },
    [`posts/${post}/comments/${reply}/likes/${peer}`]: { createdAt },
    [`posts/${post}/engagement/summary`]: { likes: 2, comments: 4, revision: 0 },
    [`posts/${hidden}/comments/my-held-comment`]: { uid, createdAt },
    [`posts/${hidden}/engagement/summary`]: { likes: 1, comments: 1, revision: 4 },
    [archive(`posts/${hidden}`).path]: held(caseId('a'), target('post', hidden), { authorUid: peer }),
    [`postInteractions/${uid}_${post}_like`]: { uid, kind: 'like', postId: post },
    [`postInteractions/${peer}_${post}_like`]: { uid: peer, kind: 'like', postId: post },
    [`postInteractions/${uid}_${hidden}_like`]: { uid, kind: 'like', postId: hidden },
    'postInteractions/legacy-copy': { uid, kind: 'comment', postId: post, text: 'legacy text' },
  });
  await complete('closeComments', 'repairClosedComments', 'closePostInteractions', 'scanLegacyCommentLikes');
  await complete('closeComments', 'repairClosedComments', 'closePostInteractions', 'scanLegacyCommentLikes');
  assert.deepEqual((await get(`posts/${post}/engagement/summary`)).data(), { likes: 1, comments: 3, revision: 2 });
  assert.deepEqual((await get(`posts/${hidden}/engagement/summary`)).data(), { likes: 0, comments: 0, revision: 6 });
  assert.equal((await get(`posts/${post}/comments/${root}`)).exists, false);
  assert.equal((await get(`posts/${post}/comments/${reply}`)).get('parentId'), null);
  assert.equal((await get(`posts/${post}/comments/${nested}`)).get('parentId'), null);
  assert.equal((await get(`posts/${post}/comments/${nested}`)).get('replyToId'), undefined);
  const retained = (await get(`posts/${post}/comments/business-reply`)).data();
  assert.equal(retained.authorRestaurantId, business);
  assert.equal(retained.uid, undefined);
  assert.equal(retained.name, undefined);
  assert.equal((await get(`posts/${post}/comments/${root}/likes/${peer}`)).exists, false);
  assert.equal((await get(`posts/${post}/comments/${reply}/likes/${uid}`)).exists, false);
  assert.equal((await get(`posts/${post}/comments/${reply}/likes/${peer}`)).exists, true);
  assert.equal((await get('postInteractions/legacy-copy')).exists, false);
});

test('removes private reviews, retains restaurant reviews under opaque keys and reconciles legacy item counters', async () => {
  const item = 'espresso', brandedItem = 'mocha', own = itemReviewId(item, uid);
  const branded = itemReviewId(brandedItem, uid), beverage = 'neighborhood-bar';
  const rid = 'restaurant-reviews';
  const heldReview = target('restaurant_review', uid, { restaurantId: beverage });
  const reviewed = caseId('a');
  await seed({
    [`restaurants/${rid}`]: { name: 'Café', menuItems: [{ id: item }, { id: brandedItem }] },
    [`restaurants/${beverage}`]: { name: 'Another café', verificationStatus: 'approved' },
    [`restaurants/${rid}/menuItemReviews/${own}`]: { uid, itemId: item, rating: 5, text: 'Personal', createdAt },
    [`restaurants/${rid}/menuItemReviews/${itemReviewId(item, peer)}`]: { uid: peer, itemId: item, rating: 3, createdAt },
    [`restaurants/${rid}/menuItemReviews/${branded}`]: {
      uid, itemId: brandedItem, rating: 4, text: 'Business review', name: 'Former owner', requestId: 'private', createdAt,
      authorRestaurantId: business,
    },
    [`restaurants/${rid}/reviews/${uid}`]: { name: uid, rating: 3, text: 'Personal legacy', createdAt },
    [`moderationReports/${reviewed}`]: caseData(heldReview, {
      status: 'resolved', action: 'hide', revision: 1, subjectRestaurantId: business,
    }),
    [archive(`restaurants/${beverage}/reviews/${uid}`).path]: held(reviewed, heldReview, {
      uid, name: 'Former owner', authorRestaurantId: business, rating: 4, text: 'Kept history', createdAt,
    }),
  });
  await complete('closeHeldContent', 'closeReviews', 'closeItemReviews', 'closeLegacyReviews', 'redactModerationTargets');
  await complete('closeHeldContent', 'closeReviews', 'closeItemReviews', 'closeLegacyReviews', 'redactModerationTargets');
  const listing = (await get(`restaurants/${rid}`)).data();
  assert.deepEqual([listing.itemReviewCount, listing.itemRatingSum, listing.itemRatingAverage], [2, 7, 3.5]);
  const rating = (await get(`restaurants/${rid}/menuItemStats/${item}`)).data();
  assert.deepEqual([rating.count, rating.sum, rating.average], [1, 3, 3]);
  assert.equal((await get(`restaurants/${rid}/reviews/${uid}`)).exists, false);
  assert.deepEqual(listing.customerRating, { count: 0, average: null, distribution: [0, 0, 0, 0, 0] });
  assert.deepEqual((await get(`publicRestaurants/${rid}`)).get('customerRating'), listing.customerRating);
  assert.equal((await get(`restaurants/${rid}/menuItemReviews/${own}`)).exists, false);
  assert.equal((await get(`restaurants/${rid}/menuItemReviews/${branded}`)).exists, false);
  const businessReview = (await db.collection(`restaurants/${rid}/menuItemReviews`)
    .where('authorRestaurantId', '==', business).get()).docs[0];
  assert.notEqual(businessReview.id, branded);
  assert.equal(businessReview.get('text'), 'Business review');
  for (const field of ['uid', 'name', 'requestId']) assert.equal(businessReview.get(field), undefined);
  const staff = { uid: 'independent-staff', moderator: true };
  const cases = moderationCases(db);
  const preview = await cases.detail(staff, reviewed);
  assert.equal((await archive(`restaurants/${beverage}/reviews/${uid}`).get()).exists, false);
  assert.notEqual(preview.target.id, uid);
  assert.equal(preview.contentState, 'hidden');
  assert.deepEqual(preview.actions, ['restore']);
  await cases.decide(staff, reviewed, {
    action: 'restore', reason: 'Reviewed restaurant history', revision: preview.revision, requestId: 'restore-review-request',
  });
  const restored = await get(`restaurants/${beverage}/reviews/${preview.target.id}`);
  assert.equal(restored.get('authorRestaurantId'), business);
  assert.equal(restored.get('uid'), undefined);
});

test('anonymizes cases and audit entries while preserving outcomes and unrelated evidence', async () => {
  const about = caseId('a'), reported = caseId('b'), unrelated = caseId('c');
  const publicTarget = target('post', 'not-their-post');
  const profileTarget = target('profile', uid);
  await seed({
    [`moderationReports/${about}`]: caseData(profileTarget, { subjectUid: uid, revision: 1 }),
    [`moderationReports/${reported}`]: caseData(publicTarget, { reporterUid: uid, revision: 1 }),
    [`moderationReports/${unrelated}`]: caseData(publicTarget),
    [`moderationReports/${about}/decisions/dismiss`]: {
      target: profileTarget, actorUid: peer, reason: 'Contains personal detail', createdAt, action: 'dismiss',
    },
    [`moderationReports/${reported}/decisions/resolve`]: {
      target: publicTarget, actorUid: peer, reason: 'Contains reporter detail', createdAt, action: 'resolve',
    },
    [`moderationReports/${unrelated}/decisions/resolve`]: {
      target: publicTarget, actorUid: uid, reason: 'Prior staff action', createdAt, action: 'resolve',
    },
    [`moderationReportLimits/${uid}`]: { count: 8 },
  });
  await complete('scrubModerationCases', 'scrubModerationDecisions', 'clearReportQuota');
  await complete('scrubModerationCases', 'scrubModerationDecisions', 'clearReportQuota');
  const departedSubject = (await get(`moderationReports/${about}`)).data();
  assert.equal(departedSubject.subjectUid, undefined);
  assert.deepEqual(departedSubject.target, target('profile', about));
  assert.deepEqual(departedSubject.evidence, {});
  assert.equal(departedSubject.explanation, '');
  assert.equal(departedSubject.revision, 2);
  const redacted = await get(`moderationReports/${about}/decisions/dismiss`);
  assert.equal(redacted.get('action'), 'dismiss');
  assert.equal(redacted.get('reason'), '');
  assert.equal(redacted.get('target.id'), about);
  const departedReporter = await get(`moderationReports/${reported}`);
  assert.equal(departedReporter.get('reporterUid'), undefined);
  assert.deepEqual(departedReporter.get('evidence'), { text: 'Private snapshot' });
  assert.equal(departedReporter.get('explanation'), '');
  const audit = await get(`moderationReports/${unrelated}/decisions/resolve`);
  assert.equal(audit.get('actorUid'), undefined);
  assert.equal(audit.get('action'), 'resolve');
  assert.equal((await get(`moderationReports/${unrelated}`)).get('explanation'), 'Private explanation');
  assert.equal((await get(`moderationReportLimits/${uid}`)).exists, false);
});

test('legacy edge sweeps resume after an erased cursor and protect non-post collection groups', async () => {
  const entries = {};
  for (let n = 0; n < 165; n++) {
    const key = String(n).padStart(3, '0');
    entries[`posts/fixture-${key}/comments/c/likes/${n % 2 === 0 ? peer : uid}`] = { createdAt };
    entries[`users/${peer}/savedPosts/fixture-${key}`] = { createdAt };
    if (n % 2 === 1) entries[`accountClosureJobs/${uid}/contentPosts/fixture-${key}`] = { drained: true };
  }
  entries[`users/${uid}/savedPosts/fixture-164`] = { createdAt };
  entries[`other/system/likes/${uid}`] = { createdAt };
  await seed(entries);
  assert.equal(await steps.scanLegacySavedPosts(uid), false);
  const cursor = (await get(`accountClosureJobs/${uid}/contentWork/scan-savedPosts`)).get('cursor');
  assert.equal((await get(cursor)).exists, false);
  steps = accountClosureContentSteps(db);
  await complete('scanLegacySavedPosts', 'scanLegacyCommentLikes');
  assert.equal((await db.collection(`users/${uid}/savedPosts`).get()).size, 0);
  assert.equal((await get(`users/${peer}/savedPosts/fixture-163`)).exists, false);
  assert.equal((await get(`users/${peer}/savedPosts/fixture-164`)).exists, true);
  assert.equal((await get(`posts/fixture-001/comments/c/likes/${uid}`)).exists, false);
  assert.equal((await get(`posts/fixture-163/comments/c/likes/${uid}`)).exists, false);
  assert.equal((await get(`posts/fixture-164/comments/c/likes/${peer}`)).exists, true);
  assert.equal((await get(`other/system/likes/${uid}`)).exists, true);
});

test('a stale privileged restore cannot make the worker erase another account’s replacement content', async () => {
  const post = 'reused-post-path';
  await seed({ [`posts/${post}`]: { authorUid: uid, createdAt } });
  await complete('closePosts');
  await assert.rejects(assertContentWritable(db, db, db.doc(`posts/${post}`)), {
    status: 409, errorCode: 'content_deleted',
  });
  await seed({
    [`posts/${post}`]: { authorUid: peer, caption: 'Preserve this record' },
    [`posts/${post}/comments/other-comment`]: { uid: peer, text: 'Preserve this comment' },
  });
  await assert.rejects(steps.drainClosedPosts(uid), /already occupied/);
  assert.equal((await get(`posts/${post}`)).get('caption'), 'Preserve this record');
  assert.equal((await get(`posts/${post}/comments/other-comment`)).get('text'), 'Preserve this comment');
});
