import test,{before,after,beforeEach} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,getDoc,setDoc,updateDoc} from 'firebase/firestore';
import {initializeApp,deleteApp} from 'firebase-admin/app';
import {getFirestore,Timestamp} from 'firebase-admin/firestore';
import {socialServices} from '../src/media/social.js';
import {deliverBusinessEmails,reconcileEmailDelivery,migrateVerificationEmails,resumeOwnerEmails,eventIdFor,jobIdFor} from '../src/media/verification_emails.js';
import {verificationTemplate,secureUrl} from '../src/media/verification_templates.js';

let env,app,db,api,identities;
const data={name:'Test Cafe',category:'Cafe',description:'A welcoming test cafe',email:'untrusted-form@example.org',phone:'123456789',applicant:'Alice Owner',address:'123 Test Street',location:'Cairo',evidence:'PRIVATE ownership evidence never emailed',logoId:'11111111-1111-4111-8111-111111111111',coverId:'22222222-2222-4222-8222-222222222222',menuIds:[],hours:''};
const settings={RESEND_API_KEY:'sandbox-key',BUSINESS_EMAIL_FROM:'Dishcrave <verify@example.org>',BUSINESS_ADMIN_UIDS:'admin',BUSINESS_ADMIN_NOTIFICATION_EMAIL:'authorized-inbox@example.org',BUSINESS_EMAIL_LOGO_URL:'https://example.org/logo.png',ADMIN_REVIEW_BASE_URL:'https://example.org/admin',BUSINESS_DASHBOARD_URL:'https://example.org/business'};
const resolve=async uid=>identities[uid]||null;
const ok=async()=>({ok:true,status:200,json:async()=>({id:'sandbox-message'})});
const worker=(request=ok,now=Date.now(),config=settings)=>deliverBusinessEmails(db,config,request,resolve,now);
const jobs=async()=> (await db.collection('businessEmailOutbox').get()).docs;
const ownerJob=async()=> (await jobs()).find(j=>j.data().type.endsWith('owner_pending'));
const adminJob=async()=> (await jobs()).find(j=>j.data().type.endsWith('admin_pending'));
before(async()=>{env=await initializeTestEnvironment({projectId:'demo-dishcrave-email',firestore:{rules:await readFile('../firestore.rules','utf8')}});app=initializeApp({projectId:'demo-dishcrave-email'},'email-test');db=getFirestore(app);});
after(async()=>{await env?.cleanup();if(app)await deleteApp(app);});
beforeEach(async()=>{
  await env.clearFirestore();
  identities={alice:{uid:'alice',email:'registered@example.org',emailVerified:true,displayName:'Alice'},admin:{uid:'admin',email:'real-admin@example.org',emailVerified:true,customClaims:{admin:true}}};
  api=socialServices(db,null,{resolveUser:resolve,adminUids:['admin']});
  await db.doc('users/alice').set({displayName:'Alice',accountKind:'business'});
});
test('atomic submission creates independent jobs and Activity; identical requests are idempotent',async()=>{
 await Promise.all([api.application('alice',data,true),api.application('alice',data,true)]);
 assert.equal((await jobs()).length,2);
 assert.equal((await db.collection('users/alice/notifications').get()).size,1);
 assert.equal((await db.collection('users/admin/notifications').get()).size,1);
 assert.equal((await db.doc('users/alice/socialCounters/notifications').get()).data().unread,1);
 await assert.rejects(api.application('alice',{...data,name:'Different'},true));
 assert.equal((await db.doc('businessApplications/alice').get()).data().status,'pending');
});
test('only registered verified owner address is used; admin routing does not grant authorization',async()=>{
 await api.application('alice',data,true);
 const sent=[];await worker(async(url,r)=>{sent.push(JSON.parse(r.body));return ok();});
 assert.equal(sent.length,2);
 assert.ok(sent.some(p=>p.to[0]==='registered@example.org'));
 assert.ok(sent.some(p=>p.to[0]==='authorized-inbox@example.org'));
 assert.ok(sent.every(p=>!p.text.includes(data.evidence) && !p.text.includes(data.email)));
 assert.ok((await jobs()).every(j=>j.data().status==='accepted'));
 await worker(async()=>{throw Error('must not resend accepted');});
});
test('admin failure does not suppress owner confirmation; permanent errors stop',async()=>{
 await api.application('alice',data,true);
 let calls=0;
 await worker(async(_,r)=>{calls++;return JSON.parse(r.body).to[0]==='authorized-inbox@example.org'?{ok:false,status:422,json:async()=>({error:'private provider response'})}:ok();});
 assert.equal(calls,2);
 assert.equal((await adminJob()).data().status,'failed');
 assert.equal((await ownerJob()).data().status,'accepted');
 await worker();assert.equal((await adminJob()).data().attempts,1);
});
test('missing provider config is recorded without making a provider request',async()=>{
 await api.application('alice',data,true);
 assert.equal((await worker(async()=>{throw Error('no outbound call');},Date.now(),{})).configured,false);
 assert.ok((await jobs()).every(j=>j.data().status==='blocked'&&j.data().lastErrorCategory==='configuration_required'&&j.data().attempts===0));
 assert.equal((await db.doc('businessApplications/alice').get()).data().status,'pending');
});
for(const kind of ['unverified','phone-only','disabled','deleted'])test(`owner ${kind} preserves application and blocks unsafe routing`,async()=>{
 if(kind==='unverified')identities.alice.emailVerified=false;
 if(kind==='phone-only')delete identities.alice.email;
 if(kind==='disabled')identities.alice.disabled=true;
 if(kind==='deleted')delete identities.alice;
 await api.application('alice',data,true);await worker();
 assert.equal((await ownerJob()).data().status,'blocked');
 assert.equal((await adminJob()).data().status,'accepted');
 assert.equal((await db.doc('businessApplications/alice').get()).data().status,'pending');
});
test('verification resolution resumes same job, not a new event',async()=>{
 identities.alice.emailVerified=false;await api.application('alice',data,true);await worker();
 assert.equal((await resumeOwnerEmails(db,'alice',resolve)).ready,false);
 identities.alice.emailVerified=true;assert.equal((await resumeOwnerEmails(db,'alice',resolve)).ready,true);
 await worker();assert.equal((await ownerJob()).data().status,'accepted');assert.equal((await jobs()).length,2);
});
test('only claim-authorized administrators receive review access / Activity',async()=>{
 identities.admin.customClaims={};await api.application('alice',data,true);await worker();
 assert.equal((await adminJob()).data().lastErrorCategory,'authorized_administrator_required');
 assert.equal((await db.collection('users/admin/notifications').get()).size,0);
 await assert.rejects(api.decide({uid:'alice',email:'authorized-inbox@example.org'},'alice','approved',''));
});
test('timeout retries pinned payload/key and stops before provider idempotency expires',async()=>{
 await api.application('alice',data,true);const now=Date.now(),requests=[];
 const timeout=async(_,r)=>{requests.push([r.headers['Idempotency-Key'],r.body]);throw Error('timeout after acceptance');};
 await worker(timeout,now);
 await worker(timeout,now+600000);
 assert.equal(requests.length,4);
 for(const key of new Set(requests.map(r=>r[0])))assert.equal(new Set(requests.filter(r=>r[0]===key).map(r=>r[1])).size,1);
 await worker(ok,now+24*3600000);
 assert.ok((await jobs()).every(j=>j.data().status==='manual_review'));
});
test('temporary failure uses backoff, bounded attempts, safe retry after process restart',async()=>{
 await api.application('alice',data,true);const now=Date.now();let count=0;
 const bad=async()=>{count++;return {ok:false,status:429,json:async()=>({})};};
 await worker(bad,now);assert.equal(count,2);await worker(bad,now+1000);assert.equal(count,2);
 for(let n=1;n<8;n++)await worker(bad,now+n*3600000);
 assert.ok((await jobs()).every(j=>j.data().attempts===8&&j.data().status==='manual_review'));
 await worker(ok,now+9*3600000);assert.equal(count,16);
});
test('concurrent workers cannot double-send a job',async()=>{
 await api.application('alice',data,true);let count=0;
 await Promise.all([worker(async()=>{count++;return ok();}),worker(async()=>{count++;return ok();})]);
 assert.equal(count,2);
});
test('verified account email is re-resolved; a changed address after uncertain transmission stops retry',async()=>{
 await api.application('alice',data,true);identities.alice.email='new-registered@example.org';
 const now=Date.now();await worker(async()=>{throw Error('timeout');},now);
 assert.equal((await ownerJob()).data().recipient,'new-registered@example.org');
 identities.alice.email='different@example.org';await worker(ok,now+600000);
 assert.equal((await ownerJob()).data().status,'manual_review');
});
for(const status of ['approved','rejected','changes_requested'])test(`${status} decision creates exact email and isolates private notes`,async()=>{
 await api.application('alice',data,true);
 await api.decide({uid:'admin',admin:true},'alice',status,{publicReason:'Please check your address',internalNotes:'INTERNAL ONLY',expectedRevision:1});
 await assert.rejects(api.decide({uid:'admin',admin:true},'alice',status,''));
 const all=await jobs();assert.equal(all.length,3);
 const decision=all.find(j=>j.data().type===`business_verification_${status}`);
 assert.ok(decision);assert.equal(decision.data().snapshot.publicReason,'Please check your address');
 assert.ok(all.every(j=>!JSON.stringify(j.data()).includes('INTERNAL ONLY')));
 const listing=await db.doc('restaurants/alice').get();
 assert.equal(listing.exists,status==='approved');
 if(listing.exists)assert.equal(listing.data().verificationStatus,'approved');
 const owner=env.authenticatedContext('alice').firestore();
 const audit=(await db.collection('businessVerificationAudit').get()).docs[0];
 await assertFails(getDoc(doc(owner,audit.ref.path)));
 const a=(await db.doc('businessApplications/alice').get()).data();assert.equal(a.internalNotes,undefined);
});
test('concurrent conflicting administrator decisions commit exactly one event',async()=>{
 await api.application('alice',data,true);
 const results=await Promise.allSettled(['approved','rejected'].map(s=>api.decide({uid:'admin',admin:true},'alice',s,'')));
 assert.equal(results.filter(r=>r.status==='fulfilled').length,1);assert.equal((await jobs()).length,3);
});
test('corrected resubmission creates a fresh review event and retains history',async()=>{
 await api.application('alice',data,true);await api.decide({uid:'admin',admin:true},'alice','changes_requested','Fix description');
 await api.application('alice',{...data,description:'A corrected and detailed description'},true);
 assert.equal((await jobs()).length,5);assert.equal((await db.doc('businessApplications/alice').get()).data().revision,2);
 await assert.rejects(api.decide({uid:'admin',admin:true},'alice','approved',{expectedRevision:1}));
});
test('provider acceptance is distinct from authenticated delivery confirmation',async()=>{
 await api.application('alice',data,true);const now=Date.now();await worker(ok,now);
 assert.ok((await jobs()).every(j=>j.data().status==='accepted'&&!j.data().deliveredAt));
 await reconcileEmailDelivery(db,settings,async()=>({ok:true,json:async()=>({last_event:'delivered'})}),now+120000);
 assert.ok((await jobs()).every(j=>j.data().status==='delivered'&&j.data().deliveredAt));
});
test('delivery lookup stops on permanent authorization failures without falsely marking delivery',async()=>{
 await api.application('alice',data,true);const now=Date.now();await worker(ok,now);
 await reconcileEmailDelivery(db,settings,async()=>({ok:false,status:403}),now+120000);
 assert.ok((await jobs()).every(j=>j.data().status==='accepted'&&!j.data().nextCheckAt&&!j.data().deliveredAt));
});
test('delivery lookup has a bounded recovery window',async()=>{
 await api.application('alice',data,true);const now=Date.now();await worker(ok,now);
 for(const j of await jobs())await j.ref.update({checks:48});
 await reconcileEmailDelivery(db,settings,async()=>{throw Error('should not poll indefinitely');},now+120000);
 assert.ok((await jobs()).every(j=>!j.data().nextCheckAt&&j.data().deliveryCheckError==='delivery_lookup_window_expired'));
});
test('a business owner cannot approve their own application even with an admin claim',async()=>{
 await api.application('alice',data,true);
 await assert.rejects(api.decide({uid:'alice',admin:true},'alice','approved',''));
 assert.equal((await jobs()).length,2);
});
test('legacy queued pending job migrates once; attempted legacy sends need reconciliation',async()=>{
 await api.application('alice',data,true);for(const j of await jobs())await j.ref.delete();
 await db.doc('businessEmailOutbox/alice_1').set({applicationId:'alice',revision:1,status:'queued',attempts:1});
 await migrateVerificationEmails(db);await migrateVerificationEmails(db);
 assert.equal((await jobs()).length,3);assert.equal((await adminJob()).data().status,'manual_review');
 assert.equal((await ownerJob()).data().status,'queued');
});
test('English/Arabic templates escape untrusted text and only use public HTTPS assets/actions',async()=>{
 await api.application('alice',{...data,name:'Cafe <script>alert(1)</script>'},true);
 const j=(await ownerJob()).data();
 for(const locale of ['en','ar']){
   const t=verificationTemplate(j,{locale,recipientName:'<b>Alice</b>',logoUrl:settings.BUSINESS_EMAIL_LOGO_URL,adminUrl:settings.ADMIN_REVIEW_BASE_URL,ownerUrl:settings.BUSINESS_DASHBOARD_URL});
   assert.ok(t.html.includes(locale==='ar'?'dir="rtl"':'dir="ltr"'));
   assert.ok(!t.html.includes('<script>'));assert.ok(t.html.includes('&lt;script&gt;'));
   assert.ok(t.text.includes(data.evidence)===false);
 }
 for(const url of ['http://example.org','https://192.168.1.3/logo','dishcrave://review'])assert.throws(()=>secureUrl(url));
});
test('outbox, delivery records and internal notes are admin-read / server-write only',async()=>{
 await api.application('alice',data,true);const j=(await jobs())[0];
 const alice=env.authenticatedContext('alice').firestore(),bob=env.authenticatedContext('bob').firestore(),admin=env.authenticatedContext('admin',{admin:true}).firestore();
 await assertFails(getDoc(doc(alice,j.ref.path)));await assertFails(getDoc(doc(bob,j.ref.path)));
 await assertSucceeds(getDoc(doc(admin,j.ref.path)));await assertFails(updateDoc(doc(admin,j.ref.path),{status:'delivered'}));
 await assertFails(setDoc(doc(alice,'businessEmailOutbox/forged'),{recipient:'attacker@example.org'}));
 await assertFails(updateDoc(doc(alice,'businessApplications/alice'),{status:'approved'}));
 await assertSucceeds(setDoc(doc(alice,'users/alice/preferences/email'),{locale:'ar'}));
 await assertFails(setDoc(doc(alice,'users/alice/preferences/email'),{locale:'ar',admin:true}));
 await assertFails(setDoc(doc(alice,'users/alice/preferences/email'),{locale:'xx'}));
 await assertFails(getDoc(doc(bob,'users/alice/preferences/email')));
});
