import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import http from 'node:http';
import path from 'node:path';
import { initializeTestEnvironment, assertFails } from '@firebase/rules-unit-testing';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

import {
  normalizeEmail,
  isValidEmailFormat,
  normalizeEgyptianPhone,
} from '../src/waitlist/validation.js';
import {
  confirmWaitlistToken,
  registerBusiness,
  registerConsumer,
  unsubscribeWaitlistToken,
  updateConsumerOptionalProfile,
} from '../src/waitlist/service.js';
import {
  deleteWaitlistEntry,
  exportWaitlistCsv,
  getWaitlistStats,
  listWaitlistEntries,
  sanitizeCsvCell,
  updateWaitlistEntryStatus,
} from '../src/waitlist/admin.js';
import { deliverWaitlistEmails } from '../src/waitlist/emails.js';
import { createWaitlistRouter } from '../src/waitlist/http.js';

const PROJECT_ID = 'demo-dishcrave';
const RULES_PATH = path.resolve('..', 'firestore.rules');

let testEnv;
let adminApp;
let db;

async function setup() {
  const rules = await fs.readFile(RULES_PATH, 'utf8');
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { rules },
  });
  adminApp = initializeApp({ projectId: PROJECT_ID }, `waitlist-test-${Date.now()}`);
  db = getFirestore(adminApp);
}

async function teardown() {
  if (adminApp) await deleteApp(adminApp);
  if (testEnv) await testEnv.cleanup();
}

test('Validation: email normalization and Egyptian phone formats', () => {
  assert.equal(normalizeEmail('  User.Name@Example.COM '), 'user.name@example.com');
  assert.equal(normalizeEmail('mailto:Hello@DishCrave.online'), 'hello@dishcrave.online');
  assert.equal(isValidEmailFormat('hello@dishcrave.online'), true);
  assert.equal(isValidEmailFormat('bad@@domain.com'), false);
  assert.equal(isValidEmailFormat('no-tld@localhost'), false);

  assert.equal(normalizeEgyptianPhone('01012345678'), '+201012345678');
  assert.equal(normalizeEgyptianPhone('+20 11 9876 5432'), '+201198765432');
  assert.equal(normalizeEgyptianPhone('00201555551234'), '+201555551234');
  assert.equal(normalizeEgyptianPhone('034801234'), '+2034801234');
  assert.equal(normalizeEgyptianPhone('12345'), null);
  assert.equal(normalizeEgyptianPhone('+14155551234'), null);
});

test('CSV formula injection neutralization', () => {
  assert.equal(sanitizeCsvCell('=CMD("calc")'), `"'=CMD(""calc"")"`);
  assert.equal(sanitizeCsvCell('+SUM(A1:A2)'), "'+SUM(A1:A2)");
  assert.equal(sanitizeCsvCell('-1+1'), "'-1+1");
  assert.equal(sanitizeCsvCell('@HYPERLINK("x")'), `"'@HYPERLINK(""x"")"`);
  assert.equal(sanitizeCsvCell('Normal Restaurant'), 'Normal Restaurant');
});

test('Waitlist end-to-end lifecycle, concurrency, security rules, email, and admin', async t => {
  await setup();
  t.after(teardown);

  await testEnv.clearFirestore();

  // 1. Consumer registration + optional profile enrichment
  const c1 = await registerConsumer(db, {
    email: '  Omar.Ali@Example.com ',
    locale: 'en',
    marketingConsent: true,
  });
  assert.equal(c1.accepted, true);
  assert.equal(c1.confirmationRequired, true);
  assert.match(c1.followUpToken, /^[a-f0-9]{64}$/);

  const profRes = await updateConsumerOptionalProfile(db, {
    followUpToken: c1.followUpToken,
    firstName: 'Omar',
    city: 'Alexandria',
    platform: 'ios',
  });
  assert.equal(profRes.updated, true);

  // 2. Anti-enumeration: duplicate registration returns identical response shape
  const cDup = await registerConsumer(db, {
    email: 'omar.ali@example.com',
    locale: 'ar',
    marketingConsent: false,
  });
  assert.equal(cDup.accepted, true);
  assert.equal(cDup.confirmationRequired, true);

  // Concurrent duplicate submissions should only create 1 entry
  await Promise.all([
    registerConsumer(db, { email: 'race@example.com', locale: 'en' }),
    registerConsumer(db, { email: 'RACE@example.com', locale: 'en' }),
    registerConsumer(db, { email: ' race@example.com ', locale: 'en' }),
  ]);
  const raceEntries = await db.collection('waitlistEntries').where('normalizedEmail', '==', 'race@example.com').get();
  assert.equal(raceEntries.size, 1);

  // 3. Business registration (Arabic & English, Egyptian phone)
  const b1 = await registerBusiness(db, {
    restaurantName: 'مطعم النيل - Nile Bistro',
    contactName: 'أحمد حسن',
    email: 'owner@nilebistro.eg',
    phone: '01012345678',
    city: 'Cairo',
    role: 'owner',
    branchCount: 2,
    websiteOrSocial: 'https://instagram.com/nilebistro',
    locale: 'ar',
    marketingConsent: true,
  });
  assert.equal(b1.accepted, true);

  const bizDocs = await db.collection('waitlistEntries').where('type', '==', 'business').get();
  assert.equal(bizDocs.size, 1);
  assert.equal(bizDocs.docs[0].data().verificationAccess, 'none');
  assert.equal(bizDocs.docs[0].data().phone, '+201012345678');

  // 4. Email delivery outbox + Resend mock + failure retry
  const outboxSnap = await db.collection('waitlistEmailOutbox').get();
  assert.ok(outboxSnap.size >= 3);
  const firstJob = outboxSnap.docs[0].data();
  const confirmToken = firstJob.confirmToken;
  const unsubToken = firstJob.unsubscribeToken;

  // Simulate transient email provider failure first
  const failRes = await deliverWaitlistEmails(
    db,
    { RESEND_API_KEY: 're_test_123', WAITLIST_EMAIL_FROM: 'DishCrave <waitlist@dishcrave.online>', WAITLIST_SITE_URL: 'https://dishcrave.online' },
    async () => new Response('rate limit', { status: 500 }),
  );
  assert.equal(failRes.delivered, 0);

  // Now simulate success after advancing time
  let sentCount = 0;
  const okRes = await deliverWaitlistEmails(
    db,
    { RESEND_API_KEY: 're_test_123', WAITLIST_EMAIL_FROM: 'DishCrave <waitlist@dishcrave.online>', WAITLIST_SITE_URL: 'https://dishcrave.online' },
    async () => {
      sentCount += 1;
      return new Response(JSON.stringify({ id: `email_${sentCount}` }), { status: 200 });
    },
    { now: () => Date.now() + 10 * 60 * 1000 },
  );
  assert.ok(okRes.delivered >= 1);

  // 5. Token confirmation (single-use)
  const confirmed = await confirmWaitlistToken(db, { token: confirmToken });
  assert.equal(confirmed.confirmed, true);
  await assert.rejects(() => confirmWaitlistToken(db, { token: confirmToken }), /already been used/);

  // 6. Unsubscribe workflow
  const unsub = await unsubscribeWaitlistToken(db, { token: unsubToken });
  assert.equal(unsub.unsubscribed, true);

  // 7. Firestore Security Rules: public & signed-in non-admin users cannot read/write waitlist collections
  const unauthDb = testEnv.unauthenticatedContext().firestore();
  const userDb = testEnv.authenticatedContext('ordinary-user').firestore();
  await assertFails(unauthDb.collection('waitlistEntries').get());
  await assertFails(userDb.collection('waitlistEntries').get());
  await assertFails(userDb.collection('waitlistEmailOutbox').get());
  await assertFails(userDb.collection('waitlistConfirmations').get());

  // 8. Admin stats, bounded pagination, status update, CSV export, and delete
  const stats = await getWaitlistStats(db);
  assert.equal(stats.totals.consumer, 2);
  assert.equal(stats.totals.business, 1);

  const page1 = await listWaitlistEntries(db, { limit: 2 });
  assert.equal(page1.items.length, 2);
  assert.ok(page1.nextCursor);
  const page2 = await listWaitlistEntries(db, { limit: 2, cursor: page1.nextCursor });
  assert.equal(page2.items.length, 1);

  const targetId = bizDocs.docs[0].id;
  await updateWaitlistEntryStatus(db, { entryId: targetId, status: 'invited', adminNote: 'Wave 1' }, 'admin-uid');
  const csv = await exportWaitlistCsv(db, { type: 'business' });
  assert.match(csv, /nilebistro\.eg/);

  await deleteWaitlistEntry(db, targetId);
  const afterDelete = await db.collection('waitlistEntries').doc(targetId).get();
  assert.equal(afterDelete.exists, false);

  // 9. HTTP router: oversized payload, invalid input, and rate limiting
  const app = createWaitlistRouter(db, { env: { NODE_ENV: 'test' } });
  const server = http.createServer(app);
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(() => server.close());
  const { port } = server.address();
  const baseUrl = `http://127.0.0.1:${port}`;

  const badEmailRes = await fetch(`${baseUrl}/api/waitlist/consumer`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'not-an-email' }),
  });
  assert.equal(badEmailRes.status, 400);

  const hugeRes = await fetch(`${baseUrl}/api/waitlist/consumer`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: 'ok@example.com', extra: 'x'.repeat(20000) }),
  });
  assert.equal(hugeRes.status, 413);

  // Trigger rate limit (limit is 10 per minute; we already sent 1)
  let hit429 = false;
  for (let i = 0; i < 12; i++) {
    const r = await fetch(`${baseUrl}/api/waitlist/consumer`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: `rl${i}@example.com` }),
    });
    if (r.status === 429) {
      hit429 = true;
      break;
    }
  }
  assert.equal(hit429, true);
});
