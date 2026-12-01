import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test, { after, before } from 'node:test';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { doc, getDoc, setDoc } from 'firebase/firestore';
import { accountClosureSocialSteps } from '../src/media/account_closure_social.js';
import { createMediaApp } from '../src/media/app.js';
import { config } from '../src/media/config.js';
import { restaurantCollections } from '../src/media/restaurant_collections.js';
import { openStorage } from '../src/media/storage.js';

const projectId = 'demo-dishcrave-collections';
const collectionId = 'fixture-collection-one';
let env, app, db, api;

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  env = await initializeTestEnvironment({ projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') } });
  await env.clearFirestore();
  app = initializeApp({ projectId }, projectId);
  db = getFirestore(app);
  api = restaurantCollections(db);
  for (const id of ['cafe-a', 'cafe-b', 'cafe-c']) {
    await db.doc(`restaurants/${id}`).set({ name: id, verificationStatus: 'unclaimed' });
  }
});

after(async () => {
  await env?.cleanup();
  if (app) await deleteApp(app);
});

test('creates, renames and orders unique places without changing independent bookmarks', async () => {
  const user = 'collector', id = collectionId;
  const bookmark = db.doc('users/collector/savedRestaurants/cafe-a');
  await bookmark.create({ createdAt: new Date('2026-11-15') });
  const request = { id, name: '  قهوة الصباح  ' };
  const first = await api.create(user, request);
  assert.equal(first.name, 'قهوة الصباح');
  assert.deepEqual(await api.create(user, request), first);
  const renamed = await api.edit(user, id, { action: 'rename', expectedRevision: 1, name: 'Weekend list' });
  assert.equal(renamed.revision, 2);
  const add = (restaurantId, expectedRevision) => api.edit(user, id, { action: 'add', expectedRevision, restaurantId });
  assert.deepEqual((await add('cafe-b', 2)).restaurantIds, ['cafe-b']);
  assert.deepEqual((await add('cafe-b', 2)).restaurantIds, ['cafe-b']);
  const second = await add('cafe-a', 3);
  assert.deepEqual(second.restaurantIds, ['cafe-b', 'cafe-a']);
  assert.equal(second.count, 2);
  assert.deepEqual((await api.list(user, {})).collections, [{ id, name: 'Weekend list', revision: 4, count: 2 }]);
  const removed = await api.edit(user, id, { action: 'remove', expectedRevision: 4, restaurantId: 'cafe-a' });
  assert.deepEqual(removed.restaurantIds, ['cafe-b']);
  await assert.rejects(add('missing', 5), { status: 404 });
  await assert.rejects(api.remove(user, id, { expectedRevision: 4 }), { status: 409 });
  assert.deepEqual(await api.remove(user, id, { expectedRevision: 5 }), { deleted: true });
  assert.deepEqual(await api.remove(user, id, { expectedRevision: 5 }), { deleted: true });
  await assert.rejects(api.create(user, request), { status: 404 });
  assert.equal((await bookmark.get()).exists, true);
  assert.deepEqual((await api.list(user, {})).collections, []);
});

test('collections and their tombstones are inaccessible to direct clients and removed on closure', async () => {
  const id = collectionId;
  await api.create('closing', { id, name: 'Private places' });
  await api.remove('closing', id, { expectedRevision: 1 });
  await api.create('closing', { id: `${id}-second`, name: 'Dinner' });
  await assert.rejects(api.read('someone-else', `${id}-second`), { status: 404 });
  for (const auth of ['closing', 'someone-else']) {
    const client = env.authenticatedContext(auth).firestore();
    const ref = doc(client, `users/closing/restaurantCollections/${id}-second`);
    await assertFails(getDoc(ref));
    await assertFails(setDoc(ref, { name: 'Forged' }));
    await assertFails(getDoc(doc(client, `users/closing/restaurantCollectionTombstones/${id}`)));
  }
  const steps = accountClosureSocialSteps(db);
  for (let i = 0; i < 5 && !await steps.ownProfile('closing'); i++) {}
  assert.equal((await db.collection('users/closing/restaurantCollections').get()).size, 0);
  assert.equal((await db.collection('users/closing/restaurantCollectionTombstones').get()).size, 0);
});

test('the next page works across a deleted boundary and concurrent edits do not overwrite', async () => {
  const uid = 'paging';
  for (let i = 1; i <= 21; i++) {
    await api.create(uid, { id: `${collectionId}-${String(i).padStart(2, '0')}`, name: `List ${i}` });
  }
  const first = await api.list(uid, {});
  assert.equal(first.collections.length, 20);
  const boundary = first.collections.at(-1);
  await api.remove(uid, boundary.id, { expectedRevision: 1 });
  const second = await api.list(uid, { after: first.next });
  assert.deepEqual(second.collections.map(value => value.name), ['List 1']);
  assert.equal(second.next, null);
  const selected = first.collections[0].id;
  const outcomes = await Promise.allSettled(['cafe-a', 'cafe-b'].map(restaurantId =>
    api.edit(uid, selected, { action: 'add', expectedRevision: 1, restaurantId })));
  assert.equal(outcomes.filter(value => value.status === 'fulfilled').length, 1);
  assert.equal(outcomes.find(value => value.status === 'rejected').reason.status, 409);
  assert.equal((await api.read(uid, selected)).count, 1);
});

test('HTTP scopes every route to the authenticated viewer', async () => {
  const root = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-collections-test-'));
  const settings = config({ MEDIA_STORAGE_ROOT: root });
  const storage = await openStorage(settings);
  const app = createMediaApp({ config: settings, storage, services: {
    restaurantCollections: api,
    verify: async token => ['alice', 'bob'].includes(token) ? { uid: token } : null,
  }});
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  try {
    const base = `http://127.0.0.1:${server.address().port}/v1/me/restaurant-collections`;
    const send = async (token, method, suffix = '', body) => fetch(`${base}${suffix}`, {
      method,
      headers: { 'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}) },
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    assert.equal((await send(null, 'GET')).status, 401);
    assert.equal((await send('alice', 'POST', '', { id: collectionId, name: 'Named list', uid: 'bob' })).status, 400);
    assert.equal((await send('alice', 'POST', '', { id: collectionId, name: 'Named list' })).status, 200);
    assert.equal((await send('bob', 'GET', `/${collectionId}`)).status, 404);
    assert.equal((await send('bob', 'PATCH', `/${collectionId}`, { action: 'rename', expectedRevision: 1, name: 'Takeover' })).status, 404);
    assert.deepEqual(await (await send('bob', 'GET')).json(), { collections: [], next: null });
    assert.equal((await (await send('alice', 'GET', `/${collectionId}`)).json()).name, 'Named list');
  } finally {
    await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
    await storage.close();
    await rm(root, { recursive: true, force: true });
  }
});
