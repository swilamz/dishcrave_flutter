// Explicit demo-only open-admission smoke. Actual Hosting -> bundled Function ->
// Firestore; the email worker is invoked directly with an in-memory fake provider.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {deliverWaitlistEmails} from '../../backend/src/waitlist/emails.js';

const project = 'demo-dishcrave';
const firestore = process.env.FIRESTORE_EMULATOR_HOST;
const hosting = process.env.WEBSITE_SMOKE_ORIGIN;
assert.equal(process.env.WAITLIST_SMOKE_MODE, 'open');
assert.equal(process.env.GCLOUD_PROJECT, project);
assert.equal(process.env.GOOGLE_CLOUD_PROJECT, project);
assert.match(firestore || '', /^127\.0\.0\.1:\d+$/);
assert.match(hosting || '', /^http:\/\/127\.0\.0\.1:\d+$/);
const require = createRequire(new URL('../../backend/package.json', import.meta.url));
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {initializeTestEnvironment, assertFails} = require('@firebase/rules-unit-testing');
const app = initializeApp({projectId: project}, 'hosting-open-smoke');
const db = getFirestore(app);
const collections = [
  'waitlistEntries', 'waitlistDeduplication', 'waitlistConfirmations',
  'waitlistUnsubscribes', 'waitlistFollowUps', 'waitlistEmailOutbox', 'waitlistRateLimits',
];
const providerEnv = {
  RESEND_API_KEY: 'fixture-only-not-a-real-key',
  WAITLIST_EMAIL_FROM: 'Dishcrave <waitlist@example.test>',
  WAITLIST_SITE_URL: 'https://example.test',
};
let testEnv;

async function post(route, body, status, expected = {}) {
  const response = await fetch(hosting + '/api/waitlist/' + route, {
    method: 'POST',
    headers: {'Content-Type': 'application/json'},
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  if (status !== undefined) assert.equal(response.status, status, route);
  assert.match(response.headers.get('cache-control') || '', /no-store/, route);
  const data = await response.json();
  for (const [key, value] of Object.entries(expected)) assert.equal(data[key], value, route);
  return {response, data};
}
const docs = async collection => (await db.collection(collection).get()).docs;

try {
  // Refuse to touch a nonempty database, even if it has the expected demo name.
  for (const collection of collections) assert.equal((await docs(collection)).length, 0, collection);
  const health = await fetch(hosting + '/api/waitlist/health', {signal: AbortSignal.timeout(30_000)});
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), {ok: true, service: 'dishcrave-waitlist'});
  assert.match(health.headers.get('cache-control') || '', /no-store/);
  console.log('PASS actual bundled function: explicit demo admissions open');

  await post('consumer', {email: 'invalid'}, 400, {error: 'invalid_input'});
  await post('consumer', {email: 'bot@example.test', honeypot: 'filled'}, 200,
    {accepted: true, confirmationRequired: true});
  assert.equal((await docs('waitlistEntries')).length, 0);
  assert.equal((await docs('waitlistEmailOutbox')).length, 0);
  console.log('PASS invalid input rejected; honeypot creates no subscriber or email job');

  const first = await post('consumer', {email: 'consumer@example.test', locale: 'en', marketingConsent: true}, 200,
    {accepted: true, confirmationRequired: true});
  assert.match(first.data.followUpToken, /^[a-f0-9]{64}$/);
  const duplicates = await Promise.all(['CONSUMER@example.test', ' consumer@example.test '].map(email =>
    post('consumer', {email, locale: 'ar'}, 200, {accepted: true, confirmationRequired: true})));
  assert(duplicates.every(({data}) => Object.keys(data).sort().join(',') === Object.keys(first.data).sort().join(',')));
  await post('consumer/profile', {followUpToken: first.data.followUpToken, city: 'Alexandria'}, 200, {updated: true});
  const business = {
    email: 'owner@example.test', restaurantName: 'Synthetic café', contactName: 'Fixture owner',
    city: 'Alexandria', role: 'owner', branchCount: 2, locale: 'ar',
  };
  await post('business', business, 200, {accepted: true, confirmationRequired: true});
  await post('business', {...business, email: 'OWNER@example.test'}, 200, {accepted: true, confirmationRequired: true});
  const entries = await docs('waitlistEntries');
  assert.equal(entries.length, 2);
  const consumer = entries.find(d => d.get('type') === 'consumer');
  const owner = entries.find(d => d.get('type') === 'business');
  assert.equal(consumer.get('city'), 'Alexandria');
  assert.equal(owner.get('verificationAccess'), 'none');
  assert(entries.every(d => d.get('status') === 'pending_confirmation'));
  const jobs = await docs('waitlistEmailOutbox');
  assert.equal(jobs.length, 2);
  assert(jobs.every(d => d.get('status') === 'queued' && d.get('attempts') === 0));
  assert.equal((await docs('waitlistDeduplication')).length, 2);
  assert.equal((await docs('waitlistConfirmations')).length, 2);
  assert.equal((await docs('waitlistUnsubscribes')).length, 2);
  assert.equal((await docs('waitlistFollowUps')).length, 1);
  console.log('PASS consumer and business signup through Hosting; concurrent/case-insensitive dedup, optional profile, double opt-in, exactly two queued jobs');

  // All seven collections: test both ordinary authenticated and anonymous
  // clients. Emulator rules context tokens are synthetic; no Auth project used.
  const port = Number(firestore.split(':')[1]);
  testEnv = await initializeTestEnvironment({projectId: project, firestore: {host: '127.0.0.1', port}});
  const subjects = [testEnv.unauthenticatedContext().firestore(), testEnv.authenticatedContext('fixture-user').firestore()];
  for (const collection of collections) {
    const [existing] = await docs(collection);
    assert(existing, collection);
    for (const client of subjects) {
      const ref = client.collection(collection);
      await assertFails(ref.get());
      await assertFails(ref.doc(existing.id).get());
      await assertFails(ref.doc('forbidden-fixture').set({fixture: true}));
      await assertFails(ref.doc(existing.id).update({fixture: true}));
      await assertFails(ref.doc(existing.id).delete());
    }
  }
  console.log('PASS 70 privacy denials: list/get/create/update/delete for both client types, all seven collections');

  // Use the actual outbox worker but inject a fake fetch implementation. No
  // external provider, production credentials, or network email requests.
  const firstAttemptKeys = new Map();
  const successKeys = new Map();
  const start = Date.now();
  const fake = (keys, status) => async (url, opts) => {
    assert.equal(url, 'https://api.resend.com/emails');
    const payload = JSON.parse(opts.body);
    assert.equal(payload.to.length, 1);
    assert(['consumer@example.test', 'owner@example.test'].includes(payload.to[0]));
    assert.match(opts.headers['Idempotency-Key'], /^waitlist-/);
    assert.match(payload.text, /https:\/\/example\.test\/confirm\//);
    keys.set(payload.to[0], opts.headers['Idempotency-Key']);
    return new Response(status === 200 ? JSON.stringify({id: 'synthetic-provider-id'}) : 'fixture error: private@example.test token=private', {status});
  };
  const failed = await deliverWaitlistEmails(db, providerEnv, fake(firstAttemptKeys, 500), {now: () => start});
  assert.equal(failed.delivered, 0);
  assert.equal(firstAttemptKeys.size, 2);
  for (const job of await docs('waitlistEmailOutbox')) {
    assert.equal(job.get('status'), 'retry');
    assert.equal(job.get('attempts'), 1);
    assert.doesNotMatch(job.get('lastError'), /private|example\.test|token=/);
  }
  const premature = await deliverWaitlistEmails(db, providerEnv, () => {
    throw new Error('retry must not send early');
  }, {now: () => start + 1000});
  assert.equal(premature.delivered, 0);
  assert((await docs('waitlistEmailOutbox')).every(job => job.get('attempts') === 1));
  const success = await deliverWaitlistEmails(db, providerEnv, fake(successKeys, 200), {now: () => start + 61_000});
  assert.equal(success.delivered, 2);
  assert.deepEqual(successKeys, firstAttemptKeys);
  for (const job of await docs('waitlistEmailOutbox')) {
    assert.equal(job.get('status'), 'sent');
    assert.equal(job.get('attempts'), 2);
    assert.equal(job.get('confirmToken'), undefined);
    assert.equal(job.get('unsubscribeToken'), undefined);
  }
  console.log('PASS mocked outbox failure/backoff/retry; stable idempotency keys; raw token scrubbing and redacted errors');

  for (const job of jobs) {
    await post('confirm', {token: job.get('confirmToken')}, 200, {confirmed: true});
    await post('confirm', {token: job.get('confirmToken')}, 409, {error: 'token_used'});
    await post('unsubscribe', {token: job.get('unsubscribeToken')}, 200, {unsubscribed: true});
    await post('unsubscribe', {token: job.get('unsubscribeToken')}, 200, {unsubscribed: true});
  }
  for (const entry of await docs('waitlistEntries')) {
    assert.equal(entry.get('status'), 'unsubscribed');
    assert.equal(entry.get('confirmationStatus'), 'confirmed');
    assert.equal(entry.get('marketingConsent'), false);
  }
  console.log('PASS real confirmation, single-use tokens and idempotent opt-out through Hosting');

  // Honeypot requests exercise the real distributed limiter without writing
  // additional subscriber records. Allow for one wall-clock window rollover.
  let limited = false;
  for (let i = 0; i < 21; i++) {
    const {response, data} = await post('consumer', {email: 'burst@example.test', honeypot: 'fixture'});
    if (response.status === 429) {
      assert.equal(data.error, 'rate_limited');
      assert(Number(response.headers.get('retry-after')) >= 1);
      limited = true;
      break;
    }
    assert.equal(response.status, 200);
  }
  assert(limited, 'distributed limiter must return 429');
  assert.equal((await docs('waitlistEntries')).length, 2);
  assert.equal((await docs('waitlistEmailOutbox')).length, 2);
  console.log('PASS distributed rate limit and Retry-After; no extra subscriber/email records');
  console.log('PASS complete demo-only Hosting/open-admissions smoke; no real email delivery');
} finally {
  try { if (testEnv) await testEnv.cleanup(); } finally { await deleteApp(app); }
}
