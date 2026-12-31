import test from 'node:test';
import assert from 'node:assert/strict';
import {initializeApp,deleteApp} from 'firebase-admin/app';
import {getFirestore} from 'firebase-admin/firestore';
import {migrate,options} from '../scripts/migrate-handles.mjs';

const project='demo-dishcrave-handles',args=['--project',project];
const ready=['--mark-ready','--confirm-project',project];
test('requires explicit matching project and independent confirmation',()=>{
  for(const flags of [[],['--project','wrong'],[...args,'--mark-ready'],[...args,...ready,'--apply'],
    [...args,'--mark-ready','--confirm-project','wrong'],[...args,...args]]){
    assert.throws(()=>options(flags,project));
  }
});

test('preview, conflicts, claim creation, rerun and separate readiness',async t=>{
  assert.match(process.env.FIRESTORE_EMULATOR_HOST??'',/^(localhost|127\.0\.0\.1):\d+$/);
  const app=initializeApp({projectId:project});
  t.after(()=>deleteApp(app));
  const db=getFirestore(app);
  const run=(...flags)=>migrate(db,[...args,...flags],project);
  const gate=db.doc('profileConfig/handles'),claim=db.doc('handles/cake');
  for(const [id,handle] of [['a','Cake'],['b','CAKE'],['c','admin']]){
    await db.doc('users/'+id).set({profileComplete:true,handle});
  }
  const {report}=await run();
  assert.deepEqual(report.invalid,['c']);
  assert.equal(report.duplicates.length,1);
  await assert.rejects(run('--apply'));
  assert.equal((await claim.get()).exists,false);
  for(const id of ['b','c'])await db.doc('users/'+id).delete();
  await assert.rejects(run(...ready));
  await claim.set({uid:'someone'});
  await assert.rejects(run('--apply'));
  assert.equal((await claim.get()).get('uid'),'someone');
  await claim.delete();
  await gate.set({ready:true});
  await assert.rejects(run('--apply'));
  await gate.delete();
  assert.equal((await run('--apply')).created,1);
  assert.equal((await claim.get()).get('uid'),'a');
  assert.equal((await db.doc('users/a').get()).get('handle'),'Cake');
  assert.equal((await gate.get()).exists,false);
  assert.equal((await run('--apply')).created,0);
  await run(...ready);
  await run(...ready);
  assert.equal((await gate.get()).get('ready'),true);
  assert.equal((await run('--apply')).created,0);
});
