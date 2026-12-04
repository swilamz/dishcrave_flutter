import 'dotenv/config';
import { deleteApp, getApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { firebaseServices } from '../src/media/firebase.js';

const [project, extra] = process.argv.slice(2);
const emulator = /^demo-dishcrave(?:-[a-z0-9]+)*$/.test(project ?? '') &&
  /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/.test(process.env.FIRESTORE_EMULATOR_HOST ?? '');
const production = project === 'dishcrave-app' &&
  process.env.FIREBASE_PROJECT_ID === project && !process.env.FIRESTORE_EMULATOR_HOST;
if ((!emulator && !production) || extra !== undefined) {
  throw new Error('Specify dishcrave-app with its configured read access, or a demo-dishcrave project on a loopback emulator.');
}

const collections = [
  'waitlistEntries', 'waitlistDeduplication', 'waitlistConfirmations',
  'waitlistUnsubscribes', 'waitlistFollowUps', 'waitlistEmailOutbox', 'waitlistRateLimits',
];
const statuses = ['pending_confirmation', 'registered', 'invited', 'converted', 'unsubscribed', 'suppressed'];
let app;
try {
  let db;
  if (emulator) {
    app = initializeApp({ projectId: project });
    db = getFirestore(app);
  } else {
    db = (await firebaseServices()).social.db;
    app = getApp('local-media');
  }
  const snapshot = await db.runTransaction(async tx => {
    const count = async query => (await tx.get(query.count())).data().count;
    const counts = Object.fromEntries(await Promise.all(collections.map(async name =>
      [name, await count(db.collection(name))],
    )));
    const entries = db.collection('waitlistEntries');
    const byStatus = Object.fromEntries(await Promise.all(statuses.map(async status =>
      [status, counts.waitlistEntries > 0 ? await count(entries.where('status', '==', status)) : 0],
    )));
    return {
      counts,
      byStatus: {
        ...byStatus,
        other: counts.waitlistEntries - Object.values(byStatus).reduce((sum, count) => sum + count, 0),
      },
    };
  }, { readOnly: true });
  console.log(JSON.stringify({ project, mode: 'read-only aggregates', checkedAt: new Date().toISOString(), ...snapshot }, null, 2));
} finally {
  if (app) await deleteApp(app);
}
