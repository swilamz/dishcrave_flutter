import test, { after, before, beforeEach } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp,
  setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

const restaurantPath = 'restaurants/approved-cafe';
const postPath = 'posts/cafe-thread';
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

test('current managers can author and reply as the restaurant without a personal name', async () => {
  const owner = client('owner');
  const manager = client('manager');
  await assertSucceeds(setDoc(comment(owner, 'owner-comment'), branded()));
  await assertSucceeds(setDoc(comment(manager, 'manager-reply'), {
    ...branded('manager'), parentId: 'owner-comment',
  }));
  const data = (await getDoc(comment(client('customer'), 'owner-comment'))).data();
  assert.equal(data.authorRestaurantId, 'approved-cafe');
  assert.equal(data.uid, 'owner');
  assert.equal(data.name, undefined);
  await assertFails(updateDoc(comment(owner, 'owner-comment'), { text: 'Rewrite' }));
  await assertFails(setDoc(comment(owner, 'nested-reply'), {
    ...branded(), parentId: 'manager-reply',
  }));
});

test('rules reject foreign restaurants, forged UIDs and mixed or malformed business authors', async () => {
  const owner = client('owner');
  const customer = client('customer');
  const anonymous = env.unauthenticatedContext().firestore();
  await assertFails(setDoc(comment(customer, 'forged-business'), branded('customer')));
  await assertFails(setDoc(comment(owner, 'forged-uid'), branded('manager')));
  await assertFails(setDoc(comment(anonymous, 'no-auth'), branded()));
  await assertFails(setDoc(comment(owner, 'wrong-business'), branded('owner', 'unknown')));
  await assertFails(setDoc(comment(owner, 'invalid-id'), branded('owner', '../approved-cafe')));
  await assertFails(setDoc(comment(owner, 'mixed-author'), { ...branded(), name: 'Private Owner' }));
  await assertFails(setDoc(comment(owner, 'oversized-comment'), { ...branded(), text: 'x'.repeat(1001) }));
  await assertFails(setDoc(comment(owner, 'forged-time'), { ...branded(), createdAt: new Date(0) }));
  await assertFails(updateDoc(doc(customer, restaurantPath), { managerUids: ['customer'] }));
});

test('pending, rejected, suspended and deleted restaurants grant no management access', async () => {
  const owner = client('owner');
  for (const status of ['pending', 'rejected', 'unclaimed', 'suspended']) {
    await seed(db => updateDoc(doc(db, restaurantPath), { verificationStatus: status }));
    await assertFails(setDoc(comment(owner, `status-${status}`), branded()));
    await assertFails(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  }
  const inactiveStates = [
    { suspended: true }, { deleted: true }, { deletedAt: new Date() },
    { status: 'suspended' }, { status: 'deleted' },
  ];
  for (const [i, state] of inactiveStates.entries()) {
    await seed(db => setDoc(doc(db, restaurantPath), {
      verificationStatus: 'approved', managerUids: ['owner'], ...state,
    }));
    await assertFails(setDoc(comment(owner, `inactive-${i}`), branded()));
    await assertFails(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  }
  await seed(db => deleteDoc(doc(db, restaurantPath)));
  await assertFails(setDoc(comment(owner, 'deleted-restaurant'), branded()));
});

test('revocation affects existing sessions and transfer preserves management of branded content', async () => {
  const owner = client('owner');
  const successor = client('successor');
  await assertSucceeds(setDoc(comment(owner, 'legacy-owner-comment'), branded()));
  await assertSucceeds(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  await seed(db => updateDoc(doc(db, restaurantPath), {
    ownerUid: 'successor', managerUids: ['successor'],
  }));
  await assertFails(setDoc(comment(owner, 'after-transfer'), branded()));
  await assertFails(deleteDoc(comment(owner, 'legacy-owner-comment')));
  await assertFails(getDoc(doc(owner, `${restaurantPath}/dailyMetrics/today`)));
  await assertSucceeds(setDoc(comment(successor, 'new-manager-comment'), branded('successor')));
  await assertSucceeds(deleteDoc(comment(successor, 'legacy-owner-comment')));
});

test('customers retain ordinary commenting and the business account cannot write a personal alias', async () => {
  const customer = client('customer');
  const oldAccount = client('legacy-customer');
  await assertSucceeds(setDoc(comment(customer, 'customer'), personal('customer')));
  await assertSucceeds(setDoc(comment(oldAccount, 'legacy-customer'), personal('legacy-customer')));
  await assertFails(setDoc(comment(client('owner'), 'owner-alias'), personal('owner')));
  await assertFails(deleteDoc(comment(oldAccount, 'customer')));
  await assertSucceeds(deleteDoc(comment(customer, 'customer')));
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
