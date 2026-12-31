import { DatabaseSync } from 'node:sqlite';
import { existsSync } from 'node:fs';
import { isAbsolute, join } from 'node:path';
import { parseArgs } from 'node:util';
import { deleteApp, getApp } from 'firebase-admin/app';
import { firebaseServices } from '../src/media/firebase.js';
import { validId } from '../src/media/config.js';
import { ensureMediaDimensions, mediaFilePaths } from '../src/media/storage.js';
import { storedDimensions } from '../src/media/processing.js';
import { assertContentWritable } from '../src/media/moderation_state.js';
import { assertAccountActive } from '../src/media/account_closure.js';

function missingMetadata(record, measured) {
  const patch = {};
  if (!(record.width > 0 && record.height > 0)) {
    patch.width = measured.width;
    patch.height = measured.height;
  }
  if (measured.durationMs && !(record.durationMs > 0)) patch.durationMs = measured.durationMs;
  return patch;
}

export async function backfill(root, db, apply = false) {
  const index = join(root, 'index.sqlite');
  if (!isAbsolute(root) || !existsSync(index) || existsSync(join(root, '.server.lock'))) {
    throw new Error('Use an offline media root / استخدم مجلد وسائط متوقف عن العمل');
  }
  const disk = new DatabaseSync(index, {readOnly: !apply});
  const report = { apply, posts: 0, attachments: 0, sqlite: 0, skipped: 0, errors: 0 };
  try {
    if (apply) ensureMediaDimensions(disk);
    const groups = disk.prepare("SELECT DISTINCT post FROM media WHERE state='published' ORDER BY post").all();
    const query = disk.prepare("SELECT * FROM media WHERE state='published' AND post=?");
    for (const {post} of groups) {
      try {
        if (!validId(post)) { report.skipped++; continue; }
        const rows = query.all(post);
        const sizes = new Map();
        for (const row of rows) {
          if (!validId(row.id) || !['image','video'].includes(row.type)) continue;
          const [file] = mediaFilePaths(row.id, false, row);
          sizes.set(row.id, await storedDimensions(join(root,file),row.type));
        }
        const result = await db.runTransaction(async tx => {
          const ref = db.collection('posts').doc(post);
          const data = (await tx.get(ref)).data();
          if (!Array.isArray(data?.media)) return null;
          await assertContentWritable(db, tx, ref);
          await assertAccountActive(db, data.authorUid, tx);
          const matched = [];
          let changed = 0;
          const media = data.media.map(item => {
            const row = rows.find(r => r.id === item.mediaId && r.uid === data.authorUid && r.type === item.mediaType);
            const size = sizes.get(item.mediaId);
            if (!row || !size || (item.storageProvider && item.storageProvider !== 'local') ||
                (item.mediaKey && item.mediaKey !== row.id)) return item;
            matched.push(row);
            const patch = missingMetadata(item, size);
            if (!Object.keys(patch).length) return item;
            changed++;
            return {...item, ...patch};
          });
          if (apply && changed) tx.update(ref, {media});
          return {matched, changed};
        }, {readOnly: !apply});
        if (!result?.matched.length) { report.skipped++; continue; }
        if (result.changed) report.posts++;
        report.attachments += result.changed;
        for (const row of result.matched) {
          const patch = missingMetadata(row, sizes.get(row.id));
          if (!Object.keys(patch).length) continue;
          if (apply) disk.prepare("UPDATE media SET width=?, height=?, durationMs=? WHERE id=? AND state='published'")
            .run(patch.width ?? row.width, patch.height ?? row.height, patch.durationMs ?? row.durationMs ?? null, row.id);
          report.sqlite++;
        }
      } catch (error) {
        if (['content_deleted','content_moderated','account_closing'].includes(error.errorCode)) report.skipped++;
        else report.errors++;
      }
    }
    return report;
  } finally { disk.close(); }
}

if (import.meta.main) {
  const {values} = parseArgs({options:{root:{type:'string'}, project:{type:'string'}, apply:{type:'boolean'}}});
  if (!values.root || !values.project || values.project !== process.env.FIREBASE_PROJECT_ID) {
    throw new Error('Check --root, --project and FIREBASE_PROJECT_ID / تحقق من المجلد ومعرّف المشروع');
  }
  const services = await firebaseServices();
  try {
    const report = await backfill(values.root, services.social.db, values.apply);
    console.log(JSON.stringify(report));
    if (report.errors) process.exitCode = 1;
  } finally { await deleteApp(getApp('local-media')); }
}
