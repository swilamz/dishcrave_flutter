import assert from 'node:assert/strict';
import test from 'node:test';
import { verifyBearer } from '../src/auth.js';

test('Firebase tokens are refused when Admin credentials are not configured', async () => {
  delete process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
  const token = 'fake.header.signature';
  await assert.rejects(
    () => verifyBearer(`Bearer ${token}`),
    (error) => {
      assert.equal(error.status, 503);
      assert.match(error.message, /cannot verify your account/);
      assert.equal(error.message.includes(token), false);
      return true;
    },
  );
});

test('malformed credentials are rejected before attempting Firebase verification', async () => {
  await assert.rejects(
    () => verifyBearer('Bearer not-a-firebase-token'),
    { status: 401, message: 'Sign in again to continue.' },
  );
});
