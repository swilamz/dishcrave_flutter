import {parseArgs} from 'node:util';
import {getApp,deleteApp} from 'firebase-admin/app';
import {FieldValue} from 'firebase-admin/firestore';
import {firebaseServices} from '../src/media/firebase.js';
import {assertAccountActive} from '../src/media/account_closure.js';
import {reportHandles} from './report-handles.js';

export function options(args, expected) {
  const {values:v,tokens}=parseArgs({args,tokens:true,options:{
    project:{type:'string'},apply:{type:'boolean'},'mark-ready':{type:'boolean'},'confirm-project':{type:'string'},
  }});
  if (!v.project || v.project!==expected || tokens.length!==Object.keys(v).length ||
      (v['mark-ready'] ? v.apply || v['confirm-project']!==v.project : v['confirm-project']!==undefined)) {
    throw Error('Check project and confirmation flags / تحقق من المشروع وخيارات التأكيد');
  }
  return {project:v.project,mode:v.apply?'apply':v['mark-ready']?'ready':'preview'};
}

function requireClean(report, complete=false) {
  if (report.invalid.length || report.duplicates.length || report.conflicts.length ||
      (complete && report.missingClaims.length)) {
    throw Error('Resolve the audit findings first / عالج نتائج المراجعة أولاً');
  }
}

export async function migrate(db, args, expected) {
  const {project,mode}=options(args,expected);
  if(db.projectId!==project)throw Error('Wrong database / قاعدة بيانات غير مطابقة');
  const config=db.doc('profileConfig/handles');
  if(mode==='ready'){
    // Re-read projected catalogs in the same transaction as the gate.
    return db.runTransaction(async tx=>{
      const report=await reportHandles(db,new Map(),tx);
      requireClean(report,true);
      if((await tx.get(config)).get('ready')!==true) tx.set(config,{ready:true},{merge:true});
      return {project,mode,report};
    });
  }
  const groups=new Map();
  const report=await reportHandles(db,groups);
  if(mode==='preview')return {project,mode,report,ready:(await config.get()).get('ready')===true};
  requireClean(report);
  let created=0;
  for(const handle of report.missingClaims){
    const [uid]=groups.get(handle);
    created+=await db.runTransaction(async tx=>{
      const [gate,user,claim]=await tx.getAll(config,db.doc('users/'+uid),db.doc('handles/'+handle));
      await assertAccountActive(db,uid,tx);
      if(gate.get('ready')===true || user.get('profileComplete')!==true || user.get('accountKind')==='business' ||
         user.get('handle')?.toLowerCase()!==handle || (claim.exists && claim.get('uid')!==uid)){
        throw Error('Registration open or audit stale / التسجيل متاح أو تغيرت بيانات المراجعة');
      }
      if(claim.exists)return 0;
      tx.create(claim.ref,{uid,createdAt:FieldValue.serverTimestamp()});
      return 1;
    });
  }
  return {project,mode,created};
}

if(import.meta.main){
  const args=process.argv.slice(2),expected=process.env.FIREBASE_PROJECT_ID;
  options(args,expected);
  const services=await firebaseServices();
  try{console.log(JSON.stringify(await migrate(services.social.db,args,expected),null,2));}
  finally{await deleteApp(getApp('local-media'));}
}
