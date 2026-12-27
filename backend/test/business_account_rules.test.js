import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test, { after, before, beforeEach } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  deleteDoc, deleteField, doc, getDocFromServer, serverTimestamp, setDoc,
  updateDoc, writeBatch,
} from 'firebase/firestore';

const projectId = 'demo-dishcrave-business-account-rules';
let env;

const client = uid => env.authenticatedContext(uid).firestore();
const user = (db, uid) => doc(db, 'users', uid);
const profile = (uid, accountKind, profileComplete = true, draft = {}) => ({
  email: `${uid}@example.test`,
  displayName: uid,
  handle: accountKind === 'business' || !profileComplete ? '' : uid.replaceAll('-', '_'),
  provider: 'email',
  profileComplete,
  accountKind,
  draft,
  updatedAt: serverTimestamp(),
});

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
});

test('persisted business profiles can save normal changes but cannot switch to a personal account', async () => {
  await env.withSecurityRulesDisabled(async context => {
    const db = context.firestore();
    const batch = writeBatch(db);
    batch.set(user(db, 'business-owner'), profile('business-owner', 'business'));
    batch.set(user(db, 'legacy-draft'), profile('legacy-draft', 'business', false));
    await batch.commit();
  });

  for (const uid of ['business-owner', 'legacy-draft']) {
    const db = client(uid);
    const ref = user(db, uid);
    await assertSucceeds(updateDoc(ref, { displayName: 'Updated', updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(ref, { accountKind: 'reviewer' }));
    await assertFails(updateDoc(ref, { accountKind: '' }));
    await assertFails(updateDoc(ref, { accountKind: deleteField() }));
    await assertFails(setDoc(ref, profile(uid, 'reviewer')));
    await assertFails(setDoc(ref, profile(uid, '', false)));
    await assertFails(deleteDoc(ref));

    // A staged reset of completion or draft choices cannot change the role.
    await assertSucceeds(updateDoc(ref, {
      profileComplete: false, draft: { kind: 'reviewer' }, updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(ref, { accountKind: 'reviewer', profileComplete: true }));
    assert.equal((await getDocFromServer(ref)).get('accountKind'), 'business');
    await assertSucceeds(setDoc(ref, profile(uid, 'business')));
  }
});

test('uncommitted onboarding choices can change before saving a business or personal account', async () => {
  for (const role of ['reviewer', 'business']) {
    const uid = `new-${role}`;
    const ref = user(client(uid), uid);
    await assertSucceeds(setDoc(ref, profile(uid, '', false, { kind: 'business' })));
    await assertSucceeds(setDoc(ref, profile(uid, '', false, { kind: 'reviewer' })));
    const completed = profile(uid, role, true, { kind: role });
    if (role === 'reviewer') {
      await assertFails(setDoc(ref, completed));
      // The server publishes the handle and claim atomically on completion.
      await env.withSecurityRulesDisabled(async context => {
        const db = context.firestore();
        const batch = writeBatch(db);
        batch.set(doc(db,'handles',completed.handle),{uid});
        batch.set(user(db,uid),completed);
        await batch.commit();
      });
    } else {
      await assertSucceeds(setDoc(ref, completed));
    }
    await assertSucceeds(setDoc(ref, profile(uid, role)));
    assert.equal((await getDocFromServer(ref)).get('accountKind'), role);
  }
});

test('a reviewer with an approved restaurant context retains their personal profile', async () => {
  const uid = 'reviewer-manager';
  await env.withSecurityRulesDisabled(context => setDoc(
    doc(context.firestore(), 'restaurants/managed-restaurant'), {
      ownerUid: 'business-owner',
      managerUids: ['business-owner', uid],
      verificationStatus: 'approved',
    },
  ));

  const db = client(uid);
  const ref = user(db, uid);
  await env.withSecurityRulesDisabled(context => setDoc(
    doc(context.firestore(),'handles/reviewer_manager'),{uid}));
  await assertSucceeds(setDoc(ref, profile(uid, 'reviewer')));
  await assertSucceeds(updateDoc(ref, { displayName: 'Personal name', updatedAt: serverTimestamp() }));
  assert.equal((await getDocFromServer(ref)).get('accountKind'), 'reviewer');
  await assertFails(updateDoc(doc(db, 'restaurants/managed-restaurant'), { ownerUid: uid }));
  await assertFails(setDoc(doc(db, 'posts/direct-create'), {
    authorUid: uid, authorRestaurantId: 'managed-restaurant', businessRestaurantId: 'other-restaurant',
  }));
});

test('clients cannot forge, release or borrow a handle, even in a batch', async () => {
  const db=client('alice'), ref=user(db,'alice');
  const claim=doc(db,'handles/alice');
  await assertFails(setDoc(ref,profile('alice','reviewer')));
  const forged=writeBatch(db);
  forged.set(claim,{uid:'alice'});
  forged.set(ref,profile('alice','reviewer'));
  await assertFails(forged.commit());
  await env.withSecurityRulesDisabled(async context=>{
    const admin=context.firestore();
    await setDoc(doc(admin,'handles/alice'),{uid:'alice'});
    await setDoc(doc(admin,'handles/bobby'),{uid:'bob'});
  });
  await assertFails(getDocFromServer(claim));
  await assertFails(deleteDoc(claim));
  await assertSucceeds(setDoc(ref,{...profile('alice','reviewer'),handle:'ALICE'}));
  await assertFails(updateDoc(ref,{handle:'bobby'}));
  await assertFails(updateDoc(ref,{'draft.handle':'bobby'}));
  await assertFails(updateDoc(ref,{handle:'',profileComplete:false}));
  await assertFails(updateDoc(ref,{accountKind:'business'}));
});
