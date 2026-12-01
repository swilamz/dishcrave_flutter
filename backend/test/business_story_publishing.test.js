import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { DatabaseSync } from 'node:sqlite';
import test, { after, before } from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { createMediaApp } from '../src/media/app.js';
import { firestoreServices } from '../src/media/firebase.js';

let app, db, services;
const restaurant = (managerUids, address, id) => ({
  verificationStatus: 'approved', managerUids, address,
  menuItems: [{ id, name: id, priceCents: 2500 }],
});
const alice = 'restaurant-manager';
const bob = 'personal-reviewer';
const story = {
  authorUid: alice, authorRestaurantId: 'cafe-a', publishKey: 'original-request',
  caption: 'Today’s special', category: 'Coffee', location: 'Untrusted location', media: [],
};
const reads = async id => (await db.doc(`posts/${id}`).get()).data();
const deniedTag = { status: 400, errorCode: 'business_story_restaurant_mismatch' };
const deniedProduct = { status: 400, errorCode: 'story_menu_item_unavailable' };

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  app = initializeApp({ projectId: 'demo-dishcrave-business-story' }, 'business-story-test');
  db = getFirestore(app);
  services = firestoreServices(db, {});
  const batch = db.batch();
  batch.set(db.doc('restaurants/cafe-a'), restaurant([alice], '10 Official Street', 'flat-white'));
  batch.set(db.doc('restaurants/cafe-b'), restaurant([alice], '20 Official Street', 'iced-latte'));
  batch.set(db.doc('restaurants/cafe-c'), restaurant(['another-owner'], '', 'cappuccino'));
  batch.set(db.doc(`users/${alice}`), { accountKind: 'business' });
  batch.set(db.doc(`users/${bob}`), { accountKind: 'reviewer', displayName: 'A Diner' });
  await batch.commit();
});

after(async () => {
  if (app) await deleteApp(app);
});

test('business products and official location belong to the author restaurant', async () => {
  const id = `own-product-${randomUUID()}`;
  const payload = { ...story, businessMenuItemId: 'flat-white' };
  await services.publish(id, payload);
  const published = await reads(id);
  assert.equal(published.authorUid, alice);
  assert.equal(published.authorRestaurantId, 'cafe-a');
  assert.equal(published.businessRestaurantId, null);
  assert.equal(published.businessMenuItemId, 'flat-white');
  assert.equal(published.location, '10 Official Street');
  assert.equal(published.authorName, undefined);
  assert.equal((await db.doc(`users/${alice}/notifications/mention_${id}`).get()).exists, false);
  const retry = await services.publish(id, payload);
  assert.equal(retry.createdAt.toMillis(), published.createdAt.toMillis());
  await assert.rejects(services.publish(id, { ...payload, authorRestaurantId: 'cafe-b' }), { status: 409 });
  await assert.rejects(services.publish(id, { ...payload, businessRestaurantId: 'cafe-b' }), deniedTag);
  const cafe = db.doc('restaurants/cafe-a');
  await cafe.update({ managerUids: [] });
  try {
    await assert.rejects(services.publish(id, payload), { status: 403 });
  } finally {
    await cafe.update({ managerUids: [alice] });
  }

  const general = await services.publish(`general-${randomUUID()}`, {
    ...story, authorRestaurantId: 'cafe-b', businessRestaurantId: 'cafe-b',
  });
  assert.equal(general.authorRestaurantId, 'cafe-b');
  assert.equal(general.businessRestaurantId, null);
  assert.equal(general.businessMenuItemId, null);
  assert.equal(general.location, '20 Official Street');

  const withoutAddress = await services.publish(`without-address-${randomUUID()}`, {
    ...story, authorUid: 'another-owner', authorRestaurantId: 'cafe-c',
  });
  assert.equal(withoutAddress.authorRestaurantId, 'cafe-c');
  assert.equal(withoutAddress.location, '');
});

test('a manager cannot tag another managed restaurant or forge products or authorship', async () => {
  for (const [changes, error] of [
    [{ businessRestaurantId: 'cafe-b', businessMenuItemId: 'iced-latte' }, deniedTag],
    [{ businessMenuItemId: 'iced-latte' }, deniedProduct],
    [{ businessMenuItemId: 'deleted-item' }, deniedProduct],
    [{ restaurantId: 12 }, deniedTag],
    [{ authorRestaurantId: 'cafe-does-not-exist' }, { status: 403 }],
    [{ authorRestaurantId: 'cafe-c' }, { status: 403 }],
    [{ authorUid: bob }, { status: 403 }],
    [{ authorRestaurantId: null }, { status: 403 }],
    [{ authorRestaurantId: undefined }, { status: 403 }],
  ]) {
    const id = `denied-${randomUUID()}`;
    await assert.rejects(services.publish(id, { ...story, ...changes }), error);
    assert.equal(await reads(id), undefined);
  }
});

test('personal publishing still tags restaurants and the corresponding menu items', async () => {
  const id = `personal-${randomUUID()}`;
  await services.publish(id, {
    ...story, authorUid: bob, authorRestaurantId: null, businessRestaurantId: 'cafe-c',
    businessMenuItemId: 'cappuccino', location: 'My dining notes',
  });
  const personal = await reads(id);
  assert.equal(personal.authorRestaurantId, undefined);
  assert.equal(personal.authorName, 'A Diner');
  assert.equal(personal.businessRestaurantId, 'cafe-c');
  assert.equal(personal.businessMenuItemId, 'cappuccino');
  assert.equal(personal.location, 'My dining notes');
  assert.equal((await db.doc(`users/another-owner/notifications/mention_${id}`).get()).exists, true);
  await services.editPost(id, bob, { caption: 'Updated dining notes', expectedRevision: 0 });
  const edited = await reads(id);
  assert.equal(edited.businessRestaurantId, 'cafe-c');
  assert.equal(edited.businessMenuItemId, 'cappuccino');
});

test('pending or removed products cannot be attached to a new story or an edit', async () => {
  const cafe = db.doc('restaurants/cafe-a');
  const originalMenu = (await cafe.get()).data().menuItems;
  const postId = `removed-product-${randomUUID()}`;
  await services.publish(postId, { ...story, businessMenuItemId: 'flat-white' });
  try {
    await cafe.update({ menuItems: [{ ...originalMenu[0], reviewStatus: 'pending' }] });
    await assert.rejects(services.publish(`pending-${randomUUID()}`, { ...story, businessMenuItemId: 'flat-white' }), deniedProduct);
    await cafe.update({ menuItems: [] });
    await assert.rejects(services.publish(`removed-${randomUUID()}`, { ...story, businessMenuItemId: 'flat-white' }), deniedProduct);
    await assert.rejects(services.editPost(postId, alice, { caption: 'Update', expectedRevision: 0 }), deniedProduct);
    await services.editPost(postId, alice, { caption: 'General promotion', expectedRevision: 0, businessMenuItemId: null });
    assert.equal((await reads(postId)).businessMenuItemId, null);
    assert.equal((await reads(postId)).authorRestaurantId, 'cafe-a');
  } finally {
    await cafe.update({ menuItems: originalMenu });
  }
});

test('business edits preserve authorship and require explicit correction of legacy tags', async () => {
  const id = `legacy-${randomUUID()}`;
  await db.doc(`posts/${id}`).set({
    ...story, businessRestaurantId: 'cafe-b', businessMenuItemId: 'iced-latte',
    createdAt: Timestamp.now(), revision: 0,
  });
  const edit = { caption: 'Updated story', category: 'Coffee', expectedRevision: 0 };
  await assert.rejects(services.editPost(id, alice, edit), deniedTag);
  await assert.rejects(services.editPost(id, alice, { ...edit, authorRestaurantId: 'cafe-b' }), { status: 400 });
  await assert.rejects(services.editPost(id, alice, {
    ...edit, businessRestaurantId: null, businessMenuItemId: 'iced-latte',
  }), deniedProduct);
  assert.equal((await reads(id)).businessRestaurantId, 'cafe-b');
  await services.editPost(id, alice, {
    ...edit, businessRestaurantId: null, businessMenuItemId: 'flat-white', location: 'Wrong street',
  });
  const updated = await reads(id);
  assert.equal(updated.revision, 1);
  assert.equal(updated.authorRestaurantId, 'cafe-a');
  assert.equal(updated.businessRestaurantId, null);
  assert.equal(updated.businessMenuItemId, 'flat-white');
  assert.equal(updated.location, '10 Official Street');

  const sharedId = `legacy-shared-item-${randomUUID()}`;
  await db.doc(`posts/${sharedId}`).set({
    ...story, businessRestaurantId: 'cafe-b', businessMenuItemId: 'flat-white',
    createdAt: Timestamp.now(), revision: 0,
  });
  await assert.rejects(services.editPost(sharedId, alice, {
    ...edit, businessRestaurantId: null,
  }), deniedProduct);
  await services.editPost(sharedId, alice, {
    ...edit, businessRestaurantId: null, businessMenuItemId: null,
  });
  assert.equal((await reads(sharedId)).businessMenuItemId, null);

  const cafe = db.doc('restaurants/cafe-a');
  await cafe.update({ managerUids: [] });
  try {
    await assert.rejects(services.publish(`revoked-${randomUUID()}`, story), { status: 403 });
    await assert.rejects(services.editPost(id, alice, { ...edit, expectedRevision: 1 }), { status: 403 });
  } finally {
    await cafe.update({ managerUids: [alice] });
  }
});

test('HTTP publishing refuses a competing tag and keeps the same upload retryable', async t => {
  const post = `http-story-${randomUUID()}`;
  const mediaId = randomUUID();
  const disk = new DatabaseSync(':memory:');
  disk.exec('CREATE TABLE media (id TEXT PRIMARY KEY, uid TEXT, post TEXT, type TEXT, state TEXT)');
  disk.prepare('INSERT INTO media VALUES (?, ?, ?, ?, ?)').run(mediaId, alice, post, 'image', 'ready');
  const storage = { db: disk, get: id => disk.prepare('SELECT * FROM media WHERE id=?').get(id) };
  const server = createMediaApp({
    config: {}, storage,
    services: { ...services, verify: async () => ({ uid: alice }) },
  }).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    await new Promise(resolve => server.close(resolve));
    disk.close();
  });
  const request = (path, method, body) => fetch(`http://127.0.0.1:${server.address().port}/v1/posts/${post}${path}`, {
    method, headers: { Authorization: 'Bearer test-token', 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const payload = { caption: 'Fresh coffee', category: 'Coffee', authorRestaurantId: 'cafe-a', mediaIds: [mediaId] };
  const expired = await request('/publish', 'POST', { ...payload, mediaIds: [randomUUID()] });
  assert.equal(expired.status, 403);
  assert.equal((await expired.json()).errorCode, 'story_media_unavailable');
  assert.equal(await reads(post), undefined);
  const foreignMediaId = randomUUID();
  disk.prepare('INSERT INTO media VALUES (?, ?, ?, ?, ?)').run(foreignMediaId, bob, post, 'image', 'ready');
  const foreign = await request('/publish', 'POST', { ...payload, mediaIds: [foreignMediaId] });
  assert.equal(foreign.status, 403);
  assert.equal((await foreign.json()).errorCode, 'story_media_unavailable');
  assert.equal(storage.get(foreignMediaId).state, 'ready');
  assert.equal(await reads(post), undefined);
  const forged = await request('/publish', 'POST', { ...payload, authorUid: bob });
  assert.equal(forged.status, 400);
  const rejected = await request('/publish', 'POST', { ...payload, businessRestaurantId: 'cafe-b' });
  assert.equal(rejected.status, 400);
  assert.equal((await rejected.json()).errorCode, deniedTag.errorCode);
  assert.equal(storage.get(mediaId).state, 'ready');
  assert.equal(await reads(post), undefined);
  assert.equal((await request('/publish', 'POST', { ...payload, businessMenuItemId: 'flat-white' })).status, 200);
  assert.equal(storage.get(mediaId).state, 'published');
  assert.equal((await reads(post)).authorUid, alice);
  const switched = await request('', 'PATCH', {
    caption: 'Edited', category: 'Coffee', expectedRevision: 0, authorRestaurantId: 'cafe-b',
  });
  assert.equal(switched.status, 400);
  const edited = await request('', 'PATCH', { caption: 'Edited', category: 'Coffee', expectedRevision: 0 });
  assert.equal(edited.status, 200);
  assert.equal((await reads(post)).businessMenuItemId, 'flat-white');
});
