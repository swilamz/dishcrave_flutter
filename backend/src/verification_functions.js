// Optional cloud runtime for the SAME state machine and outbox used by the
// existing MacBook service. No second application or verification collection.
import {initializeApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore} from 'firebase-admin/firestore';
import {onDocumentCreated} from 'firebase-functions/v2/firestore';
import {onSchedule} from 'firebase-functions/v2/scheduler';
import {onCall,HttpsError} from 'firebase-functions/v2/https';
import {defineSecret,defineString} from 'firebase-functions/params';
import {socialServices} from './media/social.js';
import {deliverBusinessEmails,reconcileEmailDelivery,resumeOwnerEmails} from './media/verification_emails.js';

const app=initializeApp();
const db=getFirestore(app);
const key=defineSecret('RESEND_API_KEY');
const sender=defineString('BUSINESS_EMAIL_FROM');
const recipient=defineString('BUSINESS_ADMIN_NOTIFICATION_EMAIL',{default:'aboswilam400@gmail.com'});
const adminUids=defineString('BUSINESS_ADMIN_UIDS',{default:'L1TlN7hY2lTCP7HiGtKMdomGbmx1'});
const adminLocale=defineString('BUSINESS_ADMIN_EMAIL_LOCALE',{default:'en'});
const review=defineString('ADMIN_REVIEW_BASE_URL',{default:'https://dishcrave-app.web.app/admin.html'});
const dashboard=defineString('BUSINESS_DASHBOARD_URL',{default:'https://dishcrave-app.web.app/business.html'});
const logo=defineString('BUSINESS_EMAIL_LOGO_URL',{default:'https://dishcrave-app.web.app/assets/dishcrave-logo.png'});
const resolve=async uid=>{try{return await getAuth(app).getUser(uid);}catch(e){if(e.code==='auth/user-not-found')return null;throw e;}};
const configuration=()=>({RESEND_API_KEY:key.value(),BUSINESS_EMAIL_FROM:sender.value(),BUSINESS_ADMIN_NOTIFICATION_EMAIL:recipient.value(),BUSINESS_ADMIN_UIDS:adminUids.value(),BUSINESS_ADMIN_EMAIL_LOCALE:adminLocale.value(),ADMIN_REVIEW_BASE_URL:review.value(),BUSINESS_DASHBOARD_URL:dashboard.value(),BUSINESS_EMAIL_LOGO_URL:logo.value()});
async function tick(){
  const env=configuration();
  await deliverBusinessEmails(db,env,fetch,resolve);
  await reconcileEmailDelivery(db,env);
}
export const businessVerificationEmailCreated=onDocumentCreated({document:'businessEmailOutbox/{job}',region:'europe-west1',secrets:[key],retry:true,maxInstances:2,timeoutSeconds:540},tick);
export const businessVerificationEmailRetry=onSchedule({schedule:'every 1 minutes',region:'europe-west1',secrets:[key],maxInstances:1,timeoutSeconds:540},tick);

async function actor(request){
  if(!request.auth)throw new HttpsError('unauthenticated','Sign in to continue.');
  const token=request.rawRequest.get('authorization')?.replace(/^Bearer /,'');
  try{return await getAuth(app).verifyIdToken(token,true);}catch{throw new HttpsError('unauthenticated','Sign in again.');}
}
export const reviewBusinessVerification=onCall({region:'europe-west1',maxInstances:2,cors:['https://dishcrave-app.web.app','https://dishcrave-app.firebaseapp.com']},async request=>{
  const admin=await actor(request);
  if(admin.admin!==true)throw new HttpsError('permission-denied','Administrator access required.');
  try{
    await socialServices(db).decide(admin,request.data.applicationId,request.data.status,{
      publicReason:request.data.publicReason || '',internalNotes:request.data.internalNotes || '',expectedRevision:request.data.expectedRevision,
    });
    return {saved:true};
  }catch(e){
    throw new HttpsError(e.status===403?'permission-denied':e.status===409?'failed-precondition':'invalid-argument',e.status?e.message:'Check the application and try again.');
  }
});
export const resolveVerificationEmail=onCall({region:'europe-west1',maxInstances:2},async request=>{
  const user=await actor(request);
  return resumeOwnerEmails(db,user.uid,resolve);
});
