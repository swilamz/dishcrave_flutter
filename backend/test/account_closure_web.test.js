import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import test from 'node:test';
import { deleteApp, getApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

test('web admission checks real Auth, rollout, Apple linkage and receipt privacy', async () => {
  const projectId = 'demo-dishcrave';
  const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  for (const host of [authHost, process.env.FIRESTORE_EMULATOR_HOST]) {
    assert.match(host ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  }
  process.env.FIREBASE_CONFIG = JSON.stringify({ projectId });
  const { previewAccountClosure, requestAccountClosure, accountClosureReceiptStatus } =
    await import('../src/verification_functions.js');
  const app = getApp();
  const auth = getAuth(app);
  const db = getFirestore(app);
  const password = 'emulator-only-password';
  const email = `closure-web-${randomBytes(8).toString('hex')}@example.test`;
  const user = await auth.createUser({ email, password });
  try {
    const signIn = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=local`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    assert.equal(signIn.status, 200);
    const { idToken } = await signIn.json();
    const principal = await auth.verifyIdToken(idToken, true);
    const call = data => ({ auth: principal, data, rawRequest: { get: () => `Bearer ${idToken}` } });
    const anonymous = data => ({ data, rawRequest: { ip: '127.0.0.1' } });
    const receipt = randomBytes(32).toString('hex');
    process.env.ACCOUNT_CLOSURE_WEB_ACCEPT_REQUESTS = 'false';
    await assert.rejects(previewAccountClosure.run(call({})), { code: 'unavailable', details: { reason: 'closure_disabled' } });

    process.env.ACCOUNT_CLOSURE_WEB_ACCEPT_REQUESTS = 'true';
    await assert.rejects(requestAccountClosure.run(anonymous({ confirm: true, receipt })), { code: 'unauthenticated' });
    await assert.rejects(requestAccountClosure.run(call({ confirm: true, receipt, uid: 'different-user' })), { code: 'invalid-argument' });
    await auth.updateUser(user.uid, { providerToLink: { providerId: 'apple.com', uid: 'mock-apple-provider-id' } });
    await assert.rejects(requestAccountClosure.run(call({ confirm: true, receipt })), {
      code: 'failed-precondition', details: { reason: 'closure_apple_in_app' },
    });
    assert.equal((await db.doc(`accountClosureJobs/${user.uid}`).get()).exists, false);
    await auth.updateUser(user.uid, { providersToUnlink: ['apple.com'] });
    assert.equal((await previewAccountClosure.run(call({}))).accountKind, 'personal');
    assert.deepEqual(await requestAccountClosure.run(call({ confirm: true, receipt })), { receipt, status: 'requested' });
    process.env.ACCOUNT_CLOSURE_WEB_ACCEPT_REQUESTS = 'false';
    assert.deepEqual(await accountClosureReceiptStatus.run(anonymous({ receipt })), { status: 'requested' });
    await assert.rejects(accountClosureReceiptStatus.run(anonymous({ receipt: randomBytes(32).toString('hex') })), {
      code: 'not-found', details: { reason: 'closure_receipt_missing' },
    });
  } finally {
    await auth.deleteUser(user.uid);
    await deleteApp(app);
  }
});
