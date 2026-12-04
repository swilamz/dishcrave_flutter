import test, { before, after } from 'node:test';
import assert from 'node:assert/strict';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { registerConsumer, registerBusiness, confirmWaitlistToken, unsubscribeWaitlistToken } from '../src/waitlist/service.js';
import { deliverWaitlistEmails } from '../src/waitlist/emails.js';
import { deleteWaitlistEntry } from '../src/waitlist/admin.js';

const projectId = 'demo-dishcrave-waitlist-reliability';
const env = { RESEND_API_KEY: 'fixture-only', WAITLIST_EMAIL_FROM: 'DishCrave <waitlist@example.test>', WAITLIST_SITE_URL: 'https://example.test' };
let app, db;
before(() => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  app = initializeApp({ projectId }, projectId);
  db = getFirestore(app);
});
after(async () => { if (app) await deleteApp(app); });
const success = () => new Response(JSON.stringify({ id: 'fixture-provider-id' }), { status: 200 });
async function fixture(email, now = Date.now) {
  await registerConsumer(db, { email }, { now });
  const [entry] = (await db.collection('waitlistEntries').where('email', '==', email).get()).docs;
  const jobs = (await db.collection('waitlistEmailOutbox').where('entryId', '==', entry.id).get()).docs;
  return { entry, job: jobs[0], jobs };
}

test('resend confirmation cannot rewrite already confirmed registration', async () => {
  const t = Date.now();
  const first = await fixture('duplicate@example.test', () => t);
  const second = await fixture('duplicate@example.test', () => t + 16 * 60_000);
  assert.equal(second.jobs.length, 2);
  await confirmWaitlistToken(db, { token: first.job.get('confirmToken') }, { now: () => t + 17 * 60_000 });
  const before = await first.entry.ref.get();
  const other = second.jobs.find(job => job.id !== first.job.id);
  await assert.rejects(confirmWaitlistToken(db, { token: other.get('confirmToken') }, { now: () => t + 18 * 60_000 }), { code: 'token_used' });
  assert.equal((await first.entry.ref.get()).updateTime.isEqual(before.updateTime), true);
});

test('outbox recovers an abandoned sending claim and skips jobs for inactive or expired registrations', async () => {
  const t = Date.now();
  const abandoned = await fixture('abandoned@example.test', () => t);
  await abandoned.job.ref.update({ status: 'sending', attempts: 1, updatedAt: Timestamp.fromMillis(t - 3600_000) });
  const unsub = await fixture('unsubscribed@example.test', () => t);
  await unsubscribeWaitlistToken(db, { token: unsub.job.get('unsubscribeToken') });
  const deleted = await fixture('deleted@example.test', () => t);
  await deleteWaitlistEntry(db, deleted.entry.id);
  const expired = await fixture('expired@example.test', () => t - 49 * 3600_000);
  const sent = [];
  await deliverWaitlistEmails(db, env, async (_url, options) => {
    sent.push(JSON.parse(options.body).to[0]);
    return success();
  }, { now: () => t });
  assert.deepEqual(sent, ['abandoned@example.test']);
  assert.equal((await abandoned.job.ref.get()).get('status'), 'sent');
  for (const row of [unsub, deleted, expired]) {
    const snap = await row.job.ref.get();
    assert.equal(snap.get('status'), 'cancelled');
    assert.equal(snap.get('confirmToken'), undefined);
    assert.equal(snap.get('unsubscribeToken'), undefined);
  }
});

test('provider error body is not persisted and current retry delay is respected', async () => {
  const t = Date.now();
  const { job } = await fixture('retry@example.test', () => t);
  await deliverWaitlistEmails(db, env, async () => new Response('private email retry@example.test token=secret', { status: 500 }), { now: () => t });
  const failed = await job.ref.get();
  assert.equal(failed.get('status'), 'retry');
  assert.doesNotMatch(failed.get('lastError'), /private|example\.test|secret/);
  let sends = 0;
  await deliverWaitlistEmails(db, env, async () => { sends++; return success(); }, { now: () => t + 1000 });
  assert.equal(sends, 0);
  await deliverWaitlistEmails(db, env, async () => { sends++; return success(); }, { now: () => t + 61_000 });
  assert.equal(sends, 1);
});

test('business registration validates string branch counts with same bounds as numbers', async () => {
  const data = { email: 'invalid-business@example.test', restaurantName: 'Test café', contactName: 'Test owner', city: 'Cairo', role: 'owner' };
  for (const branchCount of ['0', '501', '999']) {
    await assert.rejects(registerBusiness(db, { ...data, branchCount }), { code: 'invalid_input' });
  }
});
