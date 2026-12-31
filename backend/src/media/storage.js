import { createHash } from 'node:crypto';
import { existsSync, mkdirSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { mkdir, chmod, statfs, rm, readdir, stat, open, readFile } from 'node:fs/promises';
import path from 'node:path';
import { MediaError } from './config.js';

export function ensureMediaDimensions(db) {
  const columns = db.prepare('PRAGMA table_info(media)').all();
  for (const key of ['width', 'height', 'durationMs']) {
    if (!columns.some(column => column.name === key)) db.exec(`ALTER TABLE media ADD COLUMN ${key} INTEGER`);
  }
}

export async function openStorage(config) {
  await mkdir(config.root, { recursive: true, mode: 0o700 });
  await chmod(config.root, 0o700);
  const lock = path.join(config.root, '.server.lock');
  try {
    const pid = Number(await readFile(lock, 'utf8'));
    try { process.kill(pid, 0); throw new MediaError(503, 'Media storage is already in use'); }
    catch (e) { if (e.code !== 'ESRCH') throw e; }
    await rm(lock);
  } catch (e) { if (e.code !== 'ENOENT') throw e; }
  const handle = await open(lock, 'wx', 0o600);
  await handle.writeFile(String(process.pid)); await handle.close();
  for (const dir of ['posts', 'temporary', 'logs']) await mkdir(path.join(config.root, dir), { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(path.join(config.root, 'index.sqlite'));
  db.exec(`PRAGMA journal_mode=WAL; PRAGMA synchronous=FULL; PRAGMA secure_delete=ON;
    CREATE TABLE IF NOT EXISTS media (
      id TEXT PRIMARY KEY, uid TEXT NOT NULL, post TEXT NOT NULL, slot INTEGER NOT NULL,
      state TEXT NOT NULL, type TEXT, mime TEXT, digest TEXT, bytes INTEGER,
      created INTEGER NOT NULL, UNIQUE(uid,post,slot));
    CREATE INDEX IF NOT EXISTS media_uid_id ON media(uid,id);`);
  ensureMediaDimensions(db);
  const get = id => db.prepare('SELECT * FROM media WHERE id=?').get(id);
  const forPost = (uid, post) => db.prepare('SELECT * FROM media WHERE uid=? AND post=? ORDER BY slot').all(uid, post);
  const file = (id, thumb = false) => {
    const [first, second] = mediaFilePaths(id, thumb, get(id));
    const legacy = path.join(config.root, first);
    if (!second || existsSync(legacy)) return legacy;
    const target = path.join(config.root, second);
    mkdirSync(path.dirname(target), { recursive: true, mode: 0o700 });
    return target;
  };
  async function remove(row) {
    const current = get(row.id);
    for (const thumb of [false, true]) {
      for (const target of mediaFilePaths(row.id, thumb, current)) {
        await rm(path.join(config.root, target), { force: true });
      }
    }
    db.prepare('DELETE FROM media WHERE id=?').run(row.id);
  }
  async function stats() {
    const space = await statfs(config.root);
    const stored = db.prepare('SELECT COALESCE(SUM(bytes),0) AS bytes, COUNT(*) AS count FROM media').get();
    return { freeBytes: space.bavail * space.bsize, indexedBytes: stored.bytes, files: stored.count };
  }
  async function capacity() {
    if ((await stats()).freeBytes < config.minFree + config.videoBytes * config.concurrency * 2) {
      throw new MediaError(507, 'Server storage is low. Try again later. / مساحة التخزين على الخادم منخفضة. حاول لاحقًا.');
    }
  }
  // Claim each expired row immediately before removing files. Publication
  // pins its rows synchronously; a stale cleanup scan must not delete them.
  let cleaning = false;
  async function cleanup(now = Date.now()) {
    if (cleaning) return;
    cleaning = true;
    try {
      const cutoff = now - config.retention;
      const candidates = db.prepare("SELECT * FROM media WHERE state='expiring' OR (state IN ('uploading','ready') AND created<?)").all(cutoff);
      const claim = db.prepare("UPDATE media SET state='expiring' WHERE id=? AND (state='expiring' OR (state IN ('uploading','ready') AND created<?))");
      for (const row of candidates) {
        if (claim.run(row.id, cutoff).changes) await remove(row);
      }
      for (const name of await readdir(path.join(config.root, 'temporary'))) {
        const target = path.join(config.root, 'temporary', name);
        const info = await stat(target).catch(error => {
          if (error.code !== 'ENOENT') throw error;
          return null;
        });
        if (info && info.mtimeMs < cutoff) await rm(target, { force: true });
      }
    } finally { cleaning = false; }
  }
  // A lock guarantees no other server is processing these after a restart.
  for (const row of db.prepare("SELECT * FROM media WHERE state IN ('uploading','expiring')").all()) await remove(row);
  return { db, get, forPost, file, remove, stats, capacity, cleanup,
    async close() { db.close(); await rm(lock, { force: true }); } };
}

export function mediaFilePaths(id, thumb, row) {
  const filename = `${id}${thumb ? '.thumb.jpg' : '.media'}`;
  const legacy = path.join('posts', filename);
  if (!row?.post.startsWith('avatar-')) return [legacy];
  // Match the server's legacy-first lookup without creating directories.
  const owner = createHash('sha256').update(row.uid).digest('hex');
  return [legacy, path.join('avatars', owner, filename)];
}
