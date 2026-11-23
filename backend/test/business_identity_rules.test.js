import test, { after, before, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getCountFromServer, getDoc, getDocs, query,
  serverTimestamp, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

const restaurantPath = 'restaurants/approved-cafe';
const postPath = 'posts/cafe-thread';
const summaryPath = `${postPath}/engagement/summary`;
let env;

const client = uid => env.authenticatedContext(uid).firestore();
const seed = fn => env.withSecurityRulesDisabled(context => fn(context.firestore()));
const comment = (db, id) => doc(db, `${postPath}/comments/${id}`);
const branded = (uid = 'owner', authorRestaurantId = 'approved-cafe') => ({
  uid, authorRestaurantId, text: 'Thank you for visiting.',
  parentId: null, createdAt: serverTimestamp(),
});
const personal = uid => ({
  uid, name: 'Local diner', text: 'I enjoyed my visit.',
  parentId: null, createdAt: serverTimestamp(),
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-dishcrave-identity',
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});

after(async () => {
  await env?.cleanup();
});

beforeEach(async () => {
  await env.clearFirestore();
  await seed(async db => {
    const batch = writeBatch(db);
    batch.set(doc(db, restaurantPath), {
      name: 'Approved Café', verificationStatus: 'approved',
      managerUids: ['owner', 'manager'], ownerUid: 'owner',
    });
    batch.set(doc(db, postPath), { caption: 'A café visit' });
    batch.set(doc(db, 'users/owner'), {
      accountKind: 'business', displayName: 'Private Owner', email: 'owner@example.com',
    });
    batch.set(doc(db, 'users/customer'), { accountKind: 'reviewer' });
    batch.set(doc(db, 'publicProfiles/owner'), { avatarId: 'private-owner-avatar' });
    batch.set(doc(db, 'publicProfiles/customer'), { avatarId: 'customer-avatar' });
    batch.set(doc(db, 'publicProfiles/legacy-customer'), { avatarId: 'legacy-avatar' });
    batch.set(doc(db, 'businessApplications/owner'), { proof: 'Private evidence' });
    batch.set(doc(db, `${restaurantPath}/dailyMetrics/today`), { views: 2 });
    await batch.commit();
  });
});

test('trusted comments remain readable while clients cannot mutate them directly', async () => {
  await seed(async db => {
    const batch = writeBatch(db);
    batch.set(comment(db, 'owner-comment'), branded());
    batch.set(comment(db, 'manager-reply'), {
      ...branded('manager'), parentId: 'owner-comment',
    });
    batch.set(comment(db, 'customer'), personal('customer'));
    await batch.commit();
  });
  const owner = client('owner');
  const manager = client('manager');
  const customer = client('customer');
  const anonymous = env.unauthenticatedContext().firestore();
  const data = (await assertSucceeds(getDoc(comment(customer, 'owner-comment')))).data();
  assert.equal(data.authorRestaurantId, 'approved-cafe');
  assert.equal(data.uid, 'owner');
  assert.equal(data.name, undefined);
  const reply = (await assertSucceeds(getDoc(comment(customer, 'manager-reply')))).data();
  assert.equal(reply.parentId, 'owner-comment');
  assert.equal((await assertSucceeds(getDoc(comment(owner, 'customer')))).data().name, 'Local diner');
  const count = await assertSucceeds(getCountFromServer(collection(customer, `${postPath}/comments`)));
  assert.equal(count.data().count, 3);
  await assertFails(getDoc(comment(anonymous, 'owner-comment')));
  await assertFails(setDoc(comment(owner, 'new-business-comment'), branded()));
  await assertFails(setDoc(comment(customer, 'new-personal-comment'), personal('customer')));
  await assertFails(updateDoc(comment(owner, 'owner-comment'), { text: 'Rewrite' }));
  await assertFails(deleteDoc(comment(owner, 'owner-comment')));
  await assertFails(deleteDoc(comment(manager, 'owner-comment')));
  await assertFails(deleteDoc(comment(customer, 'customer')));
});

test('engagement summary can be read only by authenticated readers of an existing post', async () => {
  const totals = { likes: 2, comments: 3, revision: 4 };
  await seed(async db => {
    const batch = writeBatch(db);
    batch.set(doc(db, summaryPath), totals);
    batch.set(doc(db, `${postPath}/engagement/internal`), totals);
    batch.set(doc(db, 'posts/deleted-thread/engagement/summary'), totals);
    await batch.commit();
  });
  const owner = client('owner');
  const customer = client('customer');
  const anonymous = env.unauthenticatedContext().firestore();
  assert.deepEqual((await assertSucceeds(getDoc(doc(customer, summaryPath)))).data(), totals);
  await assertFails(getDoc(doc(anonymous, summaryPath)));
  await assertFails(getDoc(doc(customer, 'posts/deleted-thread/engagement/summary')));
  await assertFails(getDoc(doc(customer, `${postPath}/engagement/internal`)));
  await assertFails(getDocs(collection(customer, `${postPath}/engagement`)));
  await assertFails(updateDoc(doc(customer, summaryPath), { likes: 20 }));
  await assertFails(deleteDoc(doc(customer, summaryPath)));
  await assertFails(setDoc(doc(owner, `${postPath}/engagement/new`), totals));
  await seed(db => deleteDoc(doc(db, summaryPath)));
  await assertFails(setDoc(doc(owner, summaryPath), totals));
  await assertFails(updateDoc(doc(customer, restaurantPath), { managerUids: ['customer'] }));
});

test('legacy interaction counts and viewer like reads work, but all direct mutations fail', async () => {
  const path = 'postInteractions/customer_cafe-thread_like';
  const like = uid => ({
    uid, postId: 'cafe-thread', kind: 'like', text: '', createdAt: serverTimestamp(),
  });
  await seed(db => setDoc(doc(db, path), like('customer')));
  const customer = client('customer');
  const owner = client('owner');
  const anonymous = env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(customer, path)));
  await assertFails(getDoc(doc(anonymous, path)));
  const likes = query(
    collection(customer, 'postInteractions'),
    where('postId', '==', 'cafe-thread'),
    where('kind', '==', 'like'),
  );
  assert.equal((await assertSucceeds(getCountFromServer(likes))).data().count, 1);
  await assertFails(setDoc(doc(owner, 'postInteractions/owner_cafe-thread_like'), like('owner')));
  await assertFails(setDoc(doc(customer, 'postInteractions/legacy-comment'), {
    ...like('customer'), kind: 'comment', text: 'This would skew the count.',
  }));
  await assertFails(updateDoc(doc(customer, path), { createdAt: serverTimestamp() }));
  await assertFails(deleteDoc(doc(customer, path)));
});

test('pending, rejected, suspended and deleted restaurants grant no management access', async () => {
  const owner = client('owner');
  for (const status of ['pending', 'rejected', 'unclaimed', 'suspended']) {
    await seed(db => updateDoc(doc(db, restaurantPath), { verificationStatus: status }));
    await assertFails(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  }
  const inactiveStates = [
    { suspended: true }, { deleted: true }, { deletedAt: new Date() },
    { status: 'suspended' }, { status: 'deleted' },
  ];
  for (const state of inactiveStates) {
    await seed(db => setDoc(doc(db, restaurantPath), {
      verificationStatus: 'approved', managerUids: ['owner'], ...state,
    }));
    await assertFails(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  }
  await seed(db => deleteDoc(doc(db, restaurantPath)));
  await assertFails(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
});

test('restaurant transfer revokes private analytics access on the former owner’s session', async () => {
  const owner = client('owner');
  const successor = client('successor');
  await assertSucceeds(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  await seed(db => updateDoc(doc(db, restaurantPath), {
    ownerUid: 'successor', managerUids: ['successor'],
  }));
  await assertFails(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  await assertSucceeds(getDoc(doc(successor, `${restaurantPath}/dailyMetrics/today`)));
});

test('post saves are private and the authenticated account can save and unsave', async () => {
  const customer = client('customer');
  const owner = client('owner');
  const path = 'users/customer/savedPosts/cafe-thread';
  const saved = doc(customer, path);
  const valid = () => ({ createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(saved, valid()));
  await assertSucceeds(updateDoc(saved, valid()));
  assert.equal((await assertSucceeds(getDoc(saved))).exists(), true);
  const saves = await assertSucceeds(getDocs(collection(customer, 'users/customer/savedPosts')));
  assert.deepEqual(saves.docs.map(d => d.id), ['cafe-thread']);
  await assertFails(updateDoc(saved, { likes: 10 }));
  await assertFails(getDoc(doc(owner, path)));
  await assertFails(deleteDoc(doc(owner, path)));
  await assertFails(setDoc(doc(customer, 'users/customer/savedPosts/missing-post'), valid()));
  await assertSucceeds(deleteDoc(saved));
  assert.equal((await assertSucceeds(getDoc(saved))).exists(), false);
});

test('comment likes retain signed-in reads and viewer-only writes', async () => {
  await seed(db => setDoc(comment(db, 'root'), personal('customer')));
  const customer = client('customer');
  const owner = client('owner');
  const anonymous = env.unauthenticatedContext().firestore();
  const path = `${postPath}/comments/root/likes/customer`;
  const like = doc(customer, path);
  await assertSucceeds(setDoc(like, { createdAt: serverTimestamp() }));
  await assertSucceeds(getDoc(doc(owner, path)));
  await assertFails(getDoc(doc(anonymous, path)));
  await assertFails(updateDoc(like, { extra: true }));
  await assertFails(deleteDoc(doc(owner, path)));
  await assertFails(setDoc(doc(customer, `${postPath}/comments/missing/likes/customer`), {
    createdAt: serverTimestamp(),
  }));
  await assertSucceeds(deleteDoc(like));
});

test('manager query works with existing rules and does not expose private documents', async () => {
  const owner = client('owner');
  const customer = client('customer');
  const anonymous = env.unauthenticatedContext().firestore();
  const managed = await getDocs(query(collection(owner, 'restaurants'), where('managerUids', 'array-contains', 'owner')));
  assert.deepEqual(managed.docs.map(d => d.id), ['approved-cafe']);
  await assertFails(getDocs(collection(anonymous, 'restaurants')));
  await assertSucceeds(getDoc(doc(owner, 'users/owner')));
  await assertSucceeds(getDoc(doc(owner, 'businessApplications/owner')));
  await assertFails(getDoc(doc(customer, 'users/owner')));
  await assertFails(getDocs(collection(customer, 'users')));
  await assertFails(getDoc(doc(customer, 'businessApplications/owner')));
  await assertFails(getDoc(doc(customer, `${restaurantPath}/dailyMetrics/today`)));
});

test('business owner legacy avatars are private, while ordinary and legacy customer avatars remain public to signed-in users', async () => {
  const owner = client('owner');
  const customer = client('customer');
  const anonymous = env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(owner, 'publicProfiles/owner')));
  await assertFails(getDoc(doc(customer, 'publicProfiles/owner')));
  await assertSucceeds(getDoc(doc(owner, 'publicProfiles/customer')));
  await assertSucceeds(getDoc(doc(customer, 'publicProfiles/legacy-customer')));
  await assertFails(getDocs(collection(customer, 'publicProfiles')));
  await assertFails(getDoc(doc(anonymous, 'publicProfiles/customer')));
  await assertFails(updateDoc(doc(owner, 'publicProfiles/owner'), { avatarId: 'client-change' }));
});
