import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { pathToFileURL } from 'node:url';
import { validHandle } from '../src/media/profile_handles.js';

// No writes. Only read the fields required for reconciliation.
export async function reportHandles(db, groups = new Map(), transaction) {
  const rows = async query => transaction ? (await transaction.get(query)).docs : query.stream();
  const invalid = [], unpublished = [], missingClaims = [], conflicts = [];
  let users = 0;
  for await (const doc of await rows(db.collection('users').select('handle','accountKind','profileComplete'))) {
    users++;
    const handle = doc.get('handle');
    if (doc.get('accountKind') === 'business' || doc.get('profileComplete') !== true) {
      if (handle) unpublished.push(doc.id);
      continue;
    }
    if (!validHandle(handle)) invalid.push(doc.id);
    if (typeof handle !== 'string' || !handle) continue;
    const key = handle.toLowerCase();
    if (!groups.has(key)) groups.set(key, []);
    groups.get(key).push(doc.id);
  }
  const duplicates = [];
  const claims = new Map();
  for await (const doc of await rows(db.collection('handles').select('uid'))) {
    claims.set(doc.id, doc.get('uid'));
    if (!validHandle(doc.id) || !groups.get(doc.id)?.includes(doc.get('uid'))) conflicts.push(doc.id);
  }
  for (const [handle, uids] of groups) {
    if (uids.length > 1) duplicates.push({handle, uids});
    if (validHandle(handle) && !claims.has(handle)) missingClaims.push(handle);
  }
  return { users, duplicates, invalid, unpublished, missingClaims, conflicts };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  if (!/^(localhost|127\.0\.0\.1):\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST || '')) {
    throw new Error('A local Firestore emulator is required.');
  }
  const app = initializeApp({projectId:'demo-dishcrave'});
  try { console.log(JSON.stringify(await reportHandles(getFirestore(app)), null, 2)); }
  finally { await deleteApp(app); }
}
