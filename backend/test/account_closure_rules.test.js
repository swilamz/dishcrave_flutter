import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test, { after, before, beforeEach } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDocFromServer, getDocsFromServer, limit,
  orderBy, query, serverTimestamp, setDoc, updateDoc, writeBatch,
} from 'firebase/firestore';

const projectId = 'demo-dishcrave-account-closure-rules';
const closer = 'closer';
const viewer = 'viewer';
const peer = 'peer';
const jobPath = `accountClosureJobs/${closer}`;
const personalPost = 'posts/closing-post';
const brandPost = 'posts/branded-post';
const activePost = 'posts/active-post';
const auditPath = 'businessVerificationAudit/existing';
let env;

const adminWrite = operation =>
  env.withSecurityRulesDisabled(context => operation(context.firestore()));
const client = (uid, claims) => env.authenticatedContext(uid, claims).firestore();
const read = (db, path) => getDocFromServer(doc(db, path));
const list = (db, path) => getDocsFromServer(collection(db, path));
const timestamp = () => ({ createdAt: serverTimestamp() });
const like = (db, post, comment, uid) => doc(db, `${post}/comments/${comment}/likes/${uid}`);
const lock = () => adminWrite(db => setDoc(doc(db, jobPath), { status: 'requested' }));
const feed = db => getDocsFromServer(query(
  collection(db, 'posts'), orderBy('createdAt', 'desc'), limit(10),
));

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await adminWrite(async db => {
    const batch = writeBatch(db);
    for (const uid of [closer, viewer, peer]) {
      batch.set(doc(db, `users/${uid}`), {
        email: `${uid}@example.test`,
        displayName: uid,
        handle: uid,
        provider: 'password',
        profileComplete: true,
        accountKind: 'reviewer',
        draft: {},
        updatedAt: serverTimestamp(),
      });
      batch.set(doc(db, `publicProfiles/${uid}`), { avatarId: `${uid}-avatar` });
    }
    batch.set(doc(db, personalPost), { authorUid: closer, ...timestamp() });
    batch.set(doc(db, brandPost), { authorUid: closer, authorRestaurantId: 'cafe', ...timestamp() });
    batch.set(doc(db, activePost), { authorUid: peer, ...timestamp() });
    batch.set(doc(db, `${personalPost}/comments/brand`), { uid: closer, authorRestaurantId: 'cafe' });
    batch.set(doc(db, `${brandPost}/comments/brand`), { uid: closer, authorRestaurantId: 'cafe' });
    batch.set(doc(db, `${brandPost}/comments/personal`), { uid: closer });
    batch.set(doc(db, `${activePost}/comments/closing-account`), { uid: closer });
    batch.set(doc(db, `${activePost}/comments/active-account`), { uid: 'another-diner' });
    batch.set(doc(db, `${activePost}/comments/legacy`), { text: 'Legacy comment' });
    batch.set(doc(db, 'restaurants/cafe'), {
      verificationStatus: 'approved', ownerUid: closer, managerUids: [closer, peer],
    });
    batch.set(doc(db, 'publicRestaurants/cafe'), { name: 'Café' });
    batch.set(doc(db, 'restaurants/cafe/dailyMetrics/today'), { views: 2 });
    batch.set(doc(db, `users/${closer}/following/${viewer}`), timestamp());
    batch.set(doc(db, `users/${closer}/followers/${viewer}`), timestamp());
    batch.set(doc(db, `users/${viewer}/following/${closer}`), timestamp());
    batch.set(doc(db, auditPath), { status: 'approved' });
    await batch.commit();
  });
});

test('the same signed-in credential loses Firestore access as soon as its closure job exists', async () => {
  const db = client(closer, { admin: true });
  const profile = doc(db, `users/${closer}`);
  const preferences = doc(db, `users/${closer}/preferences/email`);
  const save = doc(db, `users/${closer}/savedPosts/active-post`);
  const ownReaction = like(db, activePost, 'active-account', closer);
  await assertSucceeds(getDocFromServer(profile));
  await assertFails(feed(db));
  await assertSucceeds(list(db, 'restaurants'));
  await assertSucceeds(list(db, 'publicRestaurants'));
  await assertSucceeds(read(db, 'restaurants/cafe/dailyMetrics/today'));
  await assertSucceeds(read(db, auditPath));
  await assertSucceeds(setDoc(preferences, { locale: 'ar' }));
  await assertSucceeds(setDoc(save, timestamp()));
  await assertSucceeds(setDoc(ownReaction, timestamp()));
  await lock();

  await assertFails(getDocFromServer(profile));
  await assertFails(feed(db));
  await assertFails(list(db, 'restaurants'));
  await assertFails(list(db, 'publicRestaurants'));
  await assertFails(read(db, 'restaurants/cafe/dailyMetrics/today'));
  await assertFails(read(db, auditPath));
  await assertFails(list(db, `users/${closer}/following`));
  await assertFails(read(db, `publicProfiles/${viewer}`));
  await assertFails(setDoc(preferences, { locale: 'en' }));
  await assertFails(updateDoc(profile, { displayName: 'Changed', updatedAt: serverTimestamp() }));
  await assertFails(deleteDoc(save));
  await assertFails(deleteDoc(ownReaction));
  await adminWrite(db => updateDoc(doc(db, jobPath), { status: 'completed' }));
  await assertFails(feed(db));
});

test('non-closing users retain access to visible posts and other profiles but cannot open the closing personal profile or lists', async () => {
  const db = client(viewer);
  const otherManager = client(peer);
  const otherProfile = `publicProfiles/${closer}`;
  await assertSucceeds(read(db, otherProfile));
  await assertSucceeds(list(db, `users/${closer}/following`));
  await assertSucceeds(list(db, `users/${closer}/followers`));
  await lock();

  await assertFails(read(db, otherProfile));
  await assertFails(read(db, `users/${closer}/following/${viewer}`));
  await assertFails(list(db, `users/${closer}/following`));
  await assertFails(list(db, `users/${closer}/followers`));
  await assertSucceeds(read(db, `publicProfiles/${peer}`));
  await assertSucceeds(read(db, `publicProfiles/${viewer}`));
  await assertSucceeds(list(db, `users/${viewer}/following`));
  await assertSucceeds(read(otherManager, 'restaurants/cafe/dailyMetrics/today'));
  await assertFails(feed(db));
  await assertFails(read(db, personalPost));
  await assertSucceeds(read(db, brandPost));
  await assertSucceeds(read(db, activePost));
  await assertFails(list(db, 'restaurants'));
  assert.equal((await assertSucceeds(list(db, 'publicRestaurants'))).size, 1);
  await assertFails(list(db, `${brandPost}/comments`));
  await assertFails(read(db, `${brandPost}/comments/personal`));
  await assertSucceeds(read(db, `${brandPost}/comments/brand`));
});

test('comment likes reject either closing personal ancestor while preserving trusted branded reactions', async () => {
  const db = client(viewer);
  const existing = like(db, activePost, 'closing-account', viewer);
  const ownLike = (post, comment) => setDoc(like(db, post, comment, viewer), timestamp());
  await assertSucceeds(ownLike(activePost, 'closing-account'));
  await lock();

  await assertFails(updateDoc(existing, timestamp()));
  await assertSucceeds(deleteDoc(existing));
  await assertFails(ownLike(activePost, 'closing-account'));
  await assertFails(ownLike(personalPost, 'brand'));
  await assertFails(ownLike(brandPost, 'personal'));
  await assertSucceeds(ownLike(brandPost, 'brand'));
  await assertSucceeds(ownLike(activePost, 'active-account'));
  await assertSucceeds(ownLike(activePost, 'legacy'));

  await adminWrite(db => setDoc(doc(db, `users/${peer}/blockedUsers/${viewer}`), timestamp()));
  await assertFails(read(db, `publicProfiles/${peer}`));
  await assertFails(ownLike(activePost, 'active-account'));
  await assertSucceeds(deleteDoc(like(db, activePost, 'active-account', viewer)));
  await adminWrite(db => deleteDoc(doc(db, `${brandPost}/comments/brand`)));
  await assertFails(getDocFromServer(like(db, brandPost, 'brand', viewer)));
  await assertFails(ownLike(brandPost, 'brand'));
  await assertSucceeds(deleteDoc(like(db, brandPost, 'brand', viewer)));
  await adminWrite(db => deleteDoc(doc(db, activePost)));
  await assertFails(ownLike(activePost, 'legacy'));
});

test('jobs, receipts, scratch records, deletion markers and management reviews are server-only', async () => {
  const activeUidJob = `accountClosureJobs/${viewer}`;
  const privatePaths = [
    jobPath,
    `${jobPath}/contentWork/checkpoint`,
    `${jobPath}/scans/relationships`,
    'accountClosureReceipts/receipt-hash',
    'deletedContent/post-hash',
    'restaurantManagementReviews/cafe',
    'moderationContent/post-hash',
  ];
  await adminWrite(async db => {
    const batch = writeBatch(db);
    for (const path of privatePaths) batch.set(doc(db, path), { status: 'requested' });
    await batch.commit();
  });

  const db = client(viewer, { admin: true });
  await assertSucceeds(read(db, auditPath));
  for (const path of privatePaths) {
    await assertFails(read(db, path));
    await assertFails(setDoc(doc(db, path), { status: 'changed' }));
    await assertFails(deleteDoc(doc(db, path)));
  }
  await assertFails(list(db, 'accountClosureJobs'));
  await assertFails(list(db, 'accountClosureReceipts'));
  await assertFails(list(db, `${jobPath}/contentWork`));
  await assertFails(setDoc(doc(db, activeUidJob), { status: 'requested' }));
  await assertFails(feed(db));
});
