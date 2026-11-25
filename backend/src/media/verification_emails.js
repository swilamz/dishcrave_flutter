import {createHash, randomUUID} from 'node:crypto';
import {FieldValue, Timestamp} from 'firebase-admin/firestore';
import {emailTypes, secureUrl, verificationTemplate} from './verification_templates.js';
import { closureJob, isAccountClosing } from './account_closure.js';

const stamp = () => FieldValue.serverTimestamp();
const ts = n => Timestamp.fromMillis(n);
const millis = v => v?.toMillis?.() || 0;
const hour = 3600000;
const maximumAttempts = 8;
const runnable = ['queued','retry','sending','blocked'];
export const eventIdFor = (id, revision, status) => createHash('sha256').update(`${id}:${revision}:${status}`).digest('hex');
export const jobIdFor = (eventId, type) => `${eventId}_${type}`;
export function emailSnapshot(a, publicReason = '') {
  return {restaurantName:a.name,ownerName:a.applicant,category:a.category,
    location:[a.address,a.location].filter(Boolean).join(', '),
    submittedAt:a.submittedAt || null,publicReason};
}
// Called ONLY inside the authoritative application/decision transaction.
export function queueVerificationEmails(tx, db, applicationId, a, status, eventAt = stamp()) {
  const eventId = eventIdFor(applicationId,a.revision,status);
  for (const type of emailTypes[status]) {
    tx.create(db.doc(`businessEmailOutbox/${jobIdFor(eventId,type)}`), {
      applicationId, ownerUid:a.ownerUid, revision:a.revision, eventId, type,
      snapshot:emailSnapshot(a,a.publicReason || ''),eventAt,recipient:null,recipientType:type.endsWith('admin_pending')?'administrator':'owner',
      status:'queued',attempts:0,nextAttemptAt:ts(0),createdAt:stamp(),
    });
  }
  return eventId;
}

export function emailConfiguration(env) {
  const missing = ['RESEND_API_KEY','BUSINESS_EMAIL_FROM','ADMIN_REVIEW_BASE_URL','BUSINESS_DASHBOARD_URL','BUSINESS_EMAIL_LOGO_URL'].filter(k=>!env[k]);
  if (missing.length) return {ready:false,missing};
  try {
    for (const key of ['ADMIN_REVIEW_BASE_URL','BUSINESS_DASHBOARD_URL','BUSINESS_EMAIL_LOGO_URL']) secureUrl(env[key]);
    if (!/^[^\r\n]+@[^\r\n]+\.[^\r\n]+>?$/.test(env.BUSINESS_EMAIL_FROM)) throw Error();
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(env.BUSINESS_ADMIN_NOTIFICATION_EMAIL || 'aboswilam400@gmail.com')) throw Error();
    return {ready:true,missing:[]};
  } catch { return {ready:false,missing:['invalid_sender_or_public_https_url']}; }
}

// Legacy jobs had only an application ID and a single admin message. Migrate
// unsent pending events in-place; never replay historical decisions or a message
// already acknowledged by the old provider. Safe to rerun after process failure.
export async function migrateVerificationEmails(db, resolveUser=null, env=process.env) {
  const possibleAdmins=(env.BUSINESS_ADMIN_UIDS || '').split(',').map(v=>v.trim()).filter(Boolean).slice(0,20);
  const administrators=resolveUser?await Promise.all(possibleAdmins.map(uid=>resolveUser(uid))):[];
  const admins=possibleAdmins.filter((_,i)=>administrators[i]?.customClaims?.admin===true&&!administrators[i]?.disabled);
  const old = await db.collection('businessEmailOutbox').where('status','==','queued').limit(100).get();
  let migrated = 0;
  for (const candidate of old.docs) {
    if (candidate.data().type) continue;
    await db.runTransaction(async tx => {
      const legacy = (await tx.get(candidate.ref)).data();
      if (!legacy || legacy.type || legacy.status !== 'queued') return;
      const application = await tx.get(db.doc(`businessApplications/${legacy.applicationId}`));
      const a = application.data();
      if (a?.ownerUid && await isAccountClosing(db, a.ownerUid, tx)) return;
      if (!a || a.status !== 'pending' || (legacy.revision && legacy.revision !== a.revision)) {
        tx.update(candidate.ref,{status:'superseded',migratedAt:stamp(),migrationReason:'application_already_decided_or_revised',...(a?{snapshot:emailSnapshot(a)}:{})});return;
      }
      const eventId = eventIdFor(application.id,a.revision,'pending');
      const refs = emailTypes.pending.map(type=>db.doc(`businessEmailOutbox/${jobIdFor(eventId,type)}`));
      const existing = await Promise.all(refs.map(ref=>tx.get(ref)));
      const adminStates = admins.length ? await tx.getAll(...admins.map(uid => closureJob(db, uid))) : [];
      const recipients=[...new Set([a.ownerUid,...admins.filter((_, i) => !adminStates[i].exists)])];
      const notices=await Promise.all(recipients.map(uid=>tx.get(db.doc(`users/${uid}/notifications/verification_${eventId}`))));
      emailTypes.pending.forEach((type,index)=>{
        if (existing[index].exists) return;
        // An attempted legacy request had no pinned payload. Its acceptance is
        // unknowable: stop the admin resend and require human reconciliation.
        const uncertain = type.endsWith('admin_pending') && (legacy.attempts > 0 || legacy.leaseUntil || legacy.providerId);
        tx.create(refs[index],{applicationId:application.id,ownerUid:a.ownerUid,revision:a.revision,eventId,type,
          snapshot:emailSnapshot(a),eventAt:a.submittedAt || stamp(),status:uncertain?'manual_review':'queued',
          attempts:0,nextAttemptAt:ts(0),createdAt:stamp(),...(uncertain?{lastErrorCategory:'legacy_acceptance_unknown'}:{})});
      });
      recipients.forEach((uid,index)=>{
        if(notices[index].exists)return;
        tx.create(notices[index].ref,{type:uid===a.ownerUid?'verification':'verification_admin',actorName:'Dishcrave',recipientUid:uid,
          targetType:'restaurant',targetId:application.id,targetName:a.name,status:'pending',read:false,createdAt:a.submittedAt || stamp()});
        tx.set(db.doc(`users/${uid}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
      });
      tx.update(candidate.ref,{status:'superseded',migratedAt:stamp(),eventId,migrationReason:'expanded_into_lifecycle',snapshot:emailSnapshot(a)});migrated++;
    });
  }
  return migrated;
}

async function ownedUpdate(db, ref, lease, changes) {
  return db.runTransaction(async tx=>{
    const data=(await tx.get(ref)).data();
    if(data?.leaseId !== lease)return false;
    tx.update(ref,{...changes,leaseId:FieldValue.delete(),leaseUntil:ts(0),updatedAt:stamp()});return true;
  });
}

export async function resolveEmailRecipient(db, job, env, resolveUser) {
  if (!resolveUser) return {blocked:'identity_service_unavailable'};
  if (await isAccountClosing(db, job.ownerUid)) return {blocked:'account_closing'};
  if (job.type.endsWith('admin_pending')) {
    // Routing address is explicitly configured by the operator; it confers NO
    // review permission. At least one actual claim-authorized admin must exist.
    const admins=(env.BUSINESS_ADMIN_UIDS || '').split(',').map(v=>v.trim()).filter(Boolean).slice(0,20);
    const identities=await Promise.all(admins.map(uid=>resolveUser(uid)));
    if (!identities.some(u=>u && !u.disabled && u.customClaims?.admin === true)) return {blocked:'authorized_administrator_required'};
    const owner=await resolveUser(job.ownerUid);
    return {email:env.BUSINESS_ADMIN_NOTIFICATION_EMAIL || 'aboswilam400@gmail.com',name:'Dishcrave Admin',locale:env.BUSINESS_ADMIN_EMAIL_LOCALE === 'ar'?'ar':'en',ownerEmail:owner?.emailVerified?owner.email:''};
  }
  const user=await resolveUser(job.ownerUid);
  if (!user || user.disabled) return {blocked:'owner_account_unavailable'};
  if (!user.email) return {blocked:'registered_email_required'};
  if (!user.emailVerified) return {blocked:'verified_email_required'};
  const pref=(await db.doc(`users/${job.ownerUid}/preferences/email`).get()).data();
  return {email:user.email,name:user.displayName || job.snapshot.ownerName,locale:pref?.locale === 'ar'?'ar':'en'};
}

// Uses Resend's provider idempotency as well as a durable Firestore lease. The
// exact outbound payload is pinned before transmission, so a crash or timeout
// retries the same request. After 23 hours we stop, ahead of Resend's 24h expiry.
export async function deliverBusinessEmails(db, env=process.env, request=fetch, resolveUser=null, now=Date.now()) {
  const configuration=emailConfiguration(env);
  const jobs=await db.collection('businessEmailOutbox').where('status','in',runnable)
    .where('nextAttemptAt','<=',ts(now)).orderBy('nextAttemptAt').limit(20).get();
  let accepted=0;
  for (const candidate of jobs.docs) {
    const lease=randomUUID();
    const job=await db.runTransaction(async tx=>{
      const j=(await tx.get(candidate.ref)).data();
      if(!j?.type || !runnable.includes(j.status) || millis(j.leaseUntil)>now || millis(j.nextAttemptAt)>now)return null;
      tx.update(candidate.ref,{leaseId:lease,leaseUntil:ts(now+120000),status:'sending'});return j;
    });
    if(!job)continue;
    const update = data=>ownedUpdate(db,candidate.ref,lease,data);
    try {
      if(!configuration.ready){await update({status:'blocked',lastErrorCategory:'configuration_required',nextAttemptAt:ts(now+hour)});continue;}
      const recipient=await resolveEmailRecipient(db,job,env,resolveUser);
      if(recipient.blocked){await update({status:'blocked',lastErrorCategory:recipient.blocked,nextAttemptAt:ts(now+hour)});continue;}
      if(job.payload && recipient.email !== job.payload.to[0]){
        // Do not send a sensitive pinned payload to an address no longer owned
        // by the account; changing it under the same key is also unsafe.
        await update({status:'manual_review',lastErrorCategory:'recipient_changed_after_attempt'});continue;
      }
      if(job.firstAttemptAt && now-millis(job.firstAttemptAt)>=23*hour){
        await update({status:'manual_review',lastErrorCategory:'idempotency_window_expired'});continue;
      }
      if(job.attempts>=maximumAttempts){await update({status:'failed',lastErrorCategory:'retry_limit_reached'});continue;}
      const content=verificationTemplate({...job,ownerRegisteredEmail:recipient.ownerEmail}, {
        locale:recipient.locale,recipientName:recipient.name,logoUrl:env.BUSINESS_EMAIL_LOGO_URL,
        adminUrl:env.ADMIN_REVIEW_BASE_URL,ownerUrl:env.BUSINESS_DASHBOARD_URL,
      });
      const payload=job.payload || {from:env.BUSINESS_EMAIL_FROM,to:[recipient.email],...content};
      const attempts=(job.attempts || 0)+1;
      // Keep lease while saving the exact request, BEFORE making the network call.
      const pinned=await db.runTransaction(async tx=>{
        const current=(await tx.get(candidate.ref)).data();
        if(current?.leaseId!==lease || await isAccountClosing(db, job.ownerUid, tx))return false;
        tx.update(candidate.ref,{payload,recipient:recipient.email,locale:recipient.locale,attempts,
          firstAttemptAt:job.firstAttemptAt || ts(now),lastAttemptAt:ts(now),lastErrorCategory:FieldValue.delete()});return true;
      });
      if(!pinned)continue;
      let response, result;
      try {
        response=await request('https://api.resend.com/emails',{method:'POST',
          headers:{Authorization:`Bearer ${env.RESEND_API_KEY}`,'Content-Type':'application/json','Idempotency-Key':candidate.id},
          body:JSON.stringify(payload),signal:AbortSignal.timeout(15000)});
        result=await response.json();
      } catch {
        await update({status:attempts>=maximumAttempts?'manual_review':'retry',lastErrorCategory:'provider_acceptance_unknown',nextAttemptAt:ts(now+Math.min(hour,60000*2**attempts))});continue;
      }
      if(response.ok && typeof result.id==='string' && result.id.length<200){
        await update({status:'accepted',providerMessageId:result.id,acceptedAt:stamp(),nextCheckAt:ts(now+60000),checks:0});accepted++;continue;
      }
      const transient=response.status===429 || response.status>=500;
      const category=response.status===429?'provider_rate_limited':response.status>=500?'provider_acceptance_unknown':response.status===401||response.status===403?'provider_auth_or_sender_rejected':response.status===409?'provider_idempotency_conflict':'provider_request_rejected';
      await update({status:transient&&attempts<maximumAttempts?'retry':transient?'manual_review':'failed',lastErrorCategory:category,
        providerStatus:response.status || 0,nextAttemptAt:ts(now+Math.min(hour,60000*2**attempts))});
    } catch {
      // No evidence, provider response body or credentials in logs/doc errors.
      await update({status:'retry',lastErrorCategory:'identity_or_backend_unavailable',nextAttemptAt:ts(now+600000)});
    }
  }
  return {configured:configuration.ready,accepted};
}

// Polling authenticated provider delivery state avoids exposing the MacBook or
// adding an unauthenticated webhook. Accepted/sent never means inbox delivery.
export async function reconcileEmailDelivery(db, env=process.env, request=fetch, now=Date.now()) {
  if(!env.RESEND_API_KEY)return;
  const jobs=await db.collection('businessEmailOutbox').where('status','in',['accepted','sent'])
    .where('nextCheckAt','<=',ts(now)).orderBy('nextCheckAt').limit(20).get();
  for(const job of jobs.docs){
    const j=job.data();
    if(!j.providerMessageId)continue;
    if((j.checks||0)>=48 || (millis(j.acceptedAt)&&now-millis(j.acceptedAt)>72*hour)){
      await job.ref.update({nextCheckAt:FieldValue.delete(),deliveryCheckError:'delivery_lookup_window_expired'});continue;
    }
    try{
      const result=await request(`https://api.resend.com/emails/${encodeURIComponent(j.providerMessageId)}`,{
        headers:{Authorization:`Bearer ${env.RESEND_API_KEY}`},signal:AbortSignal.timeout(10000)});
      if(!result.ok){
        if(result.status>=400 && result.status<500 && result.status!==429){
          await job.ref.update({nextCheckAt:FieldValue.delete(),deliveryCheckError:'provider_lookup_permission_or_unknown_message'});continue;
        }
        throw Error();
      }
      const response=await result.json();
      const status={delivered:'delivered',bounced:'bounced',complained:'complained',failed:'failed',suppressed:'failed',canceled:'failed',opened:'opened',clicked:'clicked',sent:'sent',delivery_delayed:'sent'}[response.last_event] || 'accepted';
      await job.ref.update({status,providerLastEvent:response.last_event || 'unknown',deliveryCheckedAt:stamp(),checks:(j.checks||0)+1,
        nextCheckAt:ts(now+Math.min(6*hour,300000*2**Math.min(j.checks||0,7))),
        ...(status==='delivered'?{deliveredAt:stamp()}:{}),
        ...(['bounced','complained','failed'].includes(status)?{lastErrorCategory:`delivery_${status}`}:{})});
    }catch{await job.ref.update({checks:(j.checks||0)+1,nextCheckAt:ts(now+Math.min(6*hour,600000*2**Math.min(j.checks||0,5))),deliveryCheckError:'provider_unavailable'});}
  }
}

export async function resumeOwnerEmails(db, uid, resolveUser) {
  if (await isAccountClosing(db, uid)) return {ready:false};
  const user=await resolveUser(uid);
  if(!user || user.disabled || !user.emailVerified || !user.email) return {ready:false};
  const jobs=await db.collection('businessEmailOutbox').where('ownerUid','==',uid).where('status','==','blocked').limit(30).get();
  for(const job of jobs.docs){
    if(job.data().type.endsWith('admin_pending'))continue;
    await db.runTransaction(async tx => {
      const current = await tx.get(job.ref);
      if (current.get('status') !== 'blocked' || await isAccountClosing(db, uid, tx)) return;
      tx.update(job.ref,{status:'queued',nextAttemptAt:ts(0),lastErrorCategory:FieldValue.delete()});
    });
  }
  return {ready:true};
}
