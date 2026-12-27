import { authenticatedRestaurant } from './public_discovery.js';
import { planRatingChange } from './review_summary.js';
import { FieldValue } from 'firebase-admin/firestore';
import { createHash } from 'node:crypto';
import { z } from 'zod';
import { MediaError } from './config.js';
import { queueVerificationEmails } from './verification_emails.js';
import { menuItemSchema } from './menu_schema.js';
import { assertPersonalInteraction, eligibleNotificationRecipients, followNotificationId } from './blocks.js';
import { assertContentWritable } from './moderation_state.js';
import { assertAccountActive, closureJob } from './account_closure.js';
import {
  canManageRestaurant,
  isAvailableRestaurant,
  isDiscoverableRestaurant,
  isApprovedRestaurant,
  managedRestaurantIds,
  optionalBusinessActor,
  resolveBusinessActor,
  restaurantMediaSchema,
} from './business_identity.js';
export { deliverBusinessEmails } from './verification_emails.js';
const id = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
const text = max => z.string().trim().max(max);
const reviewRating = z.number().int().min(1).max(5);
const reviewDetailsSchema = z.strictObject({
  taste: reviewRating.optional(),
  value: reviewRating.optional(),
  service: reviewRating.optional(),
  atmosphere: reviewRating.optional(),
  portion: reviewRating.optional(),
  recommended: z.boolean().optional(),
});
export const businessSchema = z.object({
  name:text(120).min(2), category:text(80).min(1), description:text(2000).min(10),
  email:z.string().email().max(200), phone:text(32).min(6), applicant:text(120).min(2),
  address:text(300).min(5), location:text(160).min(1), evidence:text(2000).min(20),
  logoId:z.string().uuid(), coverId:z.string().uuid(), menuIds:z.array(z.string().uuid()).max(6).default([]),
  hours:text(1000).default(''),
}).strict();
export const businessDraftSchema=z.object({
  name:text(120),category:text(80),description:text(2000),email:text(200),phone:text(32),applicant:text(120),address:text(300),location:text(160),evidence:text(2000),hours:text(1000),logoId:z.string().uuid(),coverId:z.string().uuid(),menuIds:z.array(z.string().uuid()).max(6),
}).partial().strict();
const fail = (code,message) => { throw new MediaError(code,message); };
const claimSchema = z.object({
  restaurantId:id,
  applicant:text(120).min(2),
  evidence:text(2000).min(20),
}).strict();
const hasNoManagement = r => r.ownerUid == null && Array.isArray(r.managerUids) && r.managerUids.length === 0;
const isUnclaimed = r => isAvailableRestaurant(r) && r.listingKind === 'unclaimed' &&
  r.verificationStatus === 'unclaimed' && hasNoManagement(r);

const managementReviewRef = (db, restaurantId) => db.doc(`restaurantManagementReviews/${restaurantId}`);

async function managementRecoveryId(db, tx, restaurant) {
  const data = restaurant.data();
  if (!isApprovedRestaurant(data) || data.managementReviewRequired !== true || !hasNoManagement(data)) return null;
  const review = await tx.get(managementReviewRef(db, restaurant.id));
  const state = review.get('accountClosure');
  if (review.get('restaurantId') !== restaurant.id || state?.status !== 'pending' || state.reason !== 'last_manager_closed') return null;
  return typeof state.reviewId === 'string' && state.reviewId.length > 0 ? state.reviewId : null;
}
export function socialServices(db, accountExists = null, options = {}) {
  const resolveUser = options.resolveUser;
  const administratorUids = async () => {
    const uids=(options.adminUids || []).slice(0,20);
    if(!resolveUser)return [];
    const users=await Promise.all(uids.map(uid=>resolveUser(uid)));
    return uids.filter((_,i)=>users[i]?.customClaims?.admin === true && !users[i]?.disabled);
  };
  const doc = path => db.doc(path);
  function notifySubmission(tx, application, restaurantId, admins) {
    const uid=application.ownerUid;
    const eventId=queueVerificationEmails(tx,db,uid,application,'pending');
    for(const recipientUid of new Set([uid,...admins])){
      tx.create(doc(`users/${recipientUid}/notifications/verification_${eventId}`),{
        type:recipientUid===uid?'verification':'verification_admin',actorName:'Dishcrave',recipientUid,
        targetType:'restaurant',targetId:restaurantId,targetName:application.name,status:'pending',read:false,createdAt:FieldValue.serverTimestamp(),
      });
      tx.set(doc(`users/${recipientUid}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
    }
  }
  async function activeAdmins(transaction, admins) {
    if (!admins.length) return [];
    const states = await transaction.getAll(...admins.map(uid => closureJob(db, uid)));
    return admins.filter((_, index) => !states[index].exists);
  }
  return {
    db,
    async follow(uid, type, target, selected, requestedActor) {
      id.parse(uid); id.parse(target);
      const requestedId=optionalBusinessActor.parse(requestedActor);
      if (!['user','restaurant'].includes(type) || typeof selected !== 'boolean') fail(400,'Invalid follow request.');
      if (type === 'user' && uid === target) fail(403,'You cannot follow yourself.');
      if(type==='user'&&selected&&accountExists&&!(await accountExists(target)))fail(404,'This account is no longer available.');
      const root = type === 'user' ? `users/${target}` : `restaurants/${target}`;
      const edge = doc(`users/${uid}/${type === 'user' ? 'following' : 'followingRestaurants'}/${target}`);
      const reverse = doc(`${root}/followers/${uid}`);
      return db.runTransaction(async tx => {
        const [actor, recipient, relation] = await Promise.all([tx.get(doc(`users/${uid}`)),tx.get(doc(root)),tx.get(edge)]);
        if (!actor.exists || (selected && !recipient.exists) ||
            (type==='restaurant' && selected && !isDiscoverableRestaurant(recipient.data()))) fail(404,'This account or restaurant is unavailable.');
        const recipientData=recipient.data() || {};
        if (selected && type==='restaurant' && (recipientData.managerUids || []).includes(uid)) fail(403,'You cannot follow your own restaurant.');
        if (selected && type==='user' && recipientData.accountKind==='business') fail(409,'Follow this account through its restaurant profile.');
        if (selected && type==='user') await assertPersonalInteraction(db, tx, uid, target);
        if (relation.exists === selected) return {following:selected};
        const profile = actor.data();
        const actorRestaurantId = selected
          ? await resolveBusinessActor(db,tx,uid,profile,requestedId)
          : null;
        const eligible = type === 'user' ? [target] :
          isApprovedRestaurant(recipientData) ? recipientData.managerUids || [] : [];
        const managers = selected ? await eligibleNotificationRecipients(
          db, tx, uid, eligible, type === 'user' ? 'followers' : 'restaurantFollowers',
        ) : [];
        const eventId = followNotificationId(type, target, uid);
        const notices = selected
          ? await Promise.all(managers.map(manager => tx.get(doc(`users/${manager}/notifications/${eventId}`))))
          : [];
        if (selected) {
          const relationship={createdAt:FieldValue.serverTimestamp(), ...(actorRestaurantId ? {actorRestaurantId} : {})};
          tx.create(edge,relationship);
          tx.set(reverse,relationship);
          managers.forEach((manager,i) => {
            const last = notices[i].data()?.createdAt?.toMillis() || 0;
            if (Date.now()-last < 86400000) return;
            if(!notices[i].exists||notices[i].data().read===true)tx.set(doc(`users/${manager}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
            tx.set(doc(`users/${manager}/notifications/${eventId}`),{
              type:'followers',actorUid:uid,
              ...(actorRestaurantId ? {actorRestaurantId} : {actorName:profile.displayName || 'Food lover',actorHandle:profile.handle || ''}),
              recipientUid:manager,targetType:type,targetId:target,
              ...(type==='restaurant' ? {targetRestaurantId:target} : {}),
              relatedFollowId:edge.path,createdAt:FieldValue.serverTimestamp(),read:false,
            });
          });
        } else { tx.delete(edge); tx.delete(reverse); }
        const delta = selected?1:-1;
        tx.set(doc(`publicProfiles/${uid}`),{[type==='user'?'followingCount':'restaurantFollowingCount']:FieldValue.increment(delta)},{merge:true});
        if(recipient.exists)tx.set(doc(type==='user'?`publicProfiles/${target}`:root),{followerCount:FieldValue.increment(delta)},{merge:true});
        return {following:selected};
      });
    },
    async readNotifications(uid, ids) {
      const selected=z.array(id).min(1).max(100).parse(ids);
      const unique=[...new Set(selected)];
      await db.runTransaction(async tx=>{
        const records=await Promise.all(unique.map(key=>tx.get(doc(`users/${uid}/notifications/${key}`))));
        const unread=records.filter(record=>record.exists&&record.data().read===false);
        for(const record of unread)tx.update(record.ref,{read:true});
        if(unread.length)tx.set(doc(`users/${uid}/socialCounters/notifications`),{unread:FieldValue.increment(-unread.length)},{merge:true});
      });
    },
    async readAllNotifications(uid) {
      // Bound each server request; clients continue only when more pages exist.
      for(let page=0;page<10;page++){
        const unread=await db.collection(`users/${uid}/notifications`).where('read','==',false).limit(100).get();
        if(unread.empty)return {done:true};
        await this.readNotifications(uid,unread.docs.map(doc=>doc.id));
        if(unread.size<100)return {done:true};
      }
      return {done:false};
    },
    async application(uid, body, submit) {
      const data = (submit?businessSchema:businessDraftSchema).parse(body), ref = doc(`businessApplications/${uid}`);
      const admins=submit?await administratorUids():[];
      const submissionHash=createHash('sha256').update(JSON.stringify(data)).digest('hex');
      return db.runTransaction(async tx => {
        const [old,user] = await Promise.all([tx.get(ref),tx.get(doc(`users/${uid}`))]);
        if (!user.exists || user.data().accountKind !== 'business') fail(403,'A business account is required.');
        if(old.data()?.status==='pending') {
          const original=businessSchema.safeParse(Object.fromEntries(Object.keys(businessSchema.shape).map(key=>[key,old.data()[key]])));
          const same=old.data().submissionHash===submissionHash || (original.success && JSON.stringify(original.data)===JSON.stringify(data));
          if(submit && same)return {id:uid,status:'pending'};
          fail(409,'Your application has already been submitted.');
        }
        if (old.data()?.status==='approved') fail(409,'Your application is already approved.');
        if(submit){
          const listing=(await tx.get(doc(`restaurants/${uid}`))).data();
          if(listing&&(listing.ownerUid!==uid||isApprovedRestaurant(listing)))fail(409,'A managed restaurant already occupies this listing.');
          if((await managedRestaurantIds(db,uid,tx)).length)fail(409,'Your account already manages an approved restaurant.');
        }
        const status = submit?'pending':'draft';
        const revision = (old.data()?.revision || 0)+1;
        const application={...data,ownerUid:uid,status,revision,submissionHash,submittedAt:submit?FieldValue.serverTimestamp():null,updatedAt:FieldValue.serverTimestamp()};
        const recipients = await activeAdmins(tx, admins);
        tx.set(ref,application);
        if(submit)notifySubmission(tx,application,uid,recipients);
        return {id:uid,status};
      });
    },
    async claimRestaurant(uid, body) {
      const {restaurantId,applicant,evidence}=claimSchema.parse(body);
      const admins=await administratorUids();
      const ref=doc(`businessApplications/${uid}`);
      const submissionHash=createHash('sha256').update(JSON.stringify({restaurantId,applicant,evidence})).digest('hex');
      return db.runTransaction(async tx=>{
        const [user,old,target,own]=await Promise.all([
          tx.get(doc(`users/${uid}`)),tx.get(ref),
          tx.get(doc(`restaurants/${restaurantId}`)),tx.get(doc(`restaurants/${uid}`)),
        ]);
        await assertAccountActive(db, uid, tx);
        if(user.data()?.accountKind!=='business') fail(403,'A business account is required.');
        const r = target.data();
        const recoveryId = await managementRecoveryId(db, tx, target);
        if (!recoveryId && !isUnclaimed(r)) fail(409,'This restaurant is no longer available to claim.');
        if(old.data()?.status==='pending'){
          const sameListing = old.get('claimRestaurantId') === restaurantId;
          const previousReview = old.get('managementReviewId') ?? null;
          if (sameListing && old.get('submissionHash') === submissionHash && previousReview === recoveryId) {
            return {id:uid,status:'pending'};
          }
          // A new vacancy cannot be decided with an older pending request. A
          // claimant can submit fresh evidence for the new review generation.
          if (!sameListing || !recoveryId || previousReview === recoveryId) {
            fail(409,'Your application has already been submitted.');
          }
        }
        if(old.data()?.status==='approved' || own.exists) fail(409,'Your account already has a business listing.');
        if((await managedRestaurantIds(db,uid,tx)).length)fail(409,'Your account already manages an approved restaurant.');
        const application={
          ownerUid:uid,claimRestaurantId:restaurantId,name:r.name,
          category:r.category||'',address:r.address||'',location:r.location||'',
          applicant,evidence,status:'pending',revision:(old.data()?.revision||0)+1,
          ...(recoveryId ? { managementReviewId: recoveryId } : {}),
          submissionHash,submittedAt:FieldValue.serverTimestamp(),updatedAt:FieldValue.serverTimestamp(),
        };
        const recipients = await activeAdmins(tx, admins);
        tx.set(ref,application);
        notifySubmission(tx,application,restaurantId,recipients);
        return {id:uid,status:'pending'};
      });
    },
    async decide(admin, applicationId, status, input) {
      id.parse(applicationId);
      if(admin.admin !== true) fail(403,'Administrator authorization is required.');
      if(!['approved','rejected','changes_requested'].includes(status)) fail(400,'Invalid decision.');
      const details=z.object({publicReason:text(2000).default(''),internalNotes:text(2000).default(''),expectedRevision:z.number().int().positive().optional()}).strict().parse(typeof input==='object'&&input!==null?input:{publicReason:String(input||'')});
      const ref=doc(`businessApplications/${applicationId}`);
      await db.runTransaction(async tx=>{
        const current=await tx.get(ref), a=current.data();
        if(a?.status!=='pending') fail(409,'This application is not pending review.');
        await assertAccountActive(db, admin.uid, tx);
        await assertAccountActive(db, a.ownerUid, tx);
        if(a.ownerUid===admin.uid)fail(403,'An independent administrator must review your business.');
        if(details.expectedRevision && details.expectedRevision!==a.revision)fail(409,'This application changed. Review the latest submission.');
        const restaurantId=a.claimRestaurantId||applicationId;
        const restaurant=doc(`restaurants/${restaurantId}`);
        // New applications stay private until approval. A previously created
        // legacy listing keeps its ID and existing public content.
        const existing=await tx.get(restaurant);
        if(status==='approved'){
          const owner=await tx.get(doc(`users/${a.ownerUid}`));
          if (a.claimRestaurantId) {
            const recoveryId = await managementRecoveryId(db, tx, existing);
            const eligible = a.managementReviewId
              ? a.managementReviewId === recoveryId
              : isUnclaimed(existing.data());
            if (!eligible) fail(409,'This restaurant is no longer available to claim.');
          }
          if(!a.claimRestaurantId && existing.exists &&
            (existing.data().ownerUid!==a.ownerUid || isApprovedRestaurant(existing.data()))) fail(409,'This restaurant application no longer matches the listing.');
          if(owner.data()?.accountKind!=='business') fail(409,'The applicant no longer has a business account.');
        }
        const decision={status,note:details.publicReason,publicReason:details.publicReason,adminUid:admin.uid,decidedAt:FieldValue.serverTimestamp(),revision:a.revision};
        const eventId=queueVerificationEmails(tx,db,applicationId,{...a,...decision},status);
        tx.update(ref,decision);
        if(!a.claimRestaurantId){
          if(status==='approved'){
            const fields=['name','category','description','address','location','logoId','coverId','menuIds','hours'];
            const publicDetails=Object.fromEntries(fields.filter(key=>a[key]!=null).map(key=>[key,a[key]]));
            tx.set(restaurant,{
              ...publicDetails, contactComplete:!!a.email&&!!a.phone,
              listingKind:'managed', ownerUid:a.ownerUid, managerUids:[a.ownerUid],
              verificationStatus:status, updatedAt:FieldValue.serverTimestamp(),
            },{merge:true});
          } else if(existing.exists && existing.data().ownerUid===a.ownerUid && !isApprovedRestaurant(existing.data())){
            tx.update(restaurant,{verificationStatus:status,managerUids:[],updatedAt:FieldValue.serverTimestamp()});
          }
        } else if(status==='approved'){
          tx.update(restaurant,{
            listingKind:'managed',verificationStatus:status,ownerUid:a.ownerUid,
            managerUids:[a.ownerUid],updatedAt:FieldValue.serverTimestamp(),
            ...(a.managementReviewId ? { managementReviewRequired: FieldValue.delete() } : {}),
          });
          if (a.managementReviewId) {
            tx.update(managementReviewRef(db, restaurantId), {
              'accountClosure.status': 'resolved',
              'accountClosure.resolvedAt': FieldValue.serverTimestamp(),
            });
          }
        }
        tx.create(ref.collection('decisions').doc(eventId),decision);
        // Private notes are never on owner-readable documents or email snapshots.
        tx.create(doc(`businessVerificationAudit/${eventId}`),{applicationId,...decision,internalNotes:details.internalNotes});
        tx.set(doc(`users/${a.ownerUid}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
        tx.create(doc(`users/${a.ownerUid}/notifications/verification_${eventId}`),{
          type:'verification',actorName:'Dishcrave',recipientUid:a.ownerUid,
          targetType:'restaurant',targetId:restaurantId,targetName:a.name,status,note:decision.publicReason,
          read:false,createdAt:FieldValue.serverTimestamp(),
        });
      });
    },
    async editRestaurant(uid, rid, body) {
      id.parse(rid);
      const data=z.object({
        name:text(120).min(2).optional(),
        description:text(2000).optional(),
        hours:text(1000).optional(),
        publicEmail:text(200).refine(value=>value===''||z.email().safeParse(value).success).optional(),
        publicPhone:text(32).refine(value=>value===''||
          (/^\+?[0-9(). -]{6,31}$/.test(value)&&value.replace(/\D/g,'').length>=6)).optional(),
      }).strict().refine(data=>Object.keys(data).length>0).parse(body);
      return db.runTransaction(async tx=>{
        const ref=doc(`restaurants/${rid}`), current=await tx.get(ref);
        if(!canManageRestaurant(current.data(),uid)) fail(403,'Approved restaurant manager access required.');
        const {name,...fields}=data;
        const renamePending=name!==undefined && name!==current.get('name');
        if(renamePending){
          const request=doc(`restaurantRenameRequests/${rid}`);
          const previous=(await tx.get(request)).data();
          if(previous?.status!=='pending' || previous.proposedName!==name ||
              previous.requestedBy!==uid || previous.currentName!==current.get('name')){
            tx.set(request,{requestedBy:uid,currentName:current.get('name'),proposedName:name,
              revision:(previous?.revision??0)+1,status:'pending',createdAt:FieldValue.serverTimestamp()});
          }
        }
        if(Object.keys(fields).length) tx.update(ref,{...fields,updatedAt:FieldValue.serverTimestamp()});
        return {renamePending};
      });
    },
    async decideRename(admin,rid,body) {
      if(admin.admin!==true) fail(403,'Administrator authorization is required.');
      id.parse(rid);
      const {revision,status}=z.strictObject({revision:z.number().int().positive(),
        status:z.enum(['approved','rejected'])}).parse(body);
      const request=doc(`restaurantRenameRequests/${rid}`), ref=doc(`restaurants/${rid}`);
      return db.runTransaction(async tx=>{
        await assertAccountActive(db,admin.uid,tx);
        const [pending,restaurant]=await tx.getAll(request,ref);
        const proposal=pending.data(), current=restaurant.data();
        if(proposal?.status!=='pending'||proposal.revision!==revision) fail(409,'Request changed.');
        if(proposal.requestedBy===admin.uid||current?.ownerUid===admin.uid||
            current?.managerUids?.includes(admin.uid)) fail(403,'An independent administrator is required.');
        if(status==='approved'){
          if(!canManageRestaurant(current,proposal.requestedBy)||current.name!==proposal.currentName)
            fail(409,'Restaurant or membership changed.');
          await assertAccountActive(db,proposal.requestedBy,tx);
          const name=proposal.proposedName;
          const projection=authenticatedRestaurant(rid,{...current,name});
          if(!projection) fail(409,'Restaurant unavailable.');
          tx.update(ref,{name,updatedAt:FieldValue.serverTimestamp()});
          tx.set(doc(`publicRestaurants/${rid}`),projection);
        }
        const decision={status,adminUid:admin.uid,decidedAt:FieldValue.serverTimestamp()};
        tx.update(request,decision);
        tx.create(request.collection('decisions').doc(String(revision)),{...proposal,...decision});
        return {status};
      });
    },
    async saveRestaurant(uid,rid,selected) {
      id.parse(rid);if(typeof selected!=='boolean')fail(400,'Invalid save request.');
      const created = await db.runTransaction(async tx => {
        const restaurant = await tx.get(doc(`restaurants/${rid}`));
        if (selected && !isDiscoverableRestaurant(restaurant.data())) fail(404,'Restaurant unavailable.');
        const ref = doc(`users/${uid}/savedRestaurants/${rid}`);
        const old = await tx.get(ref);
        if (old.exists === selected) return false;
        if (selected) tx.set(ref, {createdAt:FieldValue.serverTimestamp()});
        else tx.delete(ref);
        return selected;
      });
      if (created) {
        try {
          await this.metric(uid, rid, 'saves');
        } catch {
          // The bookmark is committed. Never expose analytics errors as save failures.
          console.warn('Restaurant save metric unavailable');
        }
      }
    },
    async restaurantMenu(uid,rid,input,isAdmin=false) {
      id.parse(uid);id.parse(rid);
      const data=z.object({items:z.array(menuItemSchema).max(100),expectedRevision:z.number().int().min(0),requestId:id}).strict().parse(input);
      if(data.items.some(item=>item.schemaVersion===2&&item.reviewStatus!=='approved'))fail(400,'Approve each imported item before saving.');
      if(Buffer.byteLength(JSON.stringify(data.items))>700000)fail(413,'The menu is too large. Shorten source evidence or import fewer items.');
      if(new Set(data.items.map(item=>item.id)).size!==data.items.length)fail(400,'Duplicate menu items.');
      const hash=createHash('sha256').update(JSON.stringify(data.items)).digest('hex');
      return db.runTransaction(async tx=>{
        const ref=doc(`restaurants/${rid}`), snapshot=await tx.get(ref);
        if(!snapshot.exists)fail(404,'Restaurant unavailable.');
        const restaurant=snapshot.data();
        if(!canManageRestaurant(restaurant,uid)&&isAdmin!==true)fail(403,'Only approved restaurant managers can update this menu.');
        const revision=restaurant.menuVersion||0;
        if(restaurant.lastMenuRequest?.id===data.requestId){
          if(restaurant.lastMenuRequest.hash!==hash)fail(409,'Start a new save for changed menu items.');
          return {saved:true,revision};
        }
        if(revision!==data.expectedRevision)fail(409,'This menu changed on another device. Reopen the menu before saving.');
        tx.update(ref,{menuItems:data.items,menuVersion:revision+1,menuUpdatedAt:FieldValue.serverTimestamp(),menuUpdatedBy:uid,lastMenuRequest:{id:data.requestId,hash}});
        return {saved:true,revision:revision+1};
      });
    },
    async restaurantMedia(uid,rid,media,prepareMedia) {
      id.parse(rid);
      const data=restaurantMediaSchema.parse(media);
      await db.runTransaction(async tx=>{const ref=doc(`restaurants/${rid}`), current=await tx.get(ref);
        if(!canManageRestaurant(current.data(),uid))fail(403,'Approved restaurant manager access required.');
        await prepareMedia?.(current.data());
        tx.update(ref,{...data,updatedAt:FieldValue.serverTimestamp()});
      });
    },
    async review(uid,rid,body) {
      id.parse(rid);
      const data=z.object({
        rating:reviewRating,
        text:text(2000).min(1),
        details: reviewDetailsSchema.optional(),
        authorRestaurantId:optionalBusinessActor,
      }).strict().parse(body);
      await db.runTransaction(async tx=>{
        const review=doc(`restaurants/${rid}/reviews/${uid}`);
        const [r,user,previous]=await Promise.all([tx.get(doc(`restaurants/${rid}`)),tx.get(doc(`users/${uid}`)),tx.get(review)]);
        if(!isDiscoverableRestaurant(r.data())||!user.exists)fail(404,'Restaurant unavailable.');
        await assertAccountActive(db, uid, tx);
        await assertContentWritable(db, tx, review);
        if((r.data().managerUids||[]).includes(uid)||r.data().ownerUid===uid)fail(403,'You cannot review your own restaurant.');
        if (previous.exists && (previous.get('uid') ?? uid) !== uid) fail(403,'Only the original author may edit a review.');
        const formerActor=previous.data()?.authorRestaurantId;
        if (formerActor && data.authorRestaurantId!=null && formerActor!==data.authorRestaurantId) fail(409,'The review author cannot change.');
        const authorRestaurantId=await resolveBusinessActor(db,tx,uid,user.data(),formerActor??data.authorRestaurantId);
        if (previous.exists && (formerActor ?? null) !== authorRestaurantId) fail(409,'The review author cannot change.');
        const managers=!previous.exists && isApprovedRestaurant(r.data()) ? await eligibleNotificationRecipients(
          db, tx, uid, r.data().managerUids || [], 'reviews',
        ) : [];
        const notices=await Promise.all(managers.map(manager=>tx.get(doc(`users/${manager}/notifications/review_${rid}_${uid}`))));
        const nextReview = {
          rating:data.rating,text:data.text,uid,
          ...(authorRestaurantId ? {authorRestaurantId} : {name:user.data().displayName||'Food lover'}),
          createdAt:previous.get('createdAt') ?? FieldValue.serverTimestamp(),
          ...(previous.exists ? { updatedAt: FieldValue.serverTimestamp() } : {}),
          ...(data.details !== undefined || previous.get('details') !== undefined
            ? { details: data.details ?? previous.get('details') } : {}),
        };
        const saveRating = await planRatingChange(db, tx, r, [previous.data()], [nextReview]);
        saveRating();
        tx.set(review, nextReview);
        for(const [index,manager] of managers.entries()){
          if(!notices[index].exists||notices[index].data().read===true)tx.set(doc(`users/${manager}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
          tx.set(doc(`users/${manager}/notifications/review_${rid}_${uid}`),{
            type:'reviews',actorUid:uid,
            ...(authorRestaurantId ? {actorRestaurantId:authorRestaurantId} : {actorName:user.data().displayName||'Food lover',actorHandle:user.data().handle||''}),
            recipientUid:manager,targetType:'restaurant',targetId:rid,targetRestaurantId:rid,read:false,createdAt:FieldValue.serverTimestamp(),
          });
        }
      });
    },
    async deleteReview(uid, rid) {
      id.parse(rid);
      await db.runTransaction(async tx => {
        const restaurant = doc(`restaurants/${rid}`);
        const ref = restaurant.collection('reviews').doc(uid);
        const [listing, current] = await tx.getAll(restaurant, ref);
        if (!current.exists) return;
        if ((current.get('uid') ?? uid) !== uid) fail(403, 'Only the original author may delete a review.');
        await assertAccountActive(db, uid, tx);
        await assertContentWritable(db, tx, ref);
        const actor = current.get('authorRestaurantId');
        if (actor != null) await resolveBusinessActor(db, tx, uid, null, actor);
        const saveRating = await planRatingChange(db, tx, listing, [current.data()]);
        saveRating();
        tx.delete(ref);
      });
    },
    async metric(uid,rid,kind) {
      id.parse(rid);
      if(!['views','saves','directions'].includes(kind)) fail(400,'Invalid metric.');
      const day=new Date().toISOString().slice(0,10), key=createHash('sha256').update(`${uid}:${kind}:${day}`).digest('hex');
      await db.runTransaction(async tx=>{
        const restaurant=await tx.get(doc(`restaurants/${rid}`));
        if(!isAvailableRestaurant(restaurant.data())) fail(404,'Restaurant unavailable.');
        if(canManageRestaurant(restaurant.data(),uid)) return;
        const event=doc(`restaurants/${rid}/metricEvents/${key}`), old=await tx.get(event);
        if(old.exists) return;
        tx.create(event,{kind,uid,createdAt:FieldValue.serverTimestamp()});
        tx.set(doc(`restaurants/${rid}/dailyMetrics/${day}`),{[kind]:FieldValue.increment(1),day},{merge:true});
      });
    },
  };
}

