import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import { mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test, { after, before, beforeEach } from 'node:test';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { FieldValue, Timestamp, getFirestore } from 'firebase-admin/firestore';
import { accountClosureService, accountClosureWorker, assertAccountActive, closureJob, queueClosureReplay } from '../src/media/account_closure.js';
import { accountClosureMediaStep, isRetainedBusinessMedia } from '../src/media/account_closure_media.js';
import { accountClosureSteps } from '../src/media/account_closure_steps.js';
import { createMediaApp } from '../src/media/app.js';
import { config } from '../src/media/config.js';
import { firestoreServices, mediaFirebaseTarget } from '../src/media/firebase.js';
import { openStorage } from '../src/media/storage.js';

const projectId = 'demo-dishcrave';
const password = 'strictly-local-test-password';
const secureReceipt = () => randomBytes(32).toString('hex');
const authEmulator = process.env.FIREBASE_AUTH_EMULATOR_HOST;
let app, auth, db, rules;
let now;
const stamp = () => ({ auth_time: Math.floor(now / 1000) });
const request = receipt => ({ confirm: true, receipt });
const service = () => accountClosureService(db, auth, { now: () => now });

before(async () => {
  for (const host of [authEmulator, process.env.FIRESTORE_EMULATOR_HOST]) {
    assert.match(host ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  }
  app = initializeApp({ projectId }, 'closure-test');
  auth = getAuth(app);
  db = getFirestore(app);
  rules = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});

beforeEach(async () => {
  await rules.clearFirestore();
  now = Date.now();
});

after(async () => {
  await rules?.cleanup();
  if (app) await deleteApp(app);
});

async function account(name) {
  const email = `${name}-${secureReceipt().slice(0, 10)}@example.test`;
  const user = await auth.createUser({ email, password });
  const response = await fetch(`http://${authEmulator}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=local`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  const { idToken } = await response.json();
  return { user, idToken, actor: await auth.verifyIdToken(idToken, true) };
}

async function mediaTest(run) {
  const root = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-account-closure-'));
  const cfg = { ...config({ MEDIA_STORAGE_ROOT: root }), accountClosureEnabled: true };
  const storage = await openStorage(cfg);
  const app = createMediaApp({ config: cfg, storage, services: firestoreServices(db, auth) });
  const server = app.listen(0, '127.0.0.1');
  await once(server, 'listening');
  try {
    await run({ root, cfg, storage, app, url: `http://127.0.0.1:${server.address().port}` });
  } finally {
    server.close();
    await once(server, 'close');
    await storage.close();
    await rm(root, { recursive: true, force: true });
  }
}

const json = (body, token) => ({ method: 'POST', headers: {
  'content-type': 'application/json', ...(token ? { authorization: `Bearer ${token}` } : {}),
}, body: JSON.stringify(body) });

test('staging and the paired emulator cannot accidentally target production', () => {
  const FIREBASE_AUTH_EMULATOR_HOST = 'localhost:9199';
  const FIRESTORE_EMULATOR_HOST = '127.0.0.1:8189';
  const emulator = { FIREBASE_PROJECT_ID: 'demo-dishcrave', FIREBASE_AUTH_EMULATOR_HOST, FIRESTORE_EMULATOR_HOST };
  assert.deepEqual(mediaFirebaseTarget(emulator), { projectId: 'demo-dishcrave', emulated: true });
  assert.throws(() => mediaFirebaseTarget({ FIREBASE_AUTH_EMULATOR_HOST, FIRESTORE_EMULATOR_HOST }), /both loopback hosts/);
  assert.throws(() => mediaFirebaseTarget({ ...emulator, FIREBASE_AUTH_EMULATOR_HOST: undefined }), /both loopback hosts/);
  assert.throws(() => mediaFirebaseTarget({ FIREBASE_PROJECT_ID: 'dishcrave-stage' }), /FIREBASE_STAGING_PROJECT_ID/);
  assert.deepEqual(mediaFirebaseTarget({
    FIREBASE_PROJECT_ID: 'dishcrave-stage', FIREBASE_STAGING_PROJECT_ID: 'dishcrave-stage',
  }), { projectId: 'dishcrave-stage', emulated: false });
});

test('HTTP request uses real verified UID, explicit consent, and a secret read-only receipt', async () => {
  const { user, idToken } = await account('request');
  const other = (await account('other')).user;
  const receipt = secureReceipt();
  await db.doc(`users/${user.uid}`).set({ accountKind: 'business' });
  await db.doc('restaurants/cafe').set({ name: 'Example Café', verificationStatus: 'approved', ownerUid: user.uid, managerUids: [user.uid, other.uid] });
  await mediaTest(async ({ url }) => {
    const endpoint = `${url}/v1/safety/account-closure`;
    assert.equal((await fetch(endpoint, json(request(receipt)))).status, 401);
    const preview = await fetch(endpoint, { headers: { authorization: `Bearer ${idToken}` } });
    assert.deepEqual(await preview.json(), { accountKind: 'business', managedRestaurants: [
      { name: 'Example Café', needsManagementReview: true },
    ], moreRestaurants: false });
    assert.equal((await fetch(endpoint, json({ ...request(receipt), uid: other.uid }, idToken))).status, 400);
    assert.equal((await fetch(endpoint, json({ ...request(receipt), confirm: false }, idToken))).status, 400);
    const accepted = await fetch(endpoint, json(request(receipt), idToken));
    assert.equal(accepted.status, 202);
    assert.deepEqual(await accepted.json(), { receipt, status: 'requested' });
    const retry = await fetch(endpoint, json(request(receipt), idToken));
    assert.deepEqual(await retry.json(), { receipt, status: 'requested' });
    const concurrently = await fetch(endpoint, json(request(secureReceipt()), idToken));
    assert.equal(concurrently.status, 409);
    assert.equal((await concurrently.json()).errorCode, 'closure_in_progress');
    const status = await fetch(`${endpoint}/status`, json({ receipt }));
    assert.deepEqual(await status.json(), { status: 'requested' });
    assert.equal(status.headers.get('cache-control'), 'private, no-store');
    const unknown = await fetch(`${endpoint}/status`, json({ receipt: secureReceipt() }));
    assert.equal(unknown.status, 404);
    assert.equal((await unknown.json()).errorCode, 'closure_receipt_missing');
    assert.equal((await closureJob(db, other.uid).get()).exists, false);
    assert.equal((await fetch(`${url}/v1/profiles/${other.uid}`, { headers: { authorization: `Bearer ${idToken}` } })).status, 403);
    assert.equal(JSON.stringify((await closureJob(db, user.uid).get()).data()).includes(receipt), false);
  });
});

test('worker disables Auth first, waits for admitted operations and resumes failed cleanup before final receipt', async () => {
  const { user, idToken } = await account('restart');
  const uid = user.uid;
  const receipt = secureReceipt();
  await assert.rejects(service().request({ uid, auth_time: stamp().auth_time - 301 }, request(receipt)), { errorCode: 'closure_recent_login' });
  await assert.rejects(service().request({ uid, auth_time: stamp().auth_time + 90 }, request(receipt)), { errorCode: 'closure_recent_login' });
  await service().request({ uid, ...stamp() }, request(receipt));
  await assert.rejects(assertAccountActive(db, uid), { errorCode: 'account_closing' });
  let inFlight = true;
  let failOnce = true;
  const calls = [];
  const steps = {
    async content(subject) {
      assert.equal(subject, uid);
      calls.push('content');
      assert.equal((await auth.getUser(uid)).disabled, true);
      if (failOnce) { failOnce = false; throw Error('forced interruption'); }
      return true;
    },
    async media() { calls.push('media'); assert.equal((await auth.getUser(uid)).disabled, true); return true; },
  };
  const makeWorker = () => accountClosureWorker(db, auth, steps, { now: () => now, inFlight: () => inFlight });
  let worker = makeWorker();
  assert.equal(await worker.tick(), 1);
  assert.equal((await auth.getUser(uid)).disabled, true);
  await assert.rejects(auth.verifyIdToken(idToken, true));
  assert.equal(await worker.tick(), 1);
  assert.equal(await worker.tick(), 0);
  assert.deepEqual(calls, []);
  inFlight = false;
  now += 1000;
  await worker.tick();
  await worker.tick();
  assert.deepEqual(await service().status({ receipt }), { status: 'retrying' });
  assert.equal(await worker.tick(), 0);
  worker = makeWorker();
  now += 61000;
  await worker.tick();
  await worker.tick();
  await worker.tick();
  assert.deepEqual(calls, ['content', 'content', 'media']);
  assert.deepEqual(await service().status({ receipt }), { status: 'completed' });
  await assert.rejects(auth.getUser(uid), { code: 'auth/user-not-found' });
  const tombstone = (await closureJob(db, uid).get()).data();
  assert.deepEqual(Object.keys(tombstone).sort(), ['completedAt', 'status']);
  now += 31 * 86400000;
  await assert.rejects(service().status({ receipt }), { errorCode: 'closure_receipt_missing' });
});

test('expired lease resumes safely, and reused Auth identity halts before any cleanup', async () => {
  const { user } = await account('lease');
  const uid = user.uid;
  const receipt = secureReceipt();
  await service().request({ uid, ...stamp() }, request(receipt));
  await closureJob(db, uid).update({ leaseToken: 'abandoned', nextAttemptAt: Timestamp.fromMillis(now + 1000) });
  const worker = accountClosureWorker(db, auth, {}, { now: () => now });
  assert.equal(await worker.tick(), 0);
  now += 1001;
  await closureJob(db, uid).update({ authCreationTime: 'Different registered identity' });
  assert.equal(await worker.tick(), 1);
  assert.deepEqual(await service().status({ receipt }), { status: 'failed' });
  assert.equal((await auth.getUser(uid)).disabled, false);
  assert.equal(await worker.tick(), 0);
});

test('real bounded cleanup preserves verified restaurant content and its assets while removing personal files and Auth', async () => {
  const { user } = await account('creator');
  const reader = await account('reader');
  const uid = user.uid;
  const receipt = secureReceipt();
  await mediaTest(async ({ storage, root, url }) => {
    const insert = storage.db.prepare('INSERT INTO media(id,uid,post,slot,state,type,mime,bytes,created) VALUES(?,?,?,?,?,?,?,?,?)');
    async function asset(id, owner, post, state, slot = 0) {
      insert.run(id, owner, post, slot, state, 'image', 'image/jpeg', 6, now);
      await writeFile(storage.file(id), 'source');
      await writeFile(storage.file(id, true), 'preview');
      return storage.file(id);
    }
    const own = await asset('personal-media', uid, 'personal-post', 'published');
    const orphan = await asset('orphan-media', uid, 'uncertain-post', 'publishing');
    const kept = await asset('business-media', uid, 'business-post', 'published');
    const avatar = await asset('restaurant-logo', uid, 'avatar-previous', 'avatar');
    const distinct = await asset('other-media', reader.user.uid, 'reader-draft', 'ready');
    const media = id => [{ mediaId: id, mediaType: 'image' }];
    const batch = db.batch();
    batch.set(db.doc(`users/${uid}`), { displayName: 'Private Name' });
    batch.set(db.doc(`publicProfiles/${uid}`), { avatarId: 'restaurant-logo' });
    batch.set(db.doc(`users/${uid}/preferences/email`), { locale: 'en' });
    batch.set(db.doc('restaurants/cafe'), { name: 'Café', verificationStatus: 'approved', managerUids: [uid, reader.user.uid], ownerUid: uid, logoId: 'restaurant-logo' });
    batch.set(db.doc('posts/personal-post'), { authorUid: uid, media: media('personal-media'), createdAt: FieldValue.serverTimestamp() });
    batch.set(db.doc('posts/business-post'), { authorUid: uid, authorRestaurantId: 'cafe', media: media('business-media'), createdAt: FieldValue.serverTimestamp() });
    await batch.commit();
    await service().request({ uid, ...stamp() }, request(receipt));
    const worker = accountClosureWorker(db, auth, accountClosureSteps(db, storage, root), { now: () => now });
    for (let n = 0; n < 140 && await worker.tick(); n++);
    assert.deepEqual(await service().status({ receipt }), { status: 'completed' });
    await assert.rejects(readFile(own), { code: 'ENOENT' });
    await assert.rejects(readFile(orphan), { code: 'ENOENT' });
    await assert.rejects(readFile(avatar), { code: 'ENOENT' });
    assert.equal(await readFile(kept, 'utf8'), 'source');
    assert.equal(await readFile(distinct, 'utf8'), 'source');
    assert.equal((await db.doc(`users/${uid}`).get()).exists, false);
    assert.equal((await db.doc(`users/${uid}/preferences/email`).get()).exists, false);
    assert.equal((await db.doc('posts/personal-post').get()).exists, false);
    assert.equal((await db.doc('posts/business-post').get()).get('authorUid'), undefined);
    assert.deepEqual(await closureJob(db, uid).listCollections(), []);
    assert.equal((await db.doc('restaurants/cafe').get()).get('verificationStatus'), 'approved');
    assert.deepEqual((await db.doc('restaurants/cafe').get()).get('managerUids'), [reader.user.uid]);
    assert.equal(isRetainedBusinessMedia(storage.get('business-media')), true);
    assert.equal(isRetainedBusinessMedia(storage.get('restaurant-logo')), true);
    const headers = { authorization: `Bearer ${reader.idToken}` };
    assert.equal(await (await fetch(`${url}/v1/media/restaurant-logo`, { headers })).text(), 'source');
    assert.equal(await (await fetch(`${url}/v1/media/business-media/thumbnail`, { headers })).text(), 'preview');
    await assert.rejects(auth.getUser(uid), { code: 'auth/user-not-found' });
  });
});

test('partially removed media must finish before Auth deletion or completed status', async () => {
  const { user } = await account('partial-media');
  const uid = user.uid;
  const receipt = secureReceipt();
  await mediaTest(async ({ storage, root }) => {
    const id = 'draft-partially-removed';
    storage.db.prepare('INSERT INTO media(id,uid,post,slot,state,created) VALUES(?,?,?,?,?,?)')
      .run(id, uid, 'unpublished-draft', 0, 'ready', now);
    const original = storage.file(id);
    const thumb = storage.file(id, true);
    await writeFile(original, 'source');
    await writeFile(thumb, 'preview');
    await service().request({ uid, ...stamp() }, request(receipt));
    let first = true;
    const interruptedStorage = {
      ...storage,
      async remove(row) {
        if (first) {
          first = false;
          await rm(original);
          throw Error('simulated interruption after the first unlink');
        }
        await storage.remove(row);
      },
    };
    const makeWorker = () => accountClosureWorker(db, auth, {
      closeMedia: accountClosureMediaStep(db, interruptedStorage, root),
    }, { now: () => now });
    let worker = makeWorker();
    for (let n = 0; n < 5 && await worker.tick(); n++);
    await assert.rejects(readFile(original), { code: 'ENOENT' });
    assert.equal(await readFile(thumb, 'utf8'), 'preview');
    assert.equal((await auth.getUser(uid)).disabled, true);
    assert.deepEqual(await service().status({ receipt }), { status: 'retrying' });
    now += 61000;
    worker = makeWorker();
    for (let n = 0; n < 5 && await worker.tick(); n++);
    await assert.rejects(readFile(thumb), { code: 'ENOENT' });
    assert.equal(storage.get(id), undefined);
    await assert.rejects(auth.getUser(uid), { code: 'auth/user-not-found' });
    assert.deepEqual(await service().status({ receipt }), { status: 'completed' });
  });
});

test('isolated restore replays a trusted completion marker without resurrecting personal media or Auth', async () => {
  const { user } = await account('restored-account');
  const { user: unrelated } = await account('other-restore');
  const uid = user.uid;
  const completedAt = Timestamp.fromMillis(now + 1000);
  await assert.rejects(queueClosureReplay(db, auth, unrelated.uid, now), { status: 409 });
  await closureJob(db, unrelated.uid).set({ status: 'completed', completedAt: Timestamp.fromMillis(1000) });
  await assert.rejects(queueClosureReplay(db, auth, unrelated.uid, now), { errorCode: 'closure_identity_changed' });
  await closureJob(db, uid).set({ status: 'completed', completedAt });
  await mediaTest(async ({ storage, root }) => {
    const id = 'recovered-old-avatar';
    await db.doc(`users/${uid}`).set({ displayName: 'From an older snapshot' });
    await db.doc(`publicProfiles/${uid}`).set({ avatarId: id });
    storage.db.prepare('INSERT INTO media(id,uid,post,slot,state,created) VALUES(?,?,?,?,?,?)')
      .run(id, uid, 'avatar-restored', 0, 'avatar', now);
    const original = storage.file(id);
    await writeFile(original, 'backup copy');
    assert.equal(await queueClosureReplay(db, auth, uid, now), 'requested');
    assert.equal(await queueClosureReplay(db, auth, uid, now), 'requested');
    const worker = accountClosureWorker(db, auth, accountClosureSteps(db, storage, root), { now: () => now });
    for (let n = 0; n < 140 && await worker.tick({ onlyUid: uid }); n++);
    assert.equal((await db.doc(`users/${uid}`).get()).exists, false);
    assert.equal((await db.doc(`publicProfiles/${uid}`).get()).exists, false);
    assert.equal(storage.get(id), undefined);
    await assert.rejects(readFile(original), { code: 'ENOENT' });
    await assert.rejects(auth.getUser(uid), { code: 'auth/user-not-found' });
    assert.equal((await auth.getUser(unrelated.uid)).disabled, false);
    assert.deepEqual((await closureJob(db, uid).get()).data(), { status: 'completed', completedAt });
    assert.equal((await db.collection('accountClosureReceipts').get()).size, 0);
  });
});
