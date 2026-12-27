import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test, { after, before, beforeEach } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { collection, deleteDoc, doc, getDoc, getDocs, limit, orderBy, query, serverTimestamp, setDoc } from 'firebase/firestore';
import { blockService, followNotificationId, maximumBlocks } from '../src/media/blocks.js';
import { firestoreServices } from '../src/media/firebase.js';
import { syncRestaurantProjection } from '../src/media/restaurant_projection.js';

const projectId = 'demo-dishcrave-blocks';
let env, admin, db, services;
const record = (path) => db.doc(path);
const get = async (path, field) => (await record(path).get()).get(field);
const block = (owner = 'alice', target = 'bob', blocked = true) =>
  services.blocks.set(owner, target, { blocked });
const notice = (owner, actor) => `users/${owner}/notifications/${followNotificationId('user', owner, actor)}`;
const badge = uid => `users/${uid}/socialCounters/notifications`;
const deniedInteraction = { status: 403, errorCode: 'personal_interaction_unavailable' };

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  admin = initializeApp({ projectId }, projectId);
  db = getFirestore(admin);
  services = firestoreServices(db, { getUser: async uid => ({ uid, disabled: false }) });
});

beforeEach(async () => {
  await env.clearFirestore();
  const batch = db.batch();
  for (const uid of ['alice', 'bob', 'carol']) {
    batch.set(record(`users/${uid}`), { displayName: uid, accountKind: 'reviewer', email: 'private@example.test' });
    batch.set(record(`publicProfiles/${uid}`), { avatarId: `avatar-${uid}` });
  }
  batch.set(record('users/brand-only'), { accountKind: 'business' });
  batch.set(record('restaurants/cafe'), {
    name: 'Café', ownerUid: 'alice', managerUids: ['alice', 'carol'], verificationStatus: 'approved',
  });
  batch.set(record('restaurants/bobs-cafe'), {
    name: 'Bob’s Café', ownerUid: 'bob', managerUids: ['bob'], verificationStatus: 'approved',
  });
  const createdAt = new Date('2026-02-01T12:00:00Z');
  batch.set(record('posts/alice-post'), { authorUid: 'alice', createdAt });
  batch.set(record('posts/bobs-story'), { authorUid: 'bob', createdAt });
  batch.set(record('posts/cafe-post'), { authorUid: 'alice', authorRestaurantId: 'cafe', createdAt });
  batch.set(record('posts/cafe-post/comments/personal-comment'), { uid: 'alice', text: 'Hello' });
  batch.set(record('posts/cafe-post/comments/brand-comment'), { uid: 'alice', authorRestaurantId: 'cafe' });
  batch.set(record('posts/cafe-post/comments/old-reply'), { uid: 'alice', parentId: 'brand-comment' });
  batch.set(record('posts/alice-post/comments/carol-comment'), { uid: 'carol' });
  await batch.commit();
});

after(async () => {
  await env?.cleanup();
  if (admin) await deleteApp(admin);
});

test('blocking reconciles two directions, counters and unread follows while preserving restaurant relationships', async () => {
  const { social } = services;
  await social.follow('alice', 'user', 'bob', true);
  await social.follow('bob', 'user', 'alice', true, 'bobs-cafe');
  await social.follow('alice', 'restaurant', 'bobs-cafe', true);
  await social.follow('bob', 'restaurant', 'cafe', true);
  assert.deepEqual(await block(), { blocked: true });
  assert.deepEqual(await block(), { blocked: true });
  const edge = await record('users/alice/blockedUsers/bob').get();
  assert.deepEqual(Object.keys(edge.data()).sort(), ['createdAt', 'handle', 'name']);
  assert.ok(edge.get('createdAt').toMillis() > 0);
  for (const [owner, target] of [['alice', 'bob'], ['bob', 'alice']]) {
    assert.equal((await record(`users/${owner}/following/${target}`).get()).exists, false);
    assert.equal((await record(`users/${owner}/followers/${target}`).get()).exists, false);
    assert.equal((await record(notice(owner, target)).get()).exists, false);
    assert.equal(await get(`publicProfiles/${owner}`, 'followingCount'), 0);
    assert.equal(await get(`publicProfiles/${owner}`, 'followerCount'), 0);
    assert.equal(await get(badge(owner), 'unread'), 1);
  }
  assert.equal(await get('restaurants/cafe', 'followerCount'), 1);
  assert.deepEqual(await get('restaurants/cafe', 'managerUids'), ['alice', 'carol']);
  assert.equal(await get('users/alice/safetyState/blocks', 'count'), 1);
  await assert.rejects(social.follow('bob', 'user', 'alice', true, 'bobs-cafe'), deniedInteraction);
  await block('bob', 'alice');
  await block('alice', 'bob', false);
  await assert.rejects(social.follow('alice', 'user', 'bob', true), deniedInteraction);
  await block('bob', 'alice', false);
  await block('bob', 'alice', false);
  assert.equal(await get('users/bob/safetyState/blocks', 'count'), 0);
  assert.equal((await record('users/alice/following/bob').get()).exists, false);
  await social.follow('alice', 'user', 'bob', true);
  assert.equal((await record('users/alice/following/bob').get()).exists, true);
});

test('a concurrent follow cannot survive the block; another manager retains independent permissions', async () => {
  const [blocked, following] = await Promise.allSettled([
    block(),
    services.social.follow('bob', 'user', 'alice', true, 'bobs-cafe'),
  ]);
  assert.equal(blocked.status, 'fulfilled');
  if (following.status === 'rejected') assert.equal(following.reason.status, 403);
  assert.equal((await record('users/bob/following/alice').get()).exists, false);
  assert.equal((await record('users/alice/followers/bob').get()).exists, false);
  assert.equal((await record(notice('alice', 'bob')).get()).exists, false);
  await services.social.follow('carol', 'user', 'bob', true, 'cafe');
  assert.equal(await get('users/carol/following/bob', 'actorRestaurantId'), 'cafe');
});

test('post likes and comments use personal target identity, including replies and branded actors', async () => {
  const { engagement } = services;
  await engagement.like('bob', 'alice-post', { selected: true });
  await block();
  await assert.rejects(engagement.like('bob', 'alice-post', { selected: true }), deniedInteraction);
  await assert.rejects(engagement.like('alice', 'bobs-story', { selected: true }), deniedInteraction);
  assert.equal((await engagement.like('bob', 'alice-post', { selected: false })).selected, false);
  await assert.rejects(engagement.comment('bob', 'alice-post', 'new-comment', {
    text: 'Hello', authorRestaurantId: 'bobs-cafe',
  }), deniedInteraction);
  await assert.rejects(engagement.comment('bob', 'cafe-post', 'new-reply', {
    text: 'Hello', parentId: 'personal-comment', authorRestaurantId: 'bobs-cafe',
  }), deniedInteraction);
  await assert.rejects(engagement.comment('bob', 'cafe-post', 'nested-reply', {
    text: 'Hello Alice', parentId: 'brand-comment', replyToId: 'old-reply', authorRestaurantId: 'bobs-cafe',
  }), deniedInteraction);
  await engagement.comment('bob', 'cafe-post', 'brand-reply', {
    text: 'Hello café', parentId: 'brand-comment', authorRestaurantId: 'bobs-cafe',
  });
  await engagement.like('bob', 'cafe-post', { selected: true });
  assert.equal(await get('posts/cafe-post/comments/brand-reply', 'authorRestaurantId'), 'bobs-cafe');
  await assert.rejects(services.publicProfile('alice', 'bob'), { status: 404 });
  await assert.rejects(services.publicProfile('bob', 'alice'), { status: 404 });
  assert.equal(await services.getPublicAvatar('alice', 'bob'), null);
  assert.equal((await services.publicProfile('alice', 'carol')).uid, 'alice');
});

test('public restaurant follows, reviews and mentions fan out only to unblocked private recipients', async () => {
  await block();
  await services.social.follow('bob', 'restaurant', 'cafe', true);
  await services.social.review('bob', 'cafe', { rating: 5, text: 'Good coffee' });
  await services.publish('new-mention', {
    authorUid: 'bob', publishKey: 'publish', caption: 'A visit',
    category: 'Cafe', businessRestaurantId: 'cafe', media: [],
  });
  const items = async uid => (await db.collection(`users/${uid}/notifications`).get()).docs.map(item => item.get('type')).sort();
  assert.deepEqual(await items('alice'), []);
  assert.deepEqual(await items('carol'), ['followers', 'mentions', 'reviews']);
  assert.equal(await get(badge('carol'), 'unread'), 3);
  assert.equal(await get('restaurants/cafe/reviews/bob', 'rating'), 5);
  assert.equal(await get('posts/new-mention', 'businessRestaurantId'), 'cafe');
});

test('per-account notification preferences suppress new alerts without affecting the underlying actions', async () => {
  await record('users/carol/preferences/notifications').set({
    followers: false, restaurantFollowers: false, mentions: false, reviews: false,
  });
  await services.social.follow('bob', 'user', 'carol', true);
  await services.social.follow('bob', 'restaurant', 'cafe', true);
  await services.social.review('bob', 'cafe', { rating: 5, text: 'Good coffee' });
  await services.publish('new-mention', {
    authorUid: 'bob', publishKey: 'publish', caption: 'A visit',
    category: 'Cafe', businessRestaurantId: 'cafe', media: [],
  });

  assert.equal((await db.collection('users/carol/notifications').get()).size, 0);
  assert.equal((await record(badge('carol')).get()).exists, false);
  assert.equal((await db.collection('users/alice/notifications').get()).size, 3);
  assert.equal(await get(badge('alice'), 'unread'), 3);
  assert.equal((await record('users/carol/followers/bob').get()).exists, true);
  assert.equal(await get('restaurants/cafe', 'followerCount'), 1);
  assert.equal(await get('restaurants/cafe/reviews/bob', 'rating'), 5);
  assert.equal(await get('posts/new-mention', 'businessRestaurantId'), 'cafe');
});

test('historical notices reconcile in retryable bounded pages and skip unrelated or unblocked accounts', async () => {
  const seed = db.batch();
  for (let n = 0; n < 56; n++) {
    seed.set(record(`users/alice/notifications/history-${n}`), { actorUid: 'bob', read: false });
  }
  seed.set(record('users/alice/notifications/other-account'), { actorUid: 'carol', read: false });
  seed.set(record('users/bob/notifications/reverse-notice'), { actorUid: 'alice', read: false });
  seed.set(record(badge('alice')), { unread: 57 });
  seed.set(record(badge('bob')), { unread: 1 });
  await seed.commit();
  await block();
  await blockService(db).reconcileNotifications();
  assert.equal(await get(badge('alice'), 'unread'), 7);
  assert.equal(await get(badge('bob'), 'unread'), 0);
  assert.equal((await db.collection('blockNotificationCleanup').get()).size, 1);
  await blockService(db).reconcileNotifications();
  await blockService(db).reconcileNotifications();
  assert.equal(await get(badge('alice'), 'unread'), 1);
  assert.equal(await get('users/alice/notifications/other-account', 'read'), false);
  assert.equal((await db.collection('blockNotificationCleanup').get()).size, 0);

  await block('alice', 'bob', false);
  await block();
  await block('alice', 'bob', false);
  await record('users/alice/notifications/new-after-unblock').set({ actorUid: 'bob', read: false });
  await blockService(db).reconcileNotifications();
  assert.equal(await get('users/alice/notifications/new-after-unblock', 'read'), false);
});

test('account boundaries, input validation and the list limit are server enforced', async () => {
  await assert.rejects(block('alice', 'alice'), { status: 400 });
  await assert.rejects(block('alice', 'brand-only'), { status: 404 });
  await assert.rejects(block('alice', 'missing'), { status: 404 });
  await assert.rejects(block('alice', '../bob'), { status: 400 });
  await assert.rejects(services.blocks.set('alice', 'bob', { blocked: true, uid: 'carol' }), { status: 400 });
  await record('users/alice/safetyState/blocks').set({ count: maximumBlocks - 1 });
  await block();
  await assert.rejects(block('alice', 'carol'), { status: 409, errorCode: 'block_limit' });
  await block('alice', 'bob', false);
  await block('alice', 'carol');
  assert.equal(await get('users/alice/safetyState/blocks', 'count'), maximumBlocks);
});

test('rules deny forged blocks and direct likes and unfiltered community reads', async () => {
  const client = uid => env.authenticatedContext(uid).firestore();
  const alice = client('alice'), bob = client('bob'), carol = client('carol');
  const like = (db, postId, commentId, uid) => doc(db, `posts/${postId}/comments/${commentId}/likes/${uid}`);
  await assertSucceeds(setDoc(like(bob, 'cafe-post', 'personal-comment', 'bob'), { createdAt: serverTimestamp() }));
  await block();
  await assertSucceeds(getDocs(collection(alice, 'users/alice/blockedUsers')));
  await assertFails(getDocs(collection(bob, 'users/alice/blockedUsers')));
  await assertFails(getDocs(collection(env.unauthenticatedContext().firestore(), 'users/alice/blockedUsers')));
  await assertFails(setDoc(doc(alice, 'users/alice/blockedUsers/carol'), { createdAt: serverTimestamp() }));
  await assertFails(deleteDoc(doc(alice, 'users/alice/blockedUsers/bob')));
  await assertFails(getDoc(doc(bob, 'publicProfiles/alice')));
  await assertFails(getDoc(doc(alice, 'publicProfiles/bob')));
  await assertFails(getDocs(collection(bob, 'users/alice/followers')));
  await assertSucceeds(getDocs(collection(alice, 'users/alice/followers')));
  await assertSucceeds(getDoc(doc(carol, 'publicProfiles/alice')));
  await assertFails(setDoc(like(bob, 'cafe-post', 'personal-comment', 'bob'), { createdAt: serverTimestamp() }));
  await assertSucceeds(deleteDoc(like(bob, 'cafe-post', 'personal-comment', 'bob')));
  await assertFails(setDoc(like(bob, 'alice-post', 'carol-comment', 'bob'), { createdAt: serverTimestamp() }));
  await assertSucceeds(setDoc(like(bob, 'cafe-post', 'brand-comment', 'bob'), { createdAt: serverTimestamp() }));
  await assertFails(setDoc(like(alice, 'cafe-post', 'brand-comment', 'bob'), { createdAt: serverTimestamp() }));
  assert.equal((await db.collection('posts').get()).size,3);
  await assertFails(getDocs(query(collection(bob, 'posts'), orderBy('createdAt', 'desc'), limit(12))));
  await assertFails(getDocs(collection(bob, 'posts/cafe-post/comments')));
  await syncRestaurantProjection(db, 'cafe');
  assert.equal((await assertSucceeds(getDoc(doc(bob, 'publicRestaurants/cafe')))).exists(), true);
  await assertFails(getDoc(doc(bob, 'restaurants/cafe')));
});

test('mutual blocks protect personal content and parent threads, never restaurant authors', async () => {
  const createdAt = new Date();
  for (const kind of ['reviews','menuItemReviews']) {
    await record('restaurants/cafe/'+kind+'/alice').set({uid:'alice',itemId:'cup',rating:4,createdAt});
    await record('restaurants/cafe/'+kind+'/brand').set({uid:'alice',authorRestaurantId:'cafe',itemId:'cup',rating:5,createdAt});
  }
  for(const name of ['personal-comment','brand-comment']) {
    await record('posts/cafe-post/comments/'+name).update({createdAt});
  }
  await block();
  const bob=env.authenticatedContext('bob').firestore();
  const alice=env.authenticatedContext('alice').firestore();
  await assertFails(getDoc(doc(alice,'posts/bobs-story')));
  for(const path of ['posts/alice-post','posts/alice-post/comments/carol-comment','posts/cafe-post/comments/personal-comment',
    'restaurants/cafe/reviews/alice','restaurants/cafe/menuItemReviews/alice']) {
    await assertFails(getDoc(doc(bob,path)));
  }
  await assertSucceeds(getDoc(doc(bob,'posts/cafe-post')));
  const ids=async (viewer, query)=> (await services.community.read(viewer,query)).docs.map(d=>d.id).sort();
  assert.deepEqual(await ids('bob',{kind:'posts'}),['bobs-story','cafe-post']);
  assert.deepEqual(await ids('alice',{kind:'posts'}),['alice-post','cafe-post']);
  assert.deepEqual(await ids('bob',{kind:'comments',parent:'cafe-post'}),['brand-comment']);
  assert.deepEqual(await ids('bob',{kind:'comments',parent:'alice-post'}),[]);
  assert.deepEqual(await ids('bob',{kind:'reviews',parent:'cafe'}),['brand']);
  assert.deepEqual(await ids('bob',{kind:'menuItemReviews',parent:'cafe',item:'cup'}),['brand']);
  assert.equal(await services.getPost('alice-post','bob'),null);
  assert.equal((await services.getPost('cafe-post','bob')).authorRestaurantId,'cafe');
  await block('alice','bob',false);
  assert.equal((await ids('bob',{kind:'posts'})).length,3);
});

test('a live preview refills after blocking, keeps the visible comment live and restores on unblock',async()=>{
  const root='posts/cafe-post/comments/';
  await record(root+'brand-comment').update({createdAt:new Date(1000),text:'Brand'});
  await record(root+'personal-comment').update({createdAt:new Date(2000)});
  let disconnect, latest;
  const response={
    set(){},on(event,fn){if(event==='close') disconnect=fn;},end(){},
    write(chunk){if(chunk.trim()) latest=JSON.parse(chunk).docs[0]?.data.text;},
  };
  const waitFor=async expected=>{
    for(let i=0;i<100 && latest!==expected;i++) await new Promise(r=>setTimeout(r,40));
    assert.equal(latest,expected);
  };
  services.community.watch('bob',{kind:'comments',parent:'cafe-post',descending:true,limit:1},response);
  try {
    await waitFor('Hello');
    await block();
    await waitFor('Brand');
    await record(root+'brand-comment').update({text:'Brand update'});
    await waitFor('Brand update');
    await block('alice','bob',false);
    await waitFor('Hello');
  } finally { disconnect(); }
});
