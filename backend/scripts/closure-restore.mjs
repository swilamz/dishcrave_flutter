// An offline rehearsal against an explicitly selected loopback emulator.
import 'dotenv/config';
import { realpath, stat } from 'node:fs/promises';
import path from 'node:path';
import { deleteApp, getApp } from 'firebase-admin/app';
import { accountClosureWorker, closureJob, queueClosureReplay } from '../src/media/account_closure.js';
import { accountClosureSteps } from '../src/media/account_closure_steps.js';
import { config } from '../src/media/config.js';
import { firebaseServices, mediaFirebaseTarget } from '../src/media/firebase.js';
import { createMenuScanner } from '../src/media/menu_scanner.js';
import { openStorage } from '../src/media/storage.js';

const [action, uid, restoredRoot, ...rest] = process.argv.slice(2);
let storage, firebaseApp;
try {
  if (action !== '--replay' || !uid || rest.length || !restoredRoot || !path.isAbsolute(restoredRoot) ||
      !mediaFirebaseTarget(process.env).emulated) {
    throw new Error('Use --replay <uid> <absolute restored root> with paired loopback Firebase emulators.');
  }
  const copy = await realpath(restoredRoot);
  const mediaRoot = config().root;
  const primary = await realpath(mediaRoot).catch(error => {
    if (error.code === 'ENOENT') return path.resolve(mediaRoot);
    throw error;
  });
  if (copy === primary || copy.startsWith(`${primary}${path.sep}`)) {
    throw new Error('Use --replay with a restored copy outside the current media root.');
  }
  if (!(await stat(path.join(copy, 'index.sqlite'))).isFile()) {
    throw new Error('Use --replay with a copy of the verified media backup.');
  }
  const settings = config({ ...process.env, MEDIA_STORAGE_ROOT: copy });
  const services = await firebaseServices();
  firebaseApp = getApp('local-media');
  const { db, auth } = services.accountClosureWorkerContext;
  storage = await openStorage(settings);
  createMenuScanner({ storage, services });
  await queueClosureReplay(db, auth, uid);
  const worker = accountClosureWorker(db, auth, accountClosureSteps(db, storage, settings.root), {
    onFailure: step => console.error('Restore replay step deferred.', { step }),
  });
  const deadline = Date.now() + 30_000;
  while (Date.now() < deadline && await worker.tick({ onlyUid: uid })) { /* resume bounded batches */ }
  const state = (await closureJob(db, uid).get()).get('status');
  if (state === 'completed') {
    console.log('Verified closure cleanup completed in the isolated restore.');
  } else {
    console.error('Restore replay is incomplete. Keep the restored service offline and resume this job.');
    process.exitCode = 1;
  }
} catch (error) {
  console.error(error instanceof Error && error.message.startsWith('Use --replay') ? error.message :
    'Could not complete isolated restore replay. Check the trusted marker, emulator setup or backend logs.');
  process.exitCode = 1;
} finally {
  await storage?.close();
  if (firebaseApp) await deleteApp(firebaseApp);
}
