import { copyFile, open, rename, rm } from 'node:fs/promises';
import path from 'node:path';
import { isApprovedRestaurant } from './business_identity.js';
import { moderationArchive } from './moderation_state.js';
import { mediaFilePaths } from './storage.js';

const mediaPageSize = 16;
const businessOwnerPrefix = '@retained-business:';

export const isRetainedBusinessMedia = media => media.uid.startsWith(businessOwnerPrefix);

export function postReferencesMedia(post, id) {
  return post?.media?.some(attachment => attachment.mediaId === id) === true;
}

async function isRestaurantAsset(db, id) {
  const fields = ['logoId', 'coverId', 'menuIds', 'photoIds'];
  const matches = await Promise.all(fields.map(field => db.collection('restaurants')
    .where(field, field.endsWith('Ids') ? 'array-contains' : '==', id).limit(1).get()));
  return matches.some(snapshot => !snapshot.empty);
}

async function moveRetainedAvatar(storage, root, row) {
  // Older servers put avatars in the generic media directory. The server
  // already prefers that location, including during an interrupted relocation.
  for (const thumb of [false, true]) {
    const [generic, personal] = mediaFilePaths(row.id, thumb, row);
    if (!personal) continue;
    const from = path.join(root, personal);
    const to = path.join(root, generic);
    const temporary = path.join(root, 'temporary', `closure-${path.basename(generic)}`);
    if (storage.file(row.id, thumb) !== to) {
      await copyFile(from, temporary);
      const fd = await open(temporary, 'r');
      try { await fd.sync(); } finally { await fd.close(); }
      await rename(temporary, to);
    }
    await rm(from, { force: true });
    await rm(temporary, { force: true });
  }
}

export function accountClosureMediaStep(db, storage, root) {
  const index = storage.db;
  const owned = index.prepare('SELECT * FROM media WHERE uid = ? ORDER BY id LIMIT ?');
  const sources = index.prepare('SELECT rid FROM menu_scan_sources WHERE media_id = ?');
  const detachSource = index.prepare('DELETE FROM menu_scan_sources WHERE media_id = ? AND rid = ?');
  const adopt = index.prepare('UPDATE media SET uid = ?, state = ? WHERE id = ? AND uid = ?');

  async function cleanMedia(row) {
    let retainedState;
    if (['published', 'publishing'].includes(row.state)) {
      const post = db.doc(`posts/${row.post}`);
      const [live, held] = await db.getAll(post, moderationArchive(db, post));
      const binding = [live.data(), held.get('data')].find(data => postReferencesMedia(data, row.id));
      if (binding) {
        if (!binding.authorRestaurantId || binding.authorUid === row.uid) {
          // A remaining personal reference or private author identity means
          // the prerequisite content cleanup has not been verified.
          throw new Error('The media still has a personal publication reference.');
        }
        retainedState = 'published';
      }
    }
    if (!retainedState && ['business', 'avatar', 'ready'].includes(row.state) && await isRestaurantAsset(db, row.id)) {
      retainedState = 'business';
    }
    if (row.state === 'menu-source') {
      for (const { rid } of sources.all(row.id)) {
        const restaurant = (await db.doc(`restaurants/${rid}`).get()).data();
        if (isApprovedRestaurant(restaurant) || restaurant?.menuItems?.some(item => item.sourceMediaId === row.id)) {
          retainedState = 'menu-source';
        } else {
          detachSource.run(row.id, rid);
        }
      }
    }
    if (retainedState) {
      if (row.post.startsWith('avatar-')) await moveRetainedAvatar(storage, root, row);
      adopt.run(`${businessOwnerPrefix}${row.id}`, retainedState, row.id, row.uid);
    } else {
      await storage.remove(row);
    }
  }

  return async function closeMedia(uid) {
    const rows = owned.all(uid, mediaPageSize);
    for (const row of rows) await cleanMedia(row);
    if (rows.length === mediaPageSize) return false;
    const deleted = index.prepare(`DELETE FROM menu_scans WHERE id IN (
      SELECT id FROM menu_scans WHERE uid = ? ORDER BY id LIMIT ?
    )`).run(uid, mediaPageSize);
    if (deleted.changes === mediaPageSize) return false;
    // Drop old SQLite WAL pages containing the removed ownership or scan rows.
    const checkpoint = index.prepare('PRAGMA wal_checkpoint(TRUNCATE)').get();
    if (checkpoint.busy) throw new Error('The media index checkpoint must be retried.');
    return true;
  };
}
