import 'dotenv/config';
import { deleteApp, getApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { firebaseServices } from '../src/media/firebase.js';
import { backfillRestaurantProjections } from '../src/media/restaurant_projection.js';

const [projectId, ...options] = process.argv.slice(2);
const ratings = options.includes('--ratings');
const localEmulator = /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/;
const emulator = /^demo-dishcrave(?:-[a-z0-9]+)*$/.test(projectId ?? '') &&
  localEmulator.test(process.env.FIRESTORE_EMULATOR_HOST ?? '');
const live = projectId === 'dishcrave-app' && process.env.FIREBASE_PROJECT_ID === projectId &&
  !process.env.FIRESTORE_EMULATOR_HOST && !process.env.FIREBASE_AUTH_EMULATOR_HOST;
if ((!emulator && !live) || options.some(key => !['--apply', '--ratings'].includes(key)) || new Set(options).size !== options.length) {
  throw new Error('Pass the loopback emulator project ID, or dishcrave-app with matching live Firebase credentials. Add --ratings to include canonical customer rating reconciliation. Add --apply only for an authorized repair.');
}

const apply = options.includes('--apply');
let app;
try {
  let db;
  if (emulator) {
    app = initializeApp({ projectId });
    db = getFirestore(app);
  } else {
    db = (await firebaseServices()).social.db;
    app = getApp('local-media');
  }
  for (const orphansOnly of [false, true]) {
    let after;
    do {
      const page = await backfillRestaurantProjections(db, { apply, after, orphansOnly, ratings });
      process.stdout.write(`${JSON.stringify({
        projectId, scope: orphansOnly ? 'orphans' : 'canonical',
        mode: apply ? 'apply' : 'dry-run', ...page,
      })}\n`);
      after = page.next;
    } while (after !== null);
  }
} finally {
  if (app) await deleteApp(app);
}
