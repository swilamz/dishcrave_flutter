import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test, { after, before, beforeEach } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { collection, doc, getDoc, getDocs, orderBy, query, setDoc, updateDoc } from 'firebase/firestore';
import { createMediaApp } from '../src/media/app.js';
import { config } from '../src/media/config.js';
import { firestoreServices } from '../src/media/firebase.js';
import { pruneModerationEvidence } from '../src/media/moderation_retention.js';
import { itemReviewId } from '../src/media/item_reviews.js';
import { openStorage } from '../src/media/storage.js';

const projectId = 'demo-dishcrave-moderation';
const staff = { uid: 'staff', moderator: true };
const adminActor = { uid: 'admin', admin: true };
const reporter = { uid: 'reporter' };
const moderatorCase = (uid, type, id, extra) => ({
  actor: uid, target: { type, id, ...extra },
});
const writer = 'writer';
const post = 'reported-post';
const mediaId = 'reported-image';
const restaurant = 'example-cafe';
const item = 'espresso';
const reviewId = itemReviewId(item, writer);
let env, admin, db, services;
const get = path => db.doc(path).get();
const detail = id => services.moderationCases.detail(staff, id);
const stale = { status: 409, errorCode: 'moderation_stale' };
const held = { status: 409, errorCode: 'content_moderated' };
const input = (action, suffix, more = {}) => ({
  action, reason: 'Documented policy decision', requestId: `review-request-${suffix}`, revision: 0, ...more,
});

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  admin = initializeApp({ projectId }, projectId);
  db = getFirestore(admin);
  services = firestoreServices(db, {
    getUser: async uid => ({ uid, disabled: false }),
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  const batch = db.batch();
  const createdAt = new Date('2026-02-05T12:00Z');
  batch.set(db.doc(`posts/${post}`), {
    authorUid: writer, caption: 'Evidence at submission',
    media: [{ mediaId, mediaType: 'image' }], createdAt,
  });
  batch.set(db.doc(`posts/${post}/engagement/summary`), { likes: 0, comments: 2, revision: 0 });
  batch.set(db.doc(`posts/${post}/comments/reported`), { uid: writer, text: 'A comment', createdAt });
  batch.set(db.doc(`posts/${post}/comments/reply`), {
    uid: 'reader', text: 'A reply', parentId: 'reported', createdAt,
  });
  batch.set(db.doc(`posts/${post}/comments/reported/likes/reader`), { createdAt });
  batch.set(db.doc(`restaurants/${restaurant}`), {
    name: 'Café', verificationStatus: 'approved', managerUids: [adminActor.uid],
    menuItems: [{ id: item }], itemReviewCount: 1, itemRatingSum: 4, itemRatingAverage: 4,
  });
  batch.set(db.doc(`restaurants/${restaurant}/reviews/${writer}`), { uid: writer, rating: 4, text: 'Cafe review' });
  batch.set(db.doc(`restaurants/${restaurant}/menuItemReviews/${reviewId}`), {
    uid: writer, itemId: item, rating: 4, text: 'Item review',
  });
  batch.set(db.doc(`restaurants/${restaurant}/menuItemStats/${item}`), {
    itemId: item, count: 1, sum: 4, average: 4,
  });
  batch.set(db.doc(`users/${writer}`), { displayName: 'Reviewer', email: 'private@example.test' });
  await batch.commit();
});

after(async () => {
  await env?.cleanup();
  if (admin) await deleteApp(admin);
});

async function report(type, id, extra = {}, actor = reporter.uid) {
  const request = moderatorCase(actor, type, id, extra);
  await services.moderationReports.submit(request.actor, {
    target: request.target, reason: 'privacy', explanation: 'Private explanation',
  });
  return (await services.moderationCases.search(staff, { type })).cases
    .find(row => row.target.id === id).id;
}

async function hide(id, suffix, actor = staff) {
  const current = await detail(id);
  return services.moderationCases.decide(actor, id, input('hide', suffix, {
    revision: current.revision, subjectVersion: current.subjectVersion,
  }));
}

test('role gates control the query, original evidence, and append-only decision history', async () => {
  const id = await report('post', post);
  await assert.rejects(services.moderationCases.search(reporter, {}), { status: 403 });
  await assert.rejects(services.moderationCases.detail(reporter, id), { status: 403 });
  await assert.rejects(services.moderationCases.decide(reporter, id, input('dismiss', 'forged')), { status: 403 });
  assert.equal((await services.moderationCases.search(adminActor, { status: 'pending', type: 'post', reason: 'privacy' })).cases.length, 1);
  const info = await detail(id);
  assert.equal(info.explanation, 'Private explanation');
  assert.equal(info.reporterUid, undefined);
  assert.equal(info.history.length, 0);
  await assert.rejects(services.moderationCases.decide({ uid: 'reporter', moderator: true }, id, input('dismiss', 'self')), { status: 403 });
  const decision = input('dismiss', 'correct');
  assert.deepEqual(await services.moderationCases.decide(staff, id, decision), { status: 'dismissed', revision: 1 });
  assert.deepEqual(await services.moderationCases.decide(staff, id, decision), { status: 'dismissed', revision: 1 });
  await assert.rejects(services.moderationCases.decide(staff, id, { ...decision, reason: 'Changed reason' }), stale);
  const decided = await detail(id);
  assert.equal(decided.history.length, 1);
  assert.equal(decided.history[0].actorUid, 'staff');
  for (const client of [env.authenticatedContext('reporter'), env.authenticatedContext('staff', { moderator: true })]) {
    const firestore = client.firestore();
    await assertFails(getDoc(doc(firestore, `moderationReports/${id}`)));
    await assertFails(getDocs(collection(firestore, `moderationReports/${id}/decisions`)));
    await assertFails(updateDoc(doc(firestore, `moderationReports/${id}/decisions/${decision.requestId}`), { actorUid: 'other' }));
  }
});

test('queue cursor is stable at equal timestamps with type, status, reason and date filters', async () => {
  const batch = db.batch();
  for (let n = 0; n < 29; n++) {
    const key = (n + 1).toString(16).padStart(64, '0');
    batch.set(db.doc(`moderationReports/${key}`), {
      target: { type: 'comment', id: `comment-${n}`, postId: post },
      status: 'pending', reason: 'spam', revision: 0, createdAt: new Date('2026-02-05T23:55:00Z'),
    });
  }
  await batch.commit();
  const filters = { status: 'pending', type: 'comment', reason: 'spam', from: '2026-02-05', through: '2026-02-05' };
  const first = await services.moderationCases.search(staff, filters);
  const second = await services.moderationCases.search(staff, { ...filters, after: first.next });
  assert.equal(first.cases.length, 25);
  assert.equal(second.cases.length, 4);
  assert.equal(second.next, null);
  assert.equal(new Set([...first.cases, ...second.cases].map(row => row.id)).size, 29);
  assert.equal((await services.moderationCases.search(staff, { ...filters, through: '2026-02-06', from: '2026-02-06' })).cases.length, 0);
  await assert.rejects(services.moderationCases.search(staff, { from: '2026-02-31' }), { status: 400 });
  const indices = JSON.parse(await readFile(new URL('../../firestore.indexes.json', import.meta.url)));
  assert.ok(indices.indexes.some(index => index.collectionGroup === 'moderationReports' &&
    index.fields.map(field => field.fieldPath).join(',') === 'status,target.type,reason,createdAt'));
});

test('restaurant corrections are private, idempotent and decided by an independent administrator', async () => {
  const listing = `restaurants/${restaurant}`;
  await db.doc(listing).update({ address: 'Original address' });
  const change = {
    target: { type: 'restaurant', id: restaurant },
    reason: 'correction_address', explanation: 'The entrance is on the next street.',
  };
  await assert.rejects(services.moderationReports.submit(reporter.uid, { ...change, explanation: '' }), { status: 400 });
  await Promise.all([
    services.moderationReports.submit(reporter.uid, change),
    services.moderationReports.submit(reporter.uid, change),
  ]);
  const { cases } = await services.moderationCases.search(staff, { reason: change.reason });
  assert.equal(cases.length, 1);
  const [{ id }] = cases;
  const independent = { uid: 'independent-admin', admin: true };
  assert.deepEqual((await detail(id)).actions, []);
  const initial = await services.moderationCases.detail(independent, id);
  assert.deepEqual(initial.actions, ['approve_correction', 'reject_correction']);
  assert.equal(initial.evidence.address, 'Original address');
  const approval = input('approve_correction', 'correction', { subjectVersion: initial.subjectVersion });
  for (const forbidden of [staff, adminActor, { ...reporter, admin: true }]) {
    await assert.rejects(services.moderationCases.decide(forbidden, id, approval), { status: 403 });
  }
  await assert.rejects(services.moderationCases.decide(independent, id, input('resolve', 'wrong-action')), stale);
  await db.doc(listing).update({ address: 'Updated by the catalog team' });
  await assert.rejects(services.moderationCases.decide(independent, id, approval), stale);
  const current = await services.moderationCases.detail(independent, id);
  const decision = { ...approval, subjectVersion: current.subjectVersion };
  const outcomes = await Promise.allSettled([
    services.moderationCases.decide(independent, id, decision),
    services.moderationCases.decide(independent, id, input('reject_correction', 'correction-rejection')),
  ]);
  const failures = outcomes.filter(option => option.status === 'rejected');
  assert.equal(outcomes.filter(option => option.status === 'fulfilled').length, 1,
    failures.map(({ reason }) => reason.message).join(' | '));
  assert.equal(outcomes.find(option => option.status === 'rejected').reason.status, 409);
  const result = await services.moderationCases.detail(independent, id);
  const approved = result.status === 'resolved';
  assert.deepEqual(await services.moderationCases.decide(independent, id,
    approved ? decision : input('reject_correction', 'correction-rejection')),
  { status: approved ? 'resolved' : 'dismissed', revision: 1 });
  assert.equal(result.history[0].action, approved ? 'approve_correction' : 'reject_correction');
  assert.equal(result.history[0].actorUid, independent.uid);
  assert.equal(result.history.length, 1);
  assert.equal((await get(listing)).get('address'), 'Updated by the catalog team');
  await assertFails(getDoc(doc(env.authenticatedContext(reporter.uid).firestore(), `moderationReports/${id}`)));
});

test('staff must review a changed subject and competing decisions commit exactly one outcome', async () => {
  const id = await report('post', post);
  const original = await detail(id);
  await db.doc(`posts/${post}`).update({ caption: 'Edited content' });
  await assert.rejects(services.moderationCases.decide(staff, id, input('hide', 'stale', { subjectVersion: original.subjectVersion })), stale);
  const current = await detail(id);
  assert.equal(current.evidence.text, 'Evidence at submission');
  assert.equal(current.currentEvidence.text, 'Edited content');
  const options = await Promise.allSettled([
    services.moderationCases.decide(staff, id, input('hide', 'competing', { subjectVersion: current.subjectVersion })),
    services.moderationCases.decide(adminActor, id, input('resolve', 'competing')),
  ]);
  assert.equal(options.filter(option => option.status === 'fulfilled').length, 1);
  assert.equal(options.find(option => option.status === 'rejected').reason.status, 409);
  assert.equal((await detail(id)).history.length, 1);
});

test('a held post leaves public feeds and prevents re-publishing or deleting its media', async () => {
  const id = await report('post', post);
  await hide(id, 'published-post');
  const publicDb = env.authenticatedContext(writer).firestore();
  await assertFails(getDocs(query(collection(publicDb, 'posts'), orderBy('createdAt', 'desc'))));
  assert.equal((await services.community.read(writer,{kind:'posts'})).docs.length,0);
  await assertFails(getDocs(collection(publicDb, `posts/${post}/comments`)));
  await assert.rejects(services.publish(post, { authorUid: writer }), held);
  await assert.rejects(services.deletePost(post, writer), held);
  await assert.rejects(services.assertPostWritable(post), held);
  const preview = await detail(id);
  assert.equal(preview.contentState, 'hidden');
  assert.deepEqual(preview.actions, ['restore']);
  assert.deepEqual(preview.history[0].visibility, { before: 'active', after: 'hidden' });
  assert.equal(await services.moderationCases.evidencePost(staff, id, mediaId), post);
  await assert.rejects(services.moderationCases.evidencePost(staff, id, 'other-media'), { status: 404 });
  await assert.rejects(services.moderationCases.evidencePost(reporter, id, mediaId), { status: 403 });
  const archives = await db.collection('moderationContent').get();
  assert.equal(archives.size, 1);
  await assertFails(getDoc(doc(publicDb, archives.docs[0].ref.path)));
  await services.moderationCases.decide(adminActor, id, input('restore', 'restored-post', { revision: 1 }));
  assert.equal((await get(`posts/${post}`)).get('caption'), 'Evidence at submission');
  assert.equal((await get(`posts/${post}/comments/reported`)).exists, true);
  assert.equal((await detail(id)).history.length, 2);
});

test('comment and review holds reconcile public totals and cannot be overwritten', async () => {
  const comment = await report('comment', 'reported', { postId: post });
  const restaurantReview = await report('restaurant_review', writer, { restaurantId: restaurant });
  const itemReview = await report('item_review', reviewId, { restaurantId: restaurant, itemId: item });
  await hide(comment, 'hidden-comment');
  await hide(restaurantReview, 'hidden-review');
  assert.deepEqual((await get(`publicRestaurants/${restaurant}`)).get('customerRating'), {
    count: 0, average: null, distribution: [0, 0, 0, 0, 0],
  });
  await hide(itemReview, 'hidden-item');
  await assert.rejects(services.engagement.comment(writer, post, 'reported', { text: 'Replacement' }), held);
  await assert.rejects(services.social.review(writer, restaurant, { rating: 4, text: 'Replacement' }), held);
  await assert.rejects(services.itemReview(writer, restaurant, item, {
    rating: 4, text: 'Replacement', requestId: 'rewrite-item', expectedRevision: 0,
  }), held);
  assert.equal((await get(`posts/${post}/engagement/summary`)).get('comments'), 1);
  assert.equal((await get(`posts/${post}/comments/reply`)).exists, true);
  assert.equal((await get(`restaurants/${restaurant}/menuItemStats/${item}`)).get('count'), 0);
  assert.equal((await get(`restaurants/${restaurant}`)).get('itemRatingAverage'), null);
  const publicDb = env.authenticatedContext('reader').firestore();
  await assertFails(getDocs(collection(publicDb, `posts/${post}/comments/reported/likes`)));
  await assertFails(getDocs(collection(publicDb, `restaurants/${restaurant}/reviews`)));
  assert.equal((await services.community.read('reader',{kind:'reviews',parent:restaurant})).docs.length,0);
  await assertFails(getDocs(collection(publicDb, `restaurants/${restaurant}/menuItemReviews`)));
  assert.equal((await services.community.read('reader',{kind:'menuItemReviews',parent:restaurant,item})).docs.length,0);
  for (const [id, suffix] of [[comment, 'show-comment'], [restaurantReview, 'show-review'], [itemReview, 'show-item']]) {
    const body = input('restore', suffix, { revision: 1 });
    await services.moderationCases.decide(staff, id, body);
    await services.moderationCases.decide(staff, id, body);
  }
  assert.equal((await get(`posts/${post}/engagement/summary`)).get('comments'), 2);
  assert.equal((await get(`restaurants/${restaurant}/menuItemStats/${item}`)).get('count'), 1);
  assert.equal((await get(`restaurants/${restaurant}`)).get('itemRatingAverage'), 4);
  assert.deepEqual((await get(`publicRestaurants/${restaurant}`)).get('customerRating'), {
    count: 1, average: 4, distribution: [0, 0, 0, 1, 0],
  });
});

test('restaurant managers can report customer reviews but cannot decide cases about their own listing', async () => {
  const restaurantReview = {
    target: { type: 'restaurant_review', id: writer, restaurantId: restaurant },
    reason: 'fake_review', explanation: 'This review appears to be fabricated.',
  };
  const itemReview = {
    target: { type: 'item_review', id: reviewId, restaurantId: restaurant, itemId: item },
    reason: 'fake_review', explanation: 'This item review appears to be fabricated.',
  };
  assert.deepEqual(await services.moderationReports.submit(adminActor.uid, restaurantReview), { received: true });
  assert.deepEqual(await services.moderationReports.submit(adminActor.uid, itemReview), { received: true });

  const restaurantCase = await report('restaurant_review', writer, { restaurantId: restaurant });
  const itemCase = await report('item_review', reviewId, { restaurantId: restaurant, itemId: item });
  await assert.rejects(
    services.moderationCases.decide(adminActor, restaurantCase, input('resolve', 'owner-review')),
    { status: 403 },
  );
  await assert.rejects(
    services.moderationCases.decide(adminActor, itemCase, input('resolve', 'owner-item-review')),
    { status: 403 },
  );
});

test('profile and restaurant cases receive policy decisions while leaving identities intact', async () => {
  const profile = await report('profile', writer);
  const listing = await report('restaurant', restaurant);
  assert.deepEqual((await detail(profile)).actions, ['dismiss', 'resolve']);
  await assert.rejects(hide(listing, 'invalid-listing'), stale);
  await assert.rejects(services.moderationCases.decide(adminActor, listing, input('dismiss', 'conflicted')), { status: 403 });
  await services.moderationCases.decide(staff, listing, input('resolve', 'listing'));
  assert.equal((await get(`restaurants/${restaurant}`)).get('verificationStatus'), 'approved');
  assert.equal((await get(`users/${writer}`)).exists, true);
});

test('authenticated HTTP thumbnails are case scoped and hidden originals remain private', async () => {
  const id = await report('post', post);
  await hide(id, 'hidden-image');
  const root = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-moderation-'));
  const settings = config({ MEDIA_STORAGE_ROOT: root });
  let storage, server;
  try {
    storage = await openStorage(settings);
    storage.db.prepare(`INSERT INTO media (id,uid,post,slot,state,type,mime,created)
      VALUES (?,?,?,0,'published','image','image/jpeg',?)`).run(mediaId, writer, post, Date.now());
    await writeFile(storage.file(mediaId, true), Buffer.from('illustrative bytes'));
    server = createMediaApp({
      config: settings, storage,
      services: { ...services, verify: async token => token === 'staff' ? staff : token === 'public' ? reporter : null },
    }).listen(0, '127.0.0.1');
    await once(server, 'listening');
    const getHttp = (url, bearer) => fetch(`http://127.0.0.1:${server.address().port}${url}`, {
      headers: bearer ? { Authorization: `Bearer ${bearer}` } : {},
    });
    const endpoint = `/v1/safety/moderation/cases/${id}/thumbnails/${mediaId}`;
    assert.equal((await getHttp(endpoint)).status, 401);
    assert.equal((await getHttp(endpoint, 'public')).status, 403);
    assert.equal((await getHttp(`/v1/media/${mediaId}/thumbnail`, 'public')).status, 404);
    const evidence = await getHttp(endpoint, 'staff');
    assert.equal(evidence.status, 200);
    assert.match(evidence.headers.get('cache-control'), /no-store/);
    assert.equal(await evidence.text(), 'illustrative bytes');
  } finally {
    if (server?.listening) await new Promise(resolve => server.close(resolve));
    await storage?.close();
    await rm(root, { recursive: true, force: true });
  }
});

test('retention clears submitted evidence while preserving audit and restoration', async () => {
  const kept = await report('comment', 'reply', { postId: post });
  const held = await report('post', post);
  await hide(held, 'retention-held');
  const oneDay = 24 * 60 * 60 * 1000;
  assert.equal(await pruneModerationEvidence(db, 60), 0);
  assert.equal(await pruneModerationEvidence(db, 60, Date.now() + 61 * oneDay), 1);
  assert.equal(await pruneModerationEvidence(db, 60, Date.now() + 61 * oneDay), 0);
  const archivedCase = await detail(held);
  assert.deepEqual(archivedCase.evidence, {});
  assert.equal(archivedCase.explanation, '');
  assert.equal(archivedCase.history[0].reason, 'Documented policy decision');
  assert.equal((await detail(kept)).evidence.text, 'A reply');
  await assert.rejects(services.moderationCases.evidencePost(staff, held, mediaId), { status: 404 });
  await services.moderationCases.decide(adminActor, held, input('restore', 'retention-restored', { revision: 1 }));
  assert.equal((await get(`posts/${post}`)).get('caption'), 'Evidence at submission');
});
