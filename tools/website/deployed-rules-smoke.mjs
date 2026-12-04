// Verify a read-only snapshot of the deployed rules against synthetic documents
// in an isolated Firestore emulator. No production records are queried.
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const project = 'demo-dishcrave';
assert.equal(process.env.WAITLIST_SMOKE_MODE, 'deployed-rules');
assert.equal(process.env.GCLOUD_PROJECT, project);
assert.equal(process.env.GOOGLE_CLOUD_PROJECT, project);
const host = process.env.FIRESTORE_EMULATOR_HOST || '';
assert.match(host, /^127\.0\.0\.1:\d+$/);
const require = createRequire(new URL('../../backend/package.json', import.meta.url));
const {initializeApp, deleteApp} = require('firebase-admin/app');
const {getFirestore} = require('firebase-admin/firestore');
const {initializeTestEnvironment, assertFails} = require('@firebase/rules-unit-testing');
const app = initializeApp({projectId: project}, 'deployed-rules-smoke');
const db = getFirestore(app);
const collections = [
  'waitlistEntries', 'waitlistDeduplication', 'waitlistConfirmations',
  'waitlistUnsubscribes', 'waitlistFollowUps', 'waitlistEmailOutbox', 'waitlistRateLimits',
];
let env;
try {
  for (const c of collections) assert((await db.collection(c).get()).empty, c);
  for (const c of collections) await db.collection(c).doc('fixture-existing').create({fixture: true});
  env = await initializeTestEnvironment({projectId: project, firestore: {host: '127.0.0.1', port: Number(host.split(':')[1])}});
  const clients = [
    env.unauthenticatedContext().firestore(),
    env.authenticatedContext('fixture-ordinary').firestore(),
    env.authenticatedContext('fixture-admin', {admin: true}).firestore(),
  ];
  for (const c of collections) for (const client of clients) {
    const col = client.collection(c), existing = col.doc('fixture-existing');
    await assertFails(col.get());
    await assertFails(existing.get());
    await assertFails(col.doc('fixture-forbidden').set({fixture: false}));
    await assertFails(existing.update({fixture: false}));
    await assertFails(existing.delete());
  }
  for (const c of collections) {
    const snap = await db.collection(c).get();
    assert.equal(snap.size, 1);
    assert.deepEqual(snap.docs[0].data(), {fixture: true});
  }
  console.log('PASS deployed rules snapshot: 105 permission denials across seven collections, anonymous/ordinary/admin clients; all synthetic records unchanged');
} finally {
  try { if (env) await env.cleanup(); } finally { await deleteApp(app); }
}
