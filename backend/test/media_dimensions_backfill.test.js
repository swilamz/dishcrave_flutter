import test from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { mkdtemp, mkdir, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import sharp from 'sharp';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { moderationArchive } from '../src/media/moderation_state.js';
import { backfill } from '../scripts/backfill-media-dimensions.mjs';

test('offline backfill previews without schema writes, respects moderation and ownership, and reruns safely', async t => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  const app = initializeApp({projectId:'demo-dishcrave-dimensions'});
  const db = getFirestore(app);
  const root = await mkdtemp(join(tmpdir(),'media-backfill-'));
  t.after(async () => {await deleteApp(app); await rm(root,{recursive:true,force:true});});
  await mkdir(join(root,'posts'));
  const file = join(root,'index.sqlite');
  let disk = new DatabaseSync(file);
  disk.exec('CREATE TABLE media(id TEXT PRIMARY KEY, post TEXT, uid TEXT, type TEXT, state TEXT)');
  for (const suffix of ['normal','held','foreign']) {
    const post = 'example-'+suffix, id = 'picture-'+suffix;
    disk.prepare('INSERT INTO media VALUES(?,?,?,?,?)').run(id,post,'alice','image','published');
    await sharp({create:{width:100,height:125,channels:3,background:'blue'}}).jpeg().toFile(join(root,'posts',id+'.media'));
    const ref = db.doc('posts/'+post);
    await ref.set({authorUid:suffix==='foreign'?'bob':'alice', caption:'keep', media:[{mediaId:id,mediaType:'image',displayOrder:0}]});
    if (suffix==='held') await moderationArchive(db,ref).set({held:true});
  }
  disk.close();
  const preview = await backfill(root,db);
  assert.deepEqual(preview,{apply:false,posts:1,attachments:1,sqlite:1,skipped:2,errors:0});
  disk = new DatabaseSync(file);
  assert.equal(disk.prepare('PRAGMA table_info(media)').all().length,5);
  disk.close();
  const read = async suffix => (await db.doc('posts/example-'+suffix).get()).data();
  assert.equal((await read('normal')).media[0].width,undefined);
  assert.deepEqual(await backfill(root,db,true),{...preview,apply:true});
  assert.deepEqual(await read('normal'),{authorUid:'alice',caption:'keep',media:[{mediaId:'picture-normal',mediaType:'image',displayOrder:0,width:100,height:125}]});
  for (const suffix of ['held','foreign']) assert.equal((await read(suffix)).media[0].width,undefined);
  assert.deepEqual(await backfill(root,db,true),{...preview,apply:true,posts:0,attachments:0,sqlite:0});
});
