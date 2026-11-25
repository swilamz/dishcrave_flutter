import { createMediaBackup, verifyMediaBackup } from '../src/media/storage_backup.js';

const [command, source, destination, ...extra] = process.argv.slice(2);
try {
  if (extra.length || !source ||
      !(command === 'create' && destination || command === 'verify' && !destination)) {
    throw new Error(
      'Usage: npm run media:backup -- create <offline-media-root> <new-backup-directory>\n' +
      '       npm run media:backup -- verify <backup-directory>',
    );
  }
  const result = command === 'create'
    ? await createMediaBackup(source, destination)
    : await verifyMediaBackup(source);
  console.log(JSON.stringify({ verified: true, ...result }));
} catch (error) {
  // Filesystem errors may contain private paths. Report the code only.
  console.error(error.code ? `Media backup failed (${error.code}).` : error.message);
  process.exitCode = 1;
}
