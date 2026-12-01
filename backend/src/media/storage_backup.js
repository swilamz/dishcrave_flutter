import { createHash } from 'node:crypto';
import { constants, createWriteStream } from 'node:fs';
import {
  chmod, lstat, mkdir, open, readFile, realpath, rename, rm, writeFile,
} from 'node:fs/promises';
import path from 'node:path';
import { backup, DatabaseSync } from 'node:sqlite';
import { Transform } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { validId } from './config.js';
import { mediaFilePaths } from './storage.js';

const indexName = 'index.sqlite';
const manifestName = 'manifest.json';
const sqliteSidecars = ['-wal', '-shm', '-journal'];
const completeStates = new Set([
  'ready', 'publishing', 'published', 'avatar', 'business', 'menu-source',
]);

// Only internally constructed paths are accepted. Check parent components as
// well as the file so an avatars or posts symlink cannot pull in other files.
async function hasRegularFile(root, relative) {
  const components = relative.split(path.sep);
  let current = root;
  for (const [i, component] of components.entries()) {
    current = path.join(current, component);
    let info;
    try {
      info = await lstat(current);
    } catch (error) {
      if (error.code === 'ENOENT') return false;
      throw error;
    }
    const last = i === components.length - 1;
    if (last ? !info.isFile() : !info.isDirectory()) {
      throw new Error('Media backup encountered a symlink or unexpected file type.');
    }
  }
  return true;
}

async function fingerprint(root, relative, destination) {
  const input = await open(
    path.join(root, relative),
    constants.O_RDONLY | constants.O_NOFOLLOW,
  );
  const hash = createHash('sha256');
  let bytes = 0;
  const update = chunk => {
    bytes += chunk.length;
    hash.update(chunk);
  };
  try {
    if (!(await input.stat()).isFile()) throw new Error('A backup input is not a regular file.');
    const stream = input.createReadStream({ autoClose: false });
    if (destination) {
      const target = path.join(destination, relative);
      await mkdir(path.dirname(target), { recursive: true, mode: 0o700 });
      await pipeline(stream, new Transform({
        transform(chunk, _encoding, done) {
          update(chunk);
          done(null, chunk);
        },
      }), createWriteStream(target, { flags: 'wx', mode: 0o600, flush: true }));
    } else {
      for await (const chunk of stream) update(chunk);
    }
    return { path: relative, bytes, sha256: hash.digest('hex') };
  } finally {
    await input.close();
  }
}

async function inventory(root, db, destination) {
  const checks = db.prepare('PRAGMA quick_check').all();
  if (checks.length !== 1 || checks[0].quick_check !== 'ok') {
    throw new Error('Media index failed SQLite integrity validation.');
  }
  const entries = [];
  let interrupted = 0;
  for (const row of db.prepare('SELECT id, uid, post, state, bytes FROM media ORDER BY id').iterate()) {
    if (!validId(row.id)) throw new Error('Media index contains an invalid ID.');
    if (['uploading', 'expiring'].includes(row.state)) {
      interrupted++;
      continue;
    }
    if (!completeStates.has(row.state) || !Number.isSafeInteger(row.bytes)) {
      throw new Error('Media index contains an unsupported or incomplete record.');
    }
    const pair = [];
    for (const thumbnail of [false, true]) {
      let entry;
      for (const file of mediaFilePaths(row.id, thumbnail, row)) {
        if (!await hasRegularFile(root, file)) continue;
        entry = await fingerprint(root, file, destination);
        break;
      }
      if (!entry?.bytes) throw new Error('An indexed attachment or thumbnail is missing or empty.');
      pair.push(entry);
    }
    if (pair[0].bytes + pair[1].bytes !== row.bytes) {
      throw new Error('Indexed media size does not match the attachment and thumbnail.');
    }
    entries.push(...pair);
  }
  return { entries, interrupted };
}

async function withIndex(root, action) {
  if (!await hasRegularFile(root, indexName)) throw new Error('Media index is missing.');
  const db = new DatabaseSync(path.join(root, indexName), { readOnly: true });
  try {
    return await action(db);
  } finally {
    db.close();
  }
}

async function checkSnapshot(root, manifest) {
  if (manifest?.version !== 1 || !Array.isArray(manifest.entries)) {
    throw new Error('Unsupported media backup manifest.');
  }
  // A verified backup must have a standalone index. Replaying an unlisted WAL
  // could change the checked database and make a restore unrepeatable.
  for (const suffix of sqliteSidecars) {
    if (await hasRegularFile(root, indexName + suffix)) {
      throw new Error('Backup index has unexpected SQLite sidecar files.');
    }
  }
  if (!await hasRegularFile(root, indexName)) throw new Error('Media index is missing.');
  const recorded = new Map(manifest.entries.map(entry => [entry?.path, entry]));
  const compare = entry => {
    const expected = recorded.get(entry.path);
    if (expected?.bytes !== entry.bytes || expected?.sha256 !== entry.sha256) {
      throw new Error('Backup content does not match its size or checksum.');
    }
    recorded.delete(entry.path);
  };
  compare(await fingerprint(root, indexName));
  const { entries, interrupted } = await withIndex(root, db => inventory(root, db));
  for (const entry of entries) compare(entry);
  if (recorded.size || manifest.entries.length !== entries.length + 1 ||
      manifest.interrupted !== interrupted) {
    throw new Error('Backup manifest and index inventory disagree.');
  }
  return {
    mediaRecords: entries.length / 2,
    interrupted,
    mediaBytes: entries.reduce((sum, entry) => sum + entry.bytes, 0),
  };
}

export async function verifyMediaBackup(directory) {
  const root = await realpath(directory);
  if (!await hasRegularFile(root, manifestName)) throw new Error('Backup manifest is missing.');
  const contents = await readFile(path.join(root, manifestName), 'utf8');
  let manifest;
  try {
    manifest = JSON.parse(contents);
  } catch {
    throw new Error('Media backup manifest is invalid JSON.');
  }
  return checkSnapshot(root, manifest);
}

export async function createMediaBackup(source, destination) {
  const root = await realpath(source);
  const output = path.resolve(destination);
  const target = path.join(await realpath(path.dirname(output)), path.basename(output));
  const relative = path.relative(root, target);
  if (!relative || (!path.isAbsolute(relative) && relative.split(path.sep)[0] !== '..')) {
    throw new Error('Choose a new backup directory outside the media storage root.');
  }
  const lockPath = path.join(root, '.server.lock');
  const lock = await open(lockPath, 'wx', 0o600).catch(error => {
    if (error.code !== 'EEXIST') throw error;
    throw new Error('Media storage is locked. Stop the media server before taking a backup.');
  });
  try {
    await lock.writeFile(String(process.pid));
    for (const suffix of sqliteSidecars) await hasRegularFile(root, indexName + suffix);
    await mkdir(target, { mode: 0o700 });
    try {
      const targetIndex = path.join(target, indexName);
      const { entries, interrupted } = await withIndex(root, async db => {
        await backup(db, targetIndex);
        return inventory(root, db, target);
      });
      // SQLite's backup API carries WAL mode across. Make the copied database
      // self-contained before hashing it. The original index stays read-only.
      const copied = new DatabaseSync(targetIndex);
      try {
        if (copied.prepare('PRAGMA journal_mode = DELETE').get().journal_mode !== 'delete') {
          throw new Error('Could not finish the standalone backup index.');
        }
      } finally {
        copied.close();
      }
      await chmod(targetIndex, 0o600);
      const index = await open(targetIndex, 'r+');
      try {
        await index.sync();
      } finally {
        await index.close();
      }
      const manifest = {
        version: 1,
        createdAt: new Date().toISOString(),
        interrupted,
        entries: [await fingerprint(target, indexName), ...entries],
      };
      const result = await checkSnapshot(target, manifest);
      const pending = path.join(target, '.manifest.pending');
      await writeFile(pending, JSON.stringify(manifest, null, 2) + '\n', {
        flag: 'wx', mode: 0o600, flush: true,
      });
      await rename(pending, path.join(target, manifestName));
      return result;
    } catch (error) {
      // mkdir succeeded exclusively, so this invocation owns this directory.
      await rm(target, { recursive: true, force: true });
      throw error;
    }
  } finally {
    await lock.close();
    await rm(lockPath, { force: true });
  }
}
