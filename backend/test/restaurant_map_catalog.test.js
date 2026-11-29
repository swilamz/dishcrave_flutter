import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { collection, doc, getDocs, limit, orderBy, query, setDoc } from 'firebase/firestore';

test('the Explore map reads canonical restaurant records and adds no client write access', async (t) => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, 'Run with the Firestore emulator');
  const environment = await initializeTestEnvironment({
    projectId: 'demo-dishcrave',
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  t.after(() => environment.cleanup());
  const ids = ['map-test-fixture-unclaimed', 'map-test-fixture-address-only', 'map-test-fixture-suspended'];

  await environment.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await Promise.all(ids.map((id, i) => setDoc(doc(db, 'restaurants', id), {
      name: `Map test fixture ${i}`,
      city: 'Alexandria',
      latitude: i === 1 ? null : 31.21,
      longitude: i === 1 ? null : 29.95,
      verificationStatus: i === 2 ? 'approved' : 'unclaimed',
      suspended: i === 2,
    })));
  });

  const cafe = environment.authenticatedContext('map-test-viewer').firestore();
  const catalog = (db) => query(collection(db, 'restaurants'), orderBy('name'), limit(100));
  const rows = await assertSucceeds(getDocs(catalog(cafe)));
  const matches = new Map(rows.docs.map((row) => [row.id, row.data()]));
  assert.deepEqual(ids.map((id) => matches.get(id).latitude), [31.21, null, 31.21]);
  assert.equal(matches.get(ids[0]).verificationStatus, 'unclaimed');
  assert.equal(matches.get(ids[2]).suspended, true);
  await assertFails(getDocs(catalog(environment.unauthenticatedContext().firestore())));
  await assertFails(setDoc(doc(cafe, 'restaurants', ids[0]), { latitude: 31.24 }, { merge: true }));
  await assertFails(getDocs(collection(cafe, 'businessApplications')));
});
