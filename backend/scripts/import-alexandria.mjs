import 'dotenv/config';
import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {homedir} from 'node:os';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {initializeApp,cert,applicationDefault,deleteApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore,FieldValue} from 'firebase-admin/firestore';
import {validateRestaurantManifest,importPlan,manifestHash,restaurantImportData} from '../src/media/restaurant_import.js';
const base=resolve(dirname(fileURLToPath(import.meta.url)),'../..');
const manifest=validateRestaurantManifest(JSON.parse(await readFile(resolve(base,'data/alexandria_restaurants.json'),'utf8')));
const apply=process.argv.includes('--apply');
if(process.env.FIRESTORE_EMULATOR_HOST)throw new Error('Live importer refuses emulator configuration. Unit tests use the pure planner.');
if(process.env.FIREBASE_PROJECT_ID&&process.env.FIREBASE_PROJECT_ID!=='dishcrave-app')throw new Error('Project mismatch.');
const credential=process.env.FIREBASE_SERVICE_ACCOUNT_PATH?cert(JSON.parse(await readFile(process.env.FIREBASE_SERVICE_ACCOUNT_PATH,'utf8'))):applicationDefault();
const app=initializeApp({credential,projectId:'dishcrave-app'},'alexandria-import');
try {
 const db=getFirestore(app),hash=manifestHash(manifest);
 const snapshot=await db.collection('restaurants').get(),existing=snapshot.docs.map(d=>({id:d.id,...d.data()}));
 const plan=importPlan(manifest,existing);
 console.log(JSON.stringify({mode:apply?'apply':'dry-run',project:'dishcrave-app',manifestHash:hash,existingRestaurants:existing.length,plan},null,2));
 if(apply){
  const uids=(process.env.BUSINESS_ADMIN_UIDS||'').split(',').map(v=>v.trim()).filter(Boolean);
  let operator;
  for(const uid of uids){const user=await getAuth(app).getUser(uid);if(user.customClaims?.admin===true&&!user.disabled){operator=user.uid;break;}}
  if(!operator)throw new Error('Apply requires a configured BUSINESS_ADMIN_UIDS account with a trusted Firebase admin claim.');
  const backupDir=resolve(homedir(),'DishcraveMedia/backups');await mkdir(backupDir,{recursive:true,mode:0o700});
  const backup=resolve(backupDir,`restaurants-before-alexandria-${Date.now()}.json`);
  await writeFile(backup,JSON.stringify({createdAt:new Date().toISOString(),project:'dishcrave-app',restaurants:existing},null,2),{mode:0o600,flag:'wx'});
  const result=await db.runTransaction(async tx=>{
   const audit=db.doc(`restaurantImportAudit/${hash}`),prior=await tx.get(audit);
   if(prior.exists)return {created:0,preserved:plan.length,alreadyApplied:true};
   const current=await tx.get(db.collection('restaurants'));
   const freshPlan=importPlan(manifest,current.docs.map(d=>({id:d.id,...d.data()})));
   for(const p of freshPlan.filter(p=>p.action==='create')){
    const row=manifest.restaurants.find(r=>r.id===p.id);
    tx.create(db.doc(`restaurants/${row.id}`),{...restaurantImportData(row,hash),createdAt:FieldValue.serverTimestamp(),updatedAt:FieldValue.serverTimestamp()});
   }
   const created=freshPlan.filter(p=>p.action==='create').length;
   tx.create(audit,{hash,operatorUid:operator,created,preserved:freshPlan.length-created,plan:freshPlan,createdAt:FieldValue.serverTimestamp()});
   return {created,preserved:freshPlan.length-created};
  });
  console.log(JSON.stringify({result,backup,verifiedRestaurantCount:(await db.collection('restaurants').count().get()).data().count},null,2));
 }
}finally{await deleteApp(app);}
