import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { collection, doc, documentId, getDoc, getDocs, limit, orderBy, query, setDoc } from 'firebase/firestore';
import { backfillRestaurantProjections, syncRestaurantProjection } from '../src/media/restaurant_projection.js';

test('Explore reads the backfilled public map and excludes suspended and private restaurants', async (t) => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  const environment = await initializeTestEnvironment({
    projectId: 'demo-dishcrave-map-projection',
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  t.after(() => environment.cleanup());
  const app = initializeApp({ projectId: 'demo-dishcrave-map-projection' }, 'map-projection');
  t.after(() => deleteApp(app));
  const admin = getFirestore(app);
  const ids = ['map-test-fixture-unclaimed', 'map-test-fixture-address-only', 'map-test-fixture-suspended'];

  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all(ids.map((id, i) => setDoc(doc(db, 'restaurants', id), {
      name: `Map test fixture ${i}`,
      city: 'Alexandria',
      address: 'Synthetic branch address, Alexandria',
      latitude: i === 1 ? null : 31.21,
      longitude: i === 1 ? null : 29.95,
      locationEvidence: i === 1 ? null : {
        address: 'Synthetic branch address, Alexandria', latitude: 31.21, longitude: 29.95,
        precision: 'branch', sourceUrl: 'https://example.test/branch', checkedAt: '2026-11-17',
        sourceType: 'official_locator', confidence: 'high', method: 'Matched official address', reviewer: 'Fixture reviewer',
      },
      evidence: 'private document', managerUids: ['private manager'],
      verificationStatus: i === 2 ? 'approved' : 'unclaimed',
      suspended: i === 2,
    })));
  });
  assert.deepEqual(await backfillRestaurantProjections(admin), { scanned: 3, eligible: 2, updated: 0, invalid: 0, next: null });
  assert.equal((await admin.collection('publicRestaurants').get()).size, 0);
  assert.equal((await backfillRestaurantProjections(admin, { apply: true })).updated, 3);

  const cafe = environment.authenticatedContext('map-test-viewer').firestore();
  const catalog = (db) => query(collection(db, 'publicRestaurants'), orderBy(documentId()), limit(32));
  const rows = await assertSucceeds(getDocs(catalog(cafe)));
  const matches = new Map(rows.docs.map((row) => [row.id, row.data()]));
  assert.deepEqual(ids.map((id) => matches.get(id)?.latitude ?? null), [31.21, null, null]);
  assert.equal(matches.get(ids[0]).verificationStatus, 'unclaimed');
  assert.equal(matches.has(ids[2]), false);
  assert.deepEqual([...matches.values()].map(row => row.evidence), [undefined, undefined]);
  await assertFails(getDoc(doc(cafe, 'restaurants', ids[0])));
  await assertFails(getDocs(catalog(environment.unauthenticatedContext().firestore())));
  await assertFails(setDoc(doc(cafe, 'restaurants', ids[0]), { latitude: 31.24 }, { merge: true }));
  await assertFails(setDoc(doc(cafe, 'publicRestaurants', ids[0]), { latitude: 31.24 }, { merge: true }));
  await assertFails(getDocs(collection(cafe, 'businessApplications')));
  await admin.doc(`restaurants/${ids[0]}`).update({ suspended: true });
  await syncRestaurantProjection(admin, ids[0]);
  assert.equal((await assertSucceeds(getDoc(doc(cafe, 'publicRestaurants', ids[0])))).exists(), false);
});
