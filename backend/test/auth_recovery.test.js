import assert from 'node:assert/strict';
import {test,after} from 'node:test';
import {initializeApp,deleteApp} from 'firebase-admin/app';
import {getFirestore} from 'firebase-admin/firestore';
import {firestoreServices} from '../src/media/firebase.js';

const app=initializeApp({projectId:'demo-dishcrave-recovery'});
after(()=>deleteApp(app));

for (const [errors,status] of [
  [['app/unable-to-parse-response'],200],
  [['app/network-error','app/unable-to-parse-response'],503],
  [['app/unable-to-parse-response','auth/id-token-revoked'],401],
  [['auth/user-disabled'],401],
  [['auth/id-token-expired'],401],
  [['auth/invalid-id-token'],401],
  [['app/invalid-credential'],503],
]){
  test('verification recovery: '+errors.join(' then '), async()=>{
    let calls=0;
    const services=firestoreServices(getFirestore(app),{
      async verifyIdToken(token,checkRevoked){
        assert.equal(token,'test-token');
        assert.equal(checkRevoked,true);
        const code=errors[calls++];
        if(code)throw Object.assign(new Error('private'),{code});
        return {uid:'test-user'};
      },
    });
    if(status===200) assert.deepEqual(await services.verify('test-token'),{uid:'test-user'});
    else await assert.rejects(services.verify('test-token'),{status,errorCode:errors.at(-1)});
    assert.equal(calls,status===200?2:errors.length);
  });
}

test('Taste Match retries a failed account lookup once and preserves disabled accounts', async () => {
  const {authReadWithRetry} = await import('../src/media/firebase.js');
  let calls = 0;
  const accounts = await authReadWithRetry(async () => {
    if (++calls === 1) throw Object.assign(new Error(), {code:'app/network-error'});
    return {users:[{uid:'peer', disabled:true}]};
  });
  assert.equal(calls, 2);
  assert.equal(accounts.users[0].disabled, true);
});
