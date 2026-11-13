import 'dotenv/config';
import { config as loadConfig } from './config.js';
import { openStorage } from './storage.js';
import { firebaseServices } from './firebase.js';
import { createMediaApp } from './app.js';
import { videoAvailable } from './processing.js';
process.umask(0o077);
let storage;
try {
  const config = loadConfig();
  const services = await firebaseServices();
  storage = await openStorage(config);
  await storage.cleanup();
  const server = createMediaApp({ config, storage, services }).listen(config.port, config.host);
  server.requestTimeout = config.timeout; server.headersTimeout = 15000; server.keepAliveTimeout = 5000;
  server.on('error', async error => {
    console.error(error.code === 'EADDRINUSE' ? 'Port is already in use. Stop the other server or change PORT.' : 'Cannot start local media server.');
    await storage.close(); process.exitCode = 1;
  });
  server.on('listening', async () => {
    console.log(`Dishcrave media listening on ${config.host}:${config.port}`);
    console.log(`Storage: ${config.root}`);
    console.log(`Video processing: ${await videoAvailable() ? 'available' : 'unavailable — install ffmpeg'}`);
    console.log(JSON.stringify(await storage.stats()));
  });
  const cleanup = setInterval(() => storage.cleanup().catch(() => console.error('Draft cleanup deferred.')), 3600000).unref();
  let closing = false;
  const stop = () => {
    if (closing) return; closing = true; clearInterval(cleanup);
    console.log('Finishing active requests before shutdown…');
    server.close(async () => { await storage.close(); process.exit(0); });
    server.closeIdleConnections();
  };
  process.on('SIGINT', stop); process.on('SIGTERM', stop);
} catch {
  console.error('Cannot start: check Firebase Admin credentials, MEDIA_STORAGE_ROOT permissions and configuration. No credentials were logged.');
  if (storage) await storage.close(); process.exitCode = 1;
}
