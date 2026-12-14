import 'dotenv/config';
import {parseArgs} from 'node:util';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {homedir} from 'node:os';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {initializeApp,cert,applicationDefault,deleteApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore} from 'firebase-admin/firestore';
import {
  validateRestaurantManifest, validateEnrichmentManifest, restaurantImportData, manifestHash,
  reviewImport, canonicalRows, applyImport,
} from '../src/media/restaurant_import.js';

const {values:options}=parseArgs({options:{
  manifest:{type:'string'}, enrichment:{type:'string'}, offline:{type:'boolean'},
  apply:{type:'boolean'}, 'approve-plan':{type:'string'},
}});
if(options.manifest && options.enrichment) throw new Error('Use one manifest or one enrichment proposal at a time.');
if(options.offline && options.apply) throw new Error('Offline execution is read-only.');
if(process.env.FIRESTORE_EMULATOR_HOST || process.env.FIREBASE_AUTH_EMULATOR_HOST) {
  throw new Error('Live importer refuses emulator configuration. Unit tests use isolated fixtures.');
}
if(process.env.FIREBASE_PROJECT_ID && process.env.FIREBASE_PROJECT_ID!=='dishcrave-app') throw new Error('Project mismatch.');
if(options.apply && !/^[0-9a-f]{64}$/.test(options['approve-plan']??'')) {
  throw new Error('Apply requires --approve-plan with an explicitly reviewed live planHash.');
}
const base=resolve(dirname(fileURLToPath(import.meta.url)),'../..');
const original=resolve(base,'data/alexandria_restaurants.json');
const readJson=async path=>JSON.parse(await readFile(path,'utf8'));
const manifest=options.enrichment
  ?validateEnrichmentManifest(await readJson(options.enrichment))
  :validateRestaurantManifest(await readJson(options.manifest??original));

function showPlan(existing) {
  const {hash,plan,planHash}=reviewImport(manifest,existing);
  console.log(JSON.stringify({mode:options.offline?'offline-dry-run':options.apply?'apply':'dry-run',
    project:manifest.project,manifestHash:hash,...(!options.offline?{planHash}:{}),
    existingRestaurants:existing.length,plan},null,2));
  return planHash;
}

if(options.offline) {
  const fixture=validateRestaurantManifest(await readJson(original));
  const hash=manifestHash(fixture);
  showPlan(fixture.restaurants.map(row=>({id:row.id,...restaurantImportData(row,hash)})));
} else {
  const credential=process.env.FIREBASE_SERVICE_ACCOUNT_PATH
    ?cert(await readJson(process.env.FIREBASE_SERVICE_ACCOUNT_PATH)):applicationDefault();
  const app=initializeApp({credential,projectId:'dishcrave-app'},'alexandria-import');
  try {
    const db=getFirestore(app);
    const snapshot=await db.collection('restaurants').get();
    const planHash=showPlan(canonicalRows(snapshot));
    if(options.apply) {
      if(options['approve-plan']!==planHash) throw new Error('Review the updated plan before applying.');
      const uids=(process.env.BUSINESS_ADMIN_UIDS||'').split(',').map(v=>v.trim()).filter(Boolean);
      let operator;
      for(const uid of uids) {
        const user=await getAuth(app).getUser(uid);
        if(user.customClaims?.admin===true&&!user.disabled) { operator=user.uid; break; }
      }
      if(!operator) throw new Error('Apply requires a configured BUSINESS_ADMIN_UIDS account with a trusted Firebase admin claim.');
      const backupDir=resolve(homedir(),'DishcraveMedia/backups');
      await mkdir(backupDir,{recursive:true,mode:0o700});
      const backup=resolve(backupDir,'restaurants-before-alexandria-'+Date.now()+'.json');
      await writeFile(backup,JSON.stringify({createdAt:new Date().toISOString(),project:manifest.project,
        restaurants:snapshot.docs.map(doc=>({...doc.data(),id:doc.id}))},null,2),{mode:0o600,flag:'wx'});
      const result=await applyImport(db,manifest,planHash,operator);
      console.log(JSON.stringify({result,backup,verifiedRestaurantCount:(await db.collection('restaurants').count().get()).data().count},null,2));
    }
  } finally {
    await deleteApp(app);
  }
}
