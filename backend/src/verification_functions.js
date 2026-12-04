// Optional cloud runtime for the SAME state machine and outbox used by the
// existing MacBook service. No second application or verification collection.
import {initializeApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore} from 'firebase-admin/firestore';
import {onDocumentCreated} from 'firebase-functions/v2/firestore';
import {onSchedule} from 'firebase-functions/v2/scheduler';
import {onCall,onRequest,HttpsError} from 'firebase-functions/v2/https';
import {defineBoolean,defineSecret,defineString} from 'firebase-functions/params';
import {socialServices} from './media/social.js';
import {deliverBusinessEmails,reconcileEmailDelivery,resumeOwnerEmails} from './media/verification_emails.js';
import {accountClosureService} from './media/account_closure.js';
import {MediaError} from './media/config.js';
import {createWaitlistRouter,WAITLIST_ORIGINS} from './waitlist/http.js';
import {deliverWaitlistEmails} from './waitlist/emails.js';
import {deleteWaitlistEntry,exportWaitlistCsv,getWaitlistStats,listWaitlistEntries,updateWaitlistEntryStatus} from './waitlist/admin.js';
import {WaitlistError} from './waitlist/service.js';
export {refreshRestaurantProjection} from './restaurant_projection_function.js';

const app=initializeApp();
const db=getFirestore(app);

const key=defineSecret('RESEND_API_KEY');
// Email jobs already record missing sender configuration. Other functions can
// start and deploy without an email provider or an interactive CLI prompt.
const sender=defineString('BUSINESS_EMAIL_FROM',{default:''});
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

// Enable admissions only after the separate worker and its media store have
// been verified. Status remains callable when admissions are switched off.
const webClosureEnabled = defineBoolean('ACCOUNT_CLOSURE_WEB_ACCEPT_REQUESTS', {default: false});
const webClosureAuth = getAuth(app);
const webClosure = accountClosureService(db, webClosureAuth);
const hostingProject = app.options.projectId || process.env.GCLOUD_PROJECT || 'dishcrave-app';
const webClosureOptions = {
  region: 'europe-west1',
  cors: [`https://${hostingProject}.web.app`, `https://${hostingProject}.firebaseapp.com`],
  maxInstances: 2,
  concurrency: 8,
  timeoutSeconds: 20,
};

function closureEndpoint(operate, limit) {
  let resetAt = 0;
  const callers = new Map();
  return onCall(webClosureOptions, async request => {
    try {
      const now = Date.now();
      if (now >= resetAt) {
        callers.clear();
        resetAt = now + 60_000;
      }
      const caller = request.auth?.uid ?? request.rawRequest.ip ?? 'unidentified';
      const attempts = callers.get(caller) ?? 0;
      if (attempts >= limit || (attempts === 0 && callers.size >= 5000)) {
        throw new HttpsError('resource-exhausted', 'Try again in a moment.');
      }
      callers.set(caller, attempts + 1);
      return await operate(request);
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      const codes = {
        400: 'invalid-argument',
        401: 'unauthenticated',
        403: 'permission-denied',
        404: 'not-found',
        409: 'failed-precondition',
        503: 'unavailable',
      };
      if (error instanceof MediaError && codes[error.status]) {
        throw new HttpsError(codes[error.status], error.message,
          error.errorCode ? { reason: error.errorCode } : undefined);
      }
      throw new HttpsError('unavailable','Account deletion is temporarily unavailable.');
    }
  });
}

async function eligibleWebClosureActor(request) {
  if (!webClosureEnabled.value()) {
    throw new HttpsError('unavailable','Web account deletion is temporarily unavailable.', {reason: 'closure_disabled'});
  }
  const principal = await actor(request);
  const account = await resolve(principal.uid);
  if (!account || account.disabled) throw new HttpsError('unauthenticated','Sign in again.');
  // Check every linked provider, regardless of the provider used for this
  // token. Web requests cannot bypass native Sign in with Apple revocation.
  if (account.providerData.some(provider => provider.providerId === 'apple.com')) {
    throw new HttpsError('failed-precondition','Continue with account deletion in the Dishcrave app.',
      {reason: 'closure_apple_in_app'});
  }
  return principal;
}

export const previewAccountClosure = closureEndpoint(async request => {
  if (request.data == null || typeof request.data !== 'object' ||
      Array.isArray(request.data) || Object.keys(request.data).length !== 0) {
    throw new HttpsError('invalid-argument','Check the account deletion request.');
  }
  return webClosure.preview(await eligibleWebClosureActor(request));
}, 12);

export const requestAccountClosure = closureEndpoint(async request =>
  webClosure.request(await eligibleWebClosureActor(request), request.data), 8);

export const accountClosureReceiptStatus = closureEndpoint(request => webClosure.status(request.data), 24);

// --- Dishcrave Pre-Launch Waitlist & Admin Management ---
const waitlistSiteUrl = defineString('WAITLIST_SITE_URL', {default: 'https://dishcrave.online'});
const waitlistEmailFrom = defineString('WAITLIST_EMAIL_FROM', {default: ''});
const waitlistEmailLogoUrl = defineString('WAITLIST_EMAIL_LOGO_URL', {default: 'https://dishcrave.online/assets/dishcrave-logo.png'});
// Explicit operational release gate: do not admit registrations until the
// dedicated email worker and verified sender have been approved and tested.
const waitlistAcceptRegistrations = defineBoolean('WAITLIST_ACCEPT_REGISTRATIONS', {default: false});
const waitlistApp = createWaitlistRouter(db, {
  admissionsReady: () => waitlistAcceptRegistrations.value() &&
    Boolean((waitlistEmailFrom.value() || sender.value()).trim()),
});
export const waitlistApi = onRequest({
  region: 'europe-west1',
  maxInstances: 4,
  concurrency: 20,
  timeoutSeconds: 15,
}, waitlistApp);

function waitlistEnv() {
  return {
    RESEND_API_KEY: key.value(),
    WAITLIST_EMAIL_FROM: waitlistEmailFrom.value() || sender.value(),
    BUSINESS_EMAIL_FROM: sender.value(),
    WAITLIST_SITE_URL: waitlistSiteUrl.value(),
    WAITLIST_EMAIL_LOGO_URL: waitlistEmailLogoUrl.value(),
  };
}

export const waitlistEmailCreated = onDocumentCreated({
  document: 'waitlistEmailOutbox/{job}',
  region: 'europe-west1',
  secrets: [key],
  retry: true,
  maxInstances: 2,
  timeoutSeconds: 120,
}, async () => {
  await deliverWaitlistEmails(db, waitlistEnv());
});

export const waitlistEmailRetry = onSchedule({
  schedule: 'every 5 minutes',
  region: 'europe-west1',
  secrets: [key],
  maxInstances: 1,
  timeoutSeconds: 120,
}, async () => {
  await deliverWaitlistEmails(db, waitlistEnv());
});

async function requireWaitlistAdmin(request) {
  const admin = await actor(request);
  if (admin.admin !== true) {
    throw new HttpsError('permission-denied', 'Administrator access required.');
  }
  return admin;
}

function mapWaitlistCallableError(error) {
  if (error instanceof HttpsError) return error;
  if (error instanceof WaitlistError) {
    const codeMap = {400: 'invalid-argument', 403: 'permission-denied', 404: 'not-found', 409: 'failed-precondition'};
    return new HttpsError(codeMap[error.status] || 'invalid-argument', error.message);
  }
  return new HttpsError('internal', 'Waitlist operation failed.');
}

const waitlistAdminOptions = {
  region: 'europe-west1',
  maxInstances: 2,
  cors: WAITLIST_ORIGINS,
};

export const waitlistAdminStats = onCall(waitlistAdminOptions, async request => {
  await requireWaitlistAdmin(request);
  try { return await getWaitlistStats(db); } catch (e) { throw mapWaitlistCallableError(e); }
});

export const waitlistAdminList = onCall(waitlistAdminOptions, async request => {
  await requireWaitlistAdmin(request);
  try { return await listWaitlistEntries(db, request.data || {}); } catch (e) { throw mapWaitlistCallableError(e); }
});

export const waitlistAdminUpdateStatus = onCall(waitlistAdminOptions, async request => {
  const admin = await requireWaitlistAdmin(request);
  try { return await updateWaitlistEntryStatus(db, request.data || {}, admin.uid); } catch (e) { throw mapWaitlistCallableError(e); }
});

export const waitlistAdminDelete = onCall(waitlistAdminOptions, async request => {
  await requireWaitlistAdmin(request);
  try { return await deleteWaitlistEntry(db, request.data?.entryId); } catch (e) { throw mapWaitlistCallableError(e); }
});

export const waitlistAdminExportCsv = onCall(waitlistAdminOptions, async request => {
  await requireWaitlistAdmin(request);
  try {
    const csv = await exportWaitlistCsv(db, request.data || {});
    return {csv};
  } catch (e) { throw mapWaitlistCallableError(e); }
});
