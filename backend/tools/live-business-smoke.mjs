// Opt-in production integration check with explicitly disposable QA entities.
// Uses existing administrator authorization, never sends email, and removes all
// QA records, images and identities. No real business is approved or altered.
import 'dotenv/config';
import {readFile,rm} from 'node:fs/promises';
import path from 'node:path';
import {DatabaseSync} from 'node:sqlite';
import sharp from 'sharp';
import {getApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {firebaseServices} from '../src/media/firebase.js';
if(process.env.RUN_LIVE_BUSINESS_TEST!=='1')throw new Error('Explicit RUN_LIVE_BUSINESS_TEST=1 required');
if(process.env.RESEND_API_KEY)throw new Error('Do not run disposable QA while email delivery is configured');
const services=await firebaseServices(),db=services.social.db,auth=getAuth(getApp('local-media'));
const uid=`qa-business-${Date.now()}`,images=[];
const plist=await readFile('../ios/Runner/GoogleService-Info.plist','utf8'),apiKey=plist.match(/<key>API_KEY<\/key>\s*<string>([^<]+)<\/string>/)[1];
async function token(id){const custom=await auth.createCustomToken(id),r=await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=${apiKey}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:custom,returnSecureToken:true})});const data=await r.json();if(!data.idToken)throw new Error('QA sign-in failed');return data.idToken;}
async function request(token,url,body,method='POST'){const response=await fetch(`http://127.0.0.1:8080${url}`,{method,headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify(body)});return {status:response.status,data:await response.json()};}
try{
 await auth.createUser({uid,displayName:'Disposable business QA'});
 await db.doc(`users/${uid}`).set({displayName:'Disposable business QA',handle:uid,accountKind:'business'});
 const owner=await token(uid);
 const draft=await request(owner,'/v1/business/application',{submit:false,data:{name:'Temporary QA'}});if(draft.status!==200)throw new Error('Draft failed');
 if((await db.doc(`restaurants/${uid}`).get()).exists)throw new Error('Incomplete draft leaked into discovery');
 const photo=await sharp({create:{width:32,height:32,channels:3,background:'#055052'}}).png().toBuffer();
 for(const slot of ['logo','cover']){
   const response=await fetch(`http://127.0.0.1:8080/v1/media/upload?postId=business-${uid}-${slot}&slot=0`,{method:'POST',headers:{Authorization:`Bearer ${owner}`,'Content-Type':'application/octet-stream'},body:photo});const media=await response.json();if(!response.ok)throw new Error('Branding upload failed');images.push(media.mediaId);
 }
 const data={name:'Disposable QA Restaurant',category:'Cafe',description:'Temporary integration test restaurant, removed after verification.',email:'qa@example.invalid',phone:'0000000000',applicant:'Disposable QA Owner',address:'Temporary QA address in Cairo',location:'Cairo',evidence:'Disposable integration test evidence. This is not a real business.',logoId:images[0],coverId:images[1],menuIds:[],hours:'QA only'};
 const application=await request(owner,'/v1/business/application',{submit:true,data});if(application.status!==200)throw new Error('Submission failed');
 const pending=(await db.doc(`restaurants/${uid}`).get()).data();if(pending.verificationStatus!=='pending'||pending.logoId!==images[0])throw new Error('Pending restaurant did not persist');
 const queue=await db.collection('businessEmailOutbox').where('applicationId','==',uid).get();if(queue.size!==1||queue.docs[0].data().status!=='queued')throw new Error('Email outbox mismatch');
 const duplicate=await request(owner,'/v1/business/application',{submit:true,data});if(duplicate.status!==409)throw new Error('Duplicate application accepted');
 const ownApproval=await request(owner,`/v1/business/applications/${uid}/decision`,{status:'approved',note:'QA'});if(ownApproval.status!==403)throw new Error('Owner approved themselves');
 const admin=await auth.getUserByEmail('abdoswilam79@gmail.com');if(admin.customClaims?.admin!==true)throw new Error('Authorized administrator missing');
 const decision=await request(await token(admin.uid),`/v1/business/applications/${uid}/decision`,{status:'approved',note:'Disposable integration test; no real restaurant verified.'});if(decision.status!==200)throw new Error('Authorized decision failed');
 if((await db.doc(`restaurants/${uid}`).get()).data().verificationStatus!=='approved')throw new Error('Approval did not persist');
 if((await db.collection(`users/${uid}/notifications`).get()).empty)throw new Error('Owner verification notification missing');
 const image=await fetch(`http://127.0.0.1:8080/v1/media/${images[0]}`,{headers:{Authorization:`Bearer ${owner}`}});if(!image.ok)throw new Error('Stored logo not readable');
 console.log('PASS: live authenticated partial draft, persistent logo/cover upload, pending application, email queue, duplicate rejection, denied self-approval, authorized admin approval and owner notification. No email sent.');
}finally{
 const jobs=await db.collection('businessEmailOutbox').where('applicationId','==',uid).get();for(const job of jobs.docs)await job.ref.delete();
 await db.recursiveDelete(db.doc(`businessApplications/${uid}`));await db.recursiveDelete(db.doc(`restaurants/${uid}`));await db.recursiveDelete(db.doc(`users/${uid}`));await db.doc(`publicProfiles/${uid}`).delete();await auth.deleteUser(uid).catch(()=>{});
 const root=process.env.MEDIA_STORAGE_ROOT||path.join(process.env.HOME,'DishcraveMedia'),index=new DatabaseSync(path.join(root,'index.sqlite'));
 try{for(const id of images){const row=index.prepare('SELECT uid FROM media WHERE id=?').get(id);if(row?.uid!==uid)throw new Error('QA media ownership mismatch');for(const suffix of ['.media','.thumb.jpg'])await rm(path.join(root,'posts',id+suffix),{force:true});index.prepare('DELETE FROM media WHERE id=? AND uid=?').run(id,uid);}}finally{index.close();}
 console.log('Disposable business, approval history, queued email, notifications, account and image files cleaned up.');
}
