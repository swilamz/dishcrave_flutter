import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test, { after, before, beforeEach } from 'node:test';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { collection, doc, getDoc, getDocs, setDoc, updateDoc } from 'firebase/firestore';
import { createMediaApp } from '../src/media/app.js';
import { config } from '../src/media/config.js';
import { moderationReportService } from '../src/media/moderation_reports.js';
import { openStorage } from '../src/media/storage.js';

const projectId = 'demo-dishcrave-report-intake';
const post = { type: 'post', id: 'post-example' };
const comment = { type: 'comment', id: 'comment-one', postId: post.id };
const profile = { type: 'profile', id: 'personal-author' };
const restaurant = { type: 'restaurant', id: 'restaurant-one' };
const restaurantReview = {
  type: 'restaurant_review', id: 'personal-author', restaurantId: restaurant.id,
};
const itemReview = {
  type: 'item_review', id: 'hashed-review', restaurantId: restaurant.id, itemId: 'espresso',
};
let env, admin, db, reports;

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  admin = initializeApp({ projectId }, projectId);
  db = getFirestore(admin);
  reports = moderationReportService(db, {
    resolveUser: async uid => uid === profile.id ? { disabled: false } : null,
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  const batch = db.batch();
  batch.set(db.doc('posts/post-example'), {
    authorUid: 'manager-one', authorRestaurantId: 'publisher-restaurant',
    caption: 'Public caption', media: [{ mediaId: 'public-media', privateUrl: 'exclude-me' }],
  });
  batch.set(db.doc('posts/post-example/comments/comment-one'), {
    uid: profile.id, text: 'Public comment',
  });
  batch.set(db.doc('users/personal-author'), {
    displayName: 'Food reviewer', handle: 'foodlover', email: 'private@example.test',
    draft: { bio: 'Public bio', privateField: 'exclude-me' },
  });
  batch.set(db.doc('users/manager-one'), { accountKind: 'business', displayName: 'Private manager' });
  batch.set(db.doc('restaurants/restaurant-one'), {
    name: 'Public restaurant', verificationStatus: 'approved', description: 'Coffee and pastries',
    ownerUid: 'manager-one', managerUids: ['manager-one', 'manager-two'], evidence: 'exclude-me',
  });
  batch.set(db.doc('restaurants/publisher-restaurant'), {
    name: 'Publisher restaurant', verificationStatus: 'approved',
    ownerUid: 'manager-two', managerUids: ['manager-one', 'manager-two'],
  });
  batch.set(db.doc('restaurants/restaurant-one/reviews/personal-author'), {
    uid: profile.id, rating: 3, text: 'Public restaurant review',
  });
  batch.set(db.doc('restaurants/restaurant-one/menuItemReviews/hashed-review'), {
    uid: profile.id, rating: 2, text: 'Public item review', itemId: 'espresso',
  });
  await batch.commit();
});

after(async () => {
  await env?.cleanup();
  if (admin) await deleteApp(admin);
});

const submit = (target, reason = 'spam') => reports.submit('reporter-one', { target, reason });
const deniedWith = (status, errorCode) => error => error.status === status &&
  (errorCode === undefined || error.errorCode === errorCode);
const allReports = async () => (await db.collection('moderationReports').get()).docs.map(doc => doc.data());

test('all six canonical targets capture only relevant immutable public evidence', async () => {
  for (const [target, reason] of [
    [post, 'violence'], [comment, 'harassment'], [profile, 'impersonation'],
    [restaurant, 'misleading_business'], [restaurantReview, 'fake_review'], [itemReview, 'fake_review'],
  ]) {
    assert.deepEqual(await submit(target, reason), { received: true });
  }
  await db.doc('posts/post-example').update({ caption: 'Edited after intake' });
  const result = await allReports();
  assert.equal(result.length, 6);
  const evidence = Object.fromEntries(result.map(report => [report.target.type, report.evidence]));
  assert.deepEqual(evidence.post, { text: 'Public caption', mediaIds: ['public-media'] });
  assert.deepEqual(evidence.profile, { name: 'Food reviewer', handle: 'foodlover', text: 'Public bio' });
  assert.equal(evidence.restaurant.name, 'Public restaurant');
  assert.equal(evidence.item_review.rating, 2);
  const branded = result.find(report => report.target.type === 'post');
  assert.equal(branded.subjectRestaurantId, 'publisher-restaurant');
  assert.equal(branded.subjectUid, undefined);
  assert.equal(result.find(report => report.target.type === 'comment').subjectUid, profile.id);
  for (const report of result) {
    assert.equal(report.reporterUid, 'reporter-one');
    assert.equal(report.status, 'pending');
    assert.ok(report.createdAt.toMillis() > 0);
    assert.ok(report.subjectVersion.toMillis() <= report.createdAt.toMillis());
    assert.doesNotMatch(JSON.stringify(report.evidence), /exclude-me|private@example|manager-one/);
  }
});

test('invalid reasons, forged actors, mismatched parents, private accounts and removed targets are refused', async () => {
  await assert.rejects(reports.submit(null, { target: post, reason: 'spam' }), deniedWith(401));
  for (const body of [
    { target: { ...post, id: '../users' }, reason: 'spam' },
    { target: { ...post, restaurantId: restaurant.id }, reason: 'spam' },
    { target: post, reason: 'misleading_business' },
    { target: post, reason: 'spam', reporterUid: 'forged' },
    { target: post, reason: 'spam', status: 'resolved' },
    { target: post, reason: 'spam', explanation: 'x'.repeat(2001) },
  ]) {
    await assert.rejects(reports.submit('reporter-one', body), deniedWith(400, 'invalid_report'));
  }
  for (const target of [
    { ...post, id: 'missing' }, { ...comment, postId: 'missing' },
    { ...profile, id: 'manager-one' }, { ...itemReview, itemId: 'wrong-item' },
  ]) {
    await assert.rejects(submit(target), deniedWith(404, 'report_target_unavailable'));
  }
  await db.doc('posts/post-example').delete();
  await assert.rejects(submit(comment), deniedWith(404, 'report_target_unavailable'));
  assert.deepEqual(await allReports(), []);
  assert.equal((await db.doc('moderationReportLimits/reporter-one').get()).exists, false);
});

test('a user cannot report their own profile, post, comment, reply or reviews', async () => {
  const ownPost = { type: 'post', id: 'personal-post' };
  const ownReply = { type: 'comment', postId: post.id, id: 'personal-reply' };
  const batch = db.batch();
  batch.set(db.doc('posts/personal-post'), { authorUid: profile.id });
  batch.set(db.doc(`posts/${post.id}/comments/${ownReply.id}`), {
    uid: profile.id, parentId: comment.id, text: 'Reply',
  });
  await batch.commit();

  for (const target of [profile, ownPost, comment, ownReply, restaurantReview, itemReview]) {
    await assert.rejects(
      reports.submit(profile.id, { target, reason: 'spam' }),
      deniedWith(403, 'self_report_not_allowed'),
    );
  }
  assert.deepEqual(await allReports(), []);
  const quota = db.doc(`moderationReportLimits/${profile.id}`);
  assert.equal((await quota.get()).exists, false);
  await quota.set({ count: 10, expiresAt: Timestamp.fromMillis(Date.now() + 60_000) });
  const before = (await quota.get()).data();
  await assert.rejects(
    reports.submit(profile.id, { target: ownPost, reason: 'spam' }),
    deniedWith(403, 'self_report_not_allowed'),
  );
  await db.doc(`restaurants/${restaurant.id}/reviews/${profile.id}`).set({
    rating: 3, text: 'Legacy review keyed by author UID',
  });
  await assert.rejects(
    reports.submit(profile.id, { target: restaurantReview, reason: 'spam' }),
    deniedWith(403, 'self_report_not_allowed'),
  );
  assert.deepEqual((await quota.get()).data(), before);
});

test('all authorized managers are denied reports on managed restaurant profiles and authored content', async () => {
  const businessComment = { type: 'comment', postId: post.id, id: 'business-reply' };
  const businessReview = { ...restaurantReview, id: 'business-review' };
  const businessItemReview = { ...itemReview, id: 'business-item-review' };
  const identity = { uid: 'publisher', authorRestaurantId: 'publisher-restaurant' };
  const batch = db.batch();
  batch.set(db.doc(`posts/${post.id}/comments/${businessComment.id}`), {
    ...identity, parentId: comment.id, text: 'Restaurant reply',
  });
  batch.set(db.doc(`restaurants/${restaurant.id}/reviews/${businessReview.id}`), {
    ...identity, rating: 4, text: 'Restaurant review',
  });
  batch.set(db.doc(`restaurants/${restaurant.id}/menuItemReviews/${businessItemReview.id}`), {
    authorRestaurantId: identity.authorRestaurantId, itemId: itemReview.itemId,
    rating: 4, text: 'Retained restaurant item review with uploader detached',
  });
  await batch.commit();

  const targets = [restaurant, { ...restaurant, id: 'publisher-restaurant' }, post,
    businessComment, businessReview, businessItemReview];
  for (const manager of ['manager-one', 'manager-two']) {
    for (const target of targets) {
      await assert.rejects(
        reports.submit(manager, { target, reason: 'spam' }),
        deniedWith(403, 'self_report_not_allowed'),
      );
    }
    assert.equal((await db.doc(`moderationReportLimits/${manager}`).get()).exists, false);
  }
  assert.deepEqual(await allReports(), []);

  for (const target of targets) assert.deepEqual(await submit(target), { received: true });
  assert.equal((await allReports()).length, targets.length);
});

test('restaurant mentions and parent ownership do not prevent reports on other people’s content', async () => {
  const tagged = { type: 'post', id: 'customer-tagged-post' };
  const personal = { type: 'post', id: 'other-manager-personal-post' };
  const batch = db.batch();
  batch.set(db.doc(`posts/${tagged.id}`), { authorUid: profile.id, businessRestaurantId: restaurant.id });
  batch.set(db.doc(`posts/${personal.id}`), { authorUid: 'manager-two' });
  await batch.commit();

  for (const target of [tagged, personal, comment, restaurantReview, itemReview]) {
    assert.deepEqual(await reports.submit('manager-one', { target, reason: 'spam' }), { received: true });
  }
  assert.equal((await allReports()).length, 5);
});

test('membership changes apply to new reports, while uploader ownership and historical acknowledgement persist', async () => {
  const publisher = db.doc('restaurants/publisher-restaurant');
  const newBusinessPost = { ...post, id: 'new-business-post' };
  await db.doc(`posts/${newBusinessPost.id}`).set({
    authorUid: 'manager-one', authorRestaurantId: publisher.id,
  });
  const send = (uid, target, reason = 'spam') => reports.submit(uid, { target, reason });
  await assert.rejects(send('manager-two', post), deniedWith(403, 'self_report_not_allowed'));
  await publisher.update({ managerUids: [] });
  await assert.rejects(send('manager-one', post), deniedWith(403, 'self_report_not_allowed'));
  assert.deepEqual(await send('manager-two', post), { received: true });
  await publisher.update({ managerUids: ['manager-two'] });
  await assert.rejects(send('manager-two', newBusinessPost), deniedWith(403, 'self_report_not_allowed'));
  assert.deepEqual(await send('manager-two', post, 'other'), { received: true });
  const [historical] = await allReports();
  assert.equal(historical.target.id, post.id);
  assert.equal(historical.reason, 'spam');
  assert.equal((await db.doc('moderationReportLimits/manager-two').get()).get('count'), 1);
  assert.equal((await db.doc('moderationReportLimits/manager-one').get()).exists, false);
});

test('concurrent duplicates keep the first record and retry after the target disappears', async () => {
  await Promise.all(Array.from({ length: 5 }, () => submit(post)));
  await db.doc('posts/post-example').delete();
  assert.deepEqual(await submit(post, 'privacy'), { received: true });
  const result = await allReports();
  assert.equal(result.length, 1);
  assert.equal(result[0].reason, 'spam');
  assert.equal((await db.doc('moderationReportLimits/reporter-one').get()).get('count'), 1);
});

test('durable per-account quota is shared across service instances and resets on expiry', async () => {
  let now = 1000;
  const first = moderationReportService(db, { now: () => now });
  const second = moderationReportService(db, { now: () => now });
  const targets = Array.from({ length: 11 }, (_, index) => ({ ...post, id: `post-${index}` }));
  const batch = db.batch();
  for (const { id } of targets) batch.set(db.doc(`posts/${id}`), { caption: id });
  await batch.commit();
  const send = (service, target, uid = 'reporter-one') => service.submit(uid, { target, reason: 'spam' });
  for (const [index, target] of targets.slice(0, 9).entries()) {
    await send(index % 2 === 0 ? first : second, target);
  }
  const results = await Promise.allSettled([
    send(first, targets[9]),
    send(second, targets[10]),
  ]);
  assert.equal(results.filter(result => result.status === 'fulfilled').length, 1);
  assert.equal(results.find(result => result.status === 'rejected').reason.errorCode, 'report_limit');
  assert.equal((await allReports()).length, 10);
  await send(first, targets[10], 'reporter-two');
  await send(second, targets[0]);
  now += 24 * 60 * 60 * 1000 + 1;
  const blocked = targets[results[0].status === 'rejected' ? 9 : 10];
  await send(first, blocked);
  assert.equal((await db.doc('moderationReportLimits/reporter-one').get()).get('count'), 1);
});

test('report, quota and outcome storage denies direct reads and writes even with client admin claims', async () => {
  await submit(post);
  const created = (await db.collection('moderationReports').get()).docs[0];
  for (const context of [
    env.unauthenticatedContext(),
    env.authenticatedContext('reporter-one'),
    env.authenticatedContext('manager-one'),
    env.authenticatedContext('moderator', { moderator: true }),
    env.authenticatedContext('administrator', { admin: true }),
  ]) {
    const client = context.firestore();
    const ref = doc(client, created.ref.path);
    await assertFails(getDoc(ref));
    await assertFails(getDocs(collection(client, 'moderationReports')));
    await assertFails(setDoc(doc(client, 'moderationReports', 'forged'), { status: 'pending' }));
    await assertFails(updateDoc(ref, { status: 'dismissed' }));
    await assertFails(getDoc(doc(client, 'moderationReportLimits', 'reporter-one')));
  }
});

test('HTTP report intake derives UID from verified authentication and keeps its response private', async () => {
  const root = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-report-test-'));
  const settings = config({ MEDIA_STORAGE_ROOT: root });
  let storage, server;
  try {
    storage = await openStorage(settings);
    server = createMediaApp({
      config: settings, storage,
      services: {
        verify: async token => ({
          'test-token': { uid: 'verified-reporter' },
          'publisher-token': { uid: 'manager-one' },
          'manager-token': { uid: 'manager-two' },
        })[token] ?? null,
        moderationReports: reports,
      },
    }).listen(0, '127.0.0.1');
    await once(server, 'listening');
    const endpoint = `http://127.0.0.1:${server.address().port}/v1/safety/reports`;
    const send = (token, data) => fetch(endpoint, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: `Bearer ${token}` } : {}) },
      body: JSON.stringify(data),
    });
    const request = { target: post, reason: 'privacy', explanation: '  explanation  ' };
    assert.equal((await send(null, request)).status, 401);
    assert.equal((await send('invalid', request)).status, 401);
    assert.equal((await send('test-token', { ...request, reporterUid: 'forged' })).status, 400);
    assert.equal((await send('manager-token', { ...request, actorRestaurantId: restaurant.id })).status, 400);
    for (const token of ['publisher-token', 'manager-token']) {
      const denied = await send(token, request);
      assert.equal(denied.status, 403);
      assert.deepEqual(await denied.json(), {
        error: "You can't report your own account or content.", errorCode: 'self_report_not_allowed',
      });
    }
    assert.deepEqual(await allReports(), []);
    for (const uid of ['manager-one', 'manager-two']) {
      assert.equal((await db.doc(`moderationReportLimits/${uid}`).get()).exists, false);
    }
    const response = await send('test-token', request);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { received: true });
    const [report] = await allReports();
    assert.equal(report.reporterUid, 'verified-reporter');
    assert.equal(report.explanation, 'explanation');
  } finally {
    if (server?.listening) await new Promise(resolve => server.close(resolve));
    await storage?.close();
    await rm(root, { recursive: true, force: true });
  }
});
