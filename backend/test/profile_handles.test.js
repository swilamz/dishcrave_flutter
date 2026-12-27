import assert from 'node:assert/strict';
import { test, after } from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { firestoreServices } from '../src/media/firebase.js';
import { accountClosureSocialSteps } from '../src/media/account_closure_social.js';

assert.match(process.env.FIRESTORE_EMULATOR_HOST || '', /^(localhost|127\.0\.0\.1):\d+$/);
const app = initializeApp({ projectId:'demo-dishcrave' });
const db = getFirestore(app);
after(() => deleteApp(app));
const api = firestoreServices(db, {}).profileHandles;
const profile = (handle, previous = '', accountKind = 'reviewer') => ({
  previous, handle, accountKind, email:'', displayName:'Test', provider:'email',
  profileComplete:true, draft:{handle},
});
const read = async path => (await db.doc(path).get()).data();

test('claims stay paused until the existing catalog is reconciled',async()=>{
  await assert.rejects(api.save('wait',profile('early')),{errorCode:'handles_paused'});
  await db.doc('profileConfig/handles').set({ready:true});
});

test('simultaneous case-insensitive claims have exactly one winner; rename and closure release ownership', async () => {
  const ids = ['claimA','claimB'];
  const names = ['Pizza.Lover','pizza.lover'];
  const results = await Promise.allSettled(ids.map((uid,i) => api.save(uid,profile(names[i]))));
  const winner = results.findIndex(result => result.status === 'fulfilled');
  assert.equal(results.filter(result => result.status === 'fulfilled').length,1);
  assert.equal(results[1-winner].reason.errorCode,'handle_taken');
  const uid=ids[winner], loser=ids[1-winner];
  assert.equal((await read('handles/pizza.lover')).uid,uid);
  assert.equal(await read('users/'+loser),undefined);
  assert.equal((await api.available(loser,'PIZZA.LOVER')).available,false);
  assert.equal((await api.available(uid,'pizza.lover')).available,true);
  await api.save(uid,profile('Lunch',names[winner]));
  assert.equal(await read('handles/pizza.lover'),undefined);
  await api.save(loser,profile('pizza.lover'));
  await assert.rejects(api.save(uid,profile('PIZZA.LOVER','Lunch')), {errorCode:'handle_taken'});
  assert.equal((await read('users/'+uid)).handle,'Lunch');
  assert.equal((await read('handles/lunch')).uid,uid);
  assert.equal(await accountClosureSocialSteps(db).ownProfile(uid),true);
  assert.equal(await read('handles/lunch'),undefined);
  assert.equal((await read('handles/pizza.lover')).uid,loser);
});

test('invalid, reserved, spoofed, closing and business claims fail', async () => {
  for(const handle of ['AdMin','support','DishCrave','maya.tastes','ab','../abc','a'.repeat(25),'a-b','__doc__','']) {
    await assert.rejects(api.save('bad',profile(handle)),{status:400});
  }
  await assert.rejects(api.save('bad',{...profile('safe'),uid:'victim'}),{status:400});
  await db.doc('accountClosureJobs/closing').set({status:'pending'});
  await assert.rejects(api.save('closing',profile('closed')),{status:403});
  await api.save('biz',profile('tester'));
  await api.save('biz',profile('','tester','business'));
  assert.equal(await read('handles/tester'),undefined);
  assert.equal((await read('users/biz')).draft.handle,'');
  await assert.rejects(api.save('biz',profile('tester')),{status:403});
  await assert.rejects(api.save('biz',profile('tester','','business')),{status:400});
});

test('closure of an unclaimed legacy duplicate never releases another user’s claim',async()=>{
  await db.doc('users/old').set({handle:'Cocoa'});
  await db.doc('handles/cocoa').set({uid:'real'});
  await accountClosureSocialSteps(db).ownProfile('old');
  assert.equal((await read('handles/cocoa')).uid,'real');
});

test('read-only audit groups existing mixed-case duplicates without renaming', async()=>{
  const {reportHandles}=await import('../scripts/report-handles.js');
  for (const [id,handle] of [['legacy1','Mint'],['legacy2','mINT']]) {
    await db.doc('users/'+id).set({handle,profileComplete:true,accountKind:'reviewer'});
  }
  const report=await reportHandles(db);
  assert.deepEqual(report.duplicates.find(group=>group.handle==='mint'),{handle:'mint',uids:['legacy1','legacy2']});
  assert.equal((await read('users/legacy2')).handle,'mINT');
  assert.equal(await read('handles/mint'),undefined);
});
