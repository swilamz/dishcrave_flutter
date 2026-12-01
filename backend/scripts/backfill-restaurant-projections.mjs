import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { backfillRestaurantProjections } from '../src/media/restaurant_projection.js';

const [projectId, option, extra] = process.argv.slice(2);
const localEmulator = /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/;
if (!/^demo-dishcrave(?:-[a-z0-9]+)*$/.test(projectId ?? '') ||
    !localEmulator.test(process.env.FIRESTORE_EMULATOR_HOST ?? '') ||
    (option !== undefined && option !== '--apply') || extra !== undefined) {
  throw new Error('Use a loopback Firestore emulator and pass its demo-dishcrave project ID, followed by optional --apply.');
}

const apply = option === '--apply';
const app = initializeApp({ projectId });
try {
  const db = getFirestore(app);
  let after;
  do {
    const page = await backfillRestaurantProjections(db, { apply, after });
    process.stdout.write(`${JSON.stringify({ projectId, mode: apply ? 'apply' : 'dry-run', ...page })}\n`);
    after = page.next;
  } while (after !== null);
} finally {
  await deleteApp(app);
}
