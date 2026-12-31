import 'dotenv/config';
import { deliverBusinessEmails, migrateVerificationEmails, reconcileEmailDelivery } from './verification_emails.js';
import { config as loadConfig } from './config.js';
import { openStorage } from './storage.js';
import { firebaseServices } from './firebase.js';
import { createMediaApp } from './app.js';
import { videoAvailable } from './processing.js';
import { accountClosureWorker } from './account_closure.js';
import { accountClosureSteps } from './account_closure_steps.js';
import { pruneModerationEvidence } from './moderation_retention.js';
process.umask(0o077);
let storage;
try {
  const config = loadConfig();
  const services = await firebaseServices();
  storage = await openStorage(config);
  await storage.cleanup();
  const app = createMediaApp({ config, storage, services });
  const server = app.listen(config.port, config.host);
  server.requestTimeout = config.timeout; server.headersTimeout = 15000; server.keepAliveTimeout = 5000;
  server.on('error', async error => {
    console.error(error.code === 'EADDRINUSE' ? 'Port is already in use. Stop the other server or change PORT.' : 'Cannot start media service. / تعذر تشغيل خدمة الوسائط.');
    await storage.close(); process.exitCode = 1;
  });
  server.on('listening', async () => {
    console.log(`Dishcrave media listening on ${config.host}:${config.port}`);
    console.log(`Storage: ${config.root}`);
    console.log(`Video processing: ${await videoAvailable() ? 'available' : 'unavailable — install ffmpeg'}`);
    console.log(JSON.stringify(await storage.stats()));
  });
  const cleanup = setInterval(() => Promise.all([storage.cleanup(),app.locals.menuScanner.cleanup()]).catch(() => console.error('Draft cleanup deferred.')), 3600000).unref();
  let processingEmails=false, emailWorker;
  if (process.env.RESEND_API_KEY && process.env.BUSINESS_EMAIL_FROM) {
    const emailTick=async()=>{
      if(processingEmails)return;processingEmails=true;
      try{
        await migrateVerificationEmails(services.social.db,services.resolveUser);
        await deliverBusinessEmails(services.social.db,process.env,fetch,services.resolveUser);
        await reconcileEmailDelivery(services.social.db);
      }catch{console.error('Business email retry deferred; inspect delivery records and indexes.');}
      finally{processingEmails=false;}
    };
    emailWorker=setInterval(emailTick,60000).unref();
    void emailTick();
  }
  let processingBlocks = false;
  const blockTick = async () => {
    if (processingBlocks) return;
    processingBlocks = true;
    try {
      await services.blocks.reconcileNotifications();
    } catch {
      console.error('Blocked notification cleanup deferred.');
    } finally {
      processingBlocks = false;
    }
  };
  const blockWorker = setInterval(blockTick, 60000).unref();
  void blockTick();
  let closing = false;
  let evidenceTimer;
  if (config.moderationEvidenceRetentionDays != null) {
    const tickEvidence = () => pruneModerationEvidence(services.social.db, config.moderationEvidenceRetentionDays)
      .catch(() => console.error('Moderation evidence cleanup deferred.'));
    evidenceTimer = setInterval(tickEvidence, 60000).unref();
    void tickEvidence();
  }
  let closureTimer, closureWork;
  if (config.accountClosureEnabled) {
    const { db, auth } = services.accountClosureWorkerContext;
    const worker = accountClosureWorker(db, auth, accountClosureSteps(db, storage, config.root), {
      inFlight: app.locals.accountClosure.inFlight,
      onFailure: step => console.error('Account closure step deferred.', { step }),
    });
    function wakeClosure() {
      if (closing || closureWork) return;
      closureWork = (async () => {
        const until = Date.now() + 15000;
        while (!closing && Date.now() < until && await worker.tick()) { /* drain bounded pages */ }
      })().catch(() => console.error('Account closure worker deferred.')).finally(() => { closureWork = null; });
    }
    app.locals.wakeAccountClosure = wakeClosure;
    closureTimer = setInterval(wakeClosure, 15000).unref();
    wakeClosure();
  }
  const stop = () => {
    if (closing) return; closing = true; clearInterval(cleanup); clearInterval(emailWorker); clearInterval(blockWorker);
    clearInterval(closureTimer);
    clearInterval(evidenceTimer);
    console.log('Finishing active requests before shutdown…');
    server.close(async () => { await closureWork; await storage.close(); process.exit(0); });
    server.closeIdleConnections();
  };
  process.on('SIGINT', stop); process.on('SIGTERM', stop);
} catch {
  console.error('Cannot start: check Firebase Admin credentials, MEDIA_STORAGE_ROOT permissions and configuration. No credentials were logged.');
  if (storage) await storage.close(); process.exitCode = 1;
}
