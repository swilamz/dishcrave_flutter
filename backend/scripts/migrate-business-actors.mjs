import 'dotenv/config';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';
import { getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { firebaseServices } from '../src/media/firebase.js';
import { migrateBusinessActors } from '../src/media/business_actor_migration.js';

const [manifestFile,mode]=process.argv.slice(2);
if(!manifestFile||(mode!==undefined&&mode!=='--apply')||process.argv.length>4) {
  throw new Error('Usage: node scripts/migrate-business-actors.mjs <reviewed-manifest.json> [--apply]');
}
const manifest=JSON.parse(await readFile(manifestFile,'utf8'));
await firebaseServices();
const db=getFirestore(getApp('local-media'));
const backup=mode==='--apply'?async records=>{
  const folder=join(homedir(),'DishcraveMedia','backups');
  await mkdir(folder,{recursive:true,mode:0o700});
  const file=join(folder,`business-actor-migration-${randomUUID()}.json`);
  await writeFile(file,JSON.stringify(records,null,2),{mode:0o600,flag:'wx'});
  console.log(`Saved private backup to ${file}`);
}:null;
try {
  const result=await migrateBusinessActors(db,manifest,{backup});
  console.log(JSON.stringify({mode:backup?'apply':'dry-run',...result}));
} finally {
  await db.terminate();
}
