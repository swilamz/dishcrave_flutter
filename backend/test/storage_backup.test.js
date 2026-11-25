import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import {
  cp, lstat, mkdtemp, readFile, readdir, rm, symlink, writeFile,
} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import test from 'node:test';
import { createMediaApp } from '../src/media/app.js';
import { config as loadConfig, MediaError } from '../src/media/config.js';
import { openStorage, mediaFilePaths } from '../src/media/storage.js';
import { createMediaBackup, verifyMediaBackup } from '../src/media/storage_backup.js';

const rows = [
  { id: 'published-video', uid: 'alice', post: 'post-testing', state: 'published', type: 'video' },
  { id: 'current-avatar', uid: 'alice', post: 'avatar-current', state: 'avatar', type: 'image' },
  { id: 'legacy-avatar', uid: 'bob', post: 'avatar-legacy', state: 'avatar', type: 'image' },
  { id: 'menu-source-photo', uid: 'alice', post: 'menuscan-one', state: 'menu-source', type: 'image' },
  { id: 'pending-post', uid: 'bob', post: 'pending-story', state: 'publishing', type: 'image' },
  { id: 'unfinished-file', uid: 'alice', post: 'unfinished-story', state: 'uploading', type: 'image' },
];
const mediaContent = '0123456789';
const thumbnailContent = 'jpeg thumbnail';
const mediaSize = mediaContent.length + thumbnailContent.length;

async function fixture(t) {
  const tmp = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-backup-test-'));
  t.after(() => rm(tmp, { recursive: true, force: true }));
  const source = path.join(tmp, 'live');
  const target = path.join(tmp, 'backup');
  const config = loadConfig({ MEDIA_STORAGE_ROOT: source });
  const storage = await openStorage(config);
  try {
    createMediaApp({ config, storage, services: {} });
    const insert = storage.db.prepare(`INSERT INTO media
      (id, uid, post, slot, state, type, mime, digest, bytes, created)
      VALUES (?,?,?,0,?,?,?,?,?,?)`);
    for (const row of rows) {
      insert.run(
        row.id, row.uid, row.post, row.state, row.type,
        row.type === 'video' ? 'video/mp4' : 'image/jpeg',
        'original-upload-digest',
        row.state === 'uploading' ? null : mediaSize,
        Date.now(),
      );
      for (const thumb of [false, true]) {
        const targetFile = row.id === 'legacy-avatar'
          ? path.join(source, mediaFilePaths(row.id, thumb, row)[0])
          : storage.file(row.id, thumb);
        await writeFile(targetFile, thumb ? thumbnailContent : mediaContent);
      }
    }
    storage.db.prepare('INSERT INTO menu_scan_sources VALUES (?,?)')
      .run('menu-source-photo', 'restaurant-test');
    await writeFile(path.join(source, 'temporary', 'private-draft'), 'temporary');
    await writeFile(path.join(source, 'logs', 'private.log'), 'logs');
    await writeFile(path.join(source, 'unrelated.json'), '{}');
  } finally {
    await storage.close();
  }
  return { tmp, source, target, config };
}

test('offline backup preserves media paths, index, private menu bindings and permissions', async t => {
  const { tmp, source, target, config } = await fixture(t);
  const result = { mediaRecords: 5, interrupted: 1, mediaBytes: 5 * mediaSize };
  assert.deepEqual(await createMediaBackup(source, target), result);
  assert.deepEqual(await verifyMediaBackup(target), result);
  assert.deepEqual((await readdir(target)).sort(), [
    'avatars', 'index.sqlite', 'manifest.json', 'posts',
  ]);
  assert.equal((await lstat(target)).mode & 0o777, 0o700);
  for (const file of ['index.sqlite', 'manifest.json', 'posts/published-video.media']) {
    assert.equal((await lstat(path.join(target, file))).mode & 0o777, 0o600);
  }
  assert.equal(await readFile(path.join(source, 'posts/unfinished-file.media'), 'utf8'), mediaContent);

  const restored = path.join(tmp, 'restored');
  await cp(target, restored, { recursive: true, errorOnExist: true, force: false });
  assert.deepEqual(await verifyMediaBackup(restored), result);
  const restoredConfig = { ...config, root: restored };
  const storage = await openStorage(restoredConfig);
  t.after(() => storage.close());
  assert.equal(storage.get('published-video').uid, 'alice');
  assert.equal(storage.get('pending-post').state, 'publishing');
  assert.equal(storage.get('unfinished-file'), undefined);
  assert.equal(storage.db.prepare('SELECT rid FROM menu_scan_sources').get().rid, 'restaurant-test');
  assert.equal(await readFile(storage.file('legacy-avatar'), 'utf8'), mediaContent);
  assert.equal(await readFile(storage.file('current-avatar', true), 'utf8'), thumbnailContent);

  const app = createMediaApp({
    config: restoredConfig,
    storage,
    services: {
      verify: async token => {
        if (token !== 'reader') throw new MediaError(401, 'Sign in.');
        return { uid: token };
      },
      getPost: async id => id === 'post-testing' ? {
        authorUid: 'alice', media: [{ mediaId: 'published-video' }],
      } : null,
      getAvatar: async () => 'current-avatar',
    },
  });
  const server = app.listen(0, '127.0.0.1');
  await new Promise(resolve => server.once('listening', resolve));
  t.after(() => new Promise(resolve => server.close(resolve)));
  const media = `http://127.0.0.1:${server.address().port}/v1/media`;
  assert.equal((await fetch(`${media}/published-video`)).status, 401);
  const headers = { Authorization: 'Bearer reader' };
  const range = await fetch(`${media}/published-video`, {
    headers: { ...headers, Range: 'bytes=3-6' },
  });
  assert.equal(range.status, 206);
  assert.equal(await range.text(), '3456');
  const avatar = await fetch(`${media}/current-avatar/thumbnail`, { headers });
  assert.equal(await avatar.text(), thumbnailContent);
  assert.equal((await fetch(`${media}/pending-post`, { headers })).status, 404);
});

test('backup includes committed changes from an uncheckpointed SQLite WAL', async t => {
  const { source, target } = await fixture(t);
  execFileSync(process.execPath, ['--input-type=module', '-e', `
    import { DatabaseSync } from 'node:sqlite';
    const db = new DatabaseSync(process.argv[1]);
    db.exec('PRAGMA wal_autocheckpoint=0');
    db.prepare("UPDATE media SET state='published' WHERE id='pending-post'").run();
    process.exit(0);
  `, path.join(source, 'index.sqlite')]);
  assert.ok((await lstat(path.join(source, 'index.sqlite-wal'))).size > 0);
  await createMediaBackup(source, target);
  const db = new DatabaseSync(path.join(target, 'index.sqlite'), { readOnly: true });
  try {
    assert.equal(db.prepare("SELECT state FROM media WHERE id='pending-post'").get().state, 'published');
  } finally {
    db.close();
  }
  await verifyMediaBackup(target);
});

test('backup refuses an active writer, a nested destination and an existing directory', async t => {
  const { source, target, config } = await fixture(t);
  await assert.rejects(createMediaBackup(source, path.join(source, 'inside')), /outside/);
  const storage = await openStorage(config);
  try {
    await assert.rejects(createMediaBackup(source, target), /locked/);
    assert.equal(await readFile(path.join(source, '.server.lock'), 'utf8'), String(process.pid));
  } finally {
    await storage.close();
  }
  await createMediaBackup(source, target);
  await assert.rejects(createMediaBackup(source, target), { code: 'EEXIST' });
  await verifyMediaBackup(target);
});

test('backup fails closed on a missing, mismatched or symlinked attachment', async t => {
  const { tmp, source, target } = await fixture(t);
  const thumb = path.join(source, 'posts', 'published-video.thumb.jpg');
  await rm(thumb);
  await assert.rejects(createMediaBackup(source, target), /missing or empty/);
  await assert.rejects(lstat(target), { code: 'ENOENT' });
  await writeFile(thumb, 'wrong length');
  await assert.rejects(createMediaBackup(source, target), /size/);
  await rm(thumb);
  const external = path.join(tmp, 'private.txt');
  await writeFile(external, thumbnailContent);
  await symlink(external, thumb);
  await assert.rejects(createMediaBackup(source, target), /symlink/);
  await assert.rejects(lstat(target), { code: 'ENOENT' });
  assert.equal(await readFile(external, 'utf8'), thumbnailContent);
});

test('verification detects incomplete backups, unlisted SQLite sidecars and equal-size corruption', async t => {
  const { source, target } = await fixture(t);
  await createMediaBackup(source, target);
  const wal = path.join(target, 'index.sqlite-wal');
  await writeFile(wal, 'unexpected');
  await assert.rejects(verifyMediaBackup(target), /sidecar/);
  await rm(wal);
  const video = path.join(target, 'posts', 'published-video.media');
  await writeFile(video, 'abcdefghij');
  await assert.rejects(verifyMediaBackup(target), /checksum/);
  await rm(path.join(target, 'manifest.json'));
  await assert.rejects(verifyMediaBackup(target), /manifest is missing/);
});
