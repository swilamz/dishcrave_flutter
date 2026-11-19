import { FieldValue } from 'firebase-admin/firestore';
import { createHash } from 'node:crypto';
import { z } from 'zod';
import { MediaError } from './config.js';
import { queueVerificationEmails } from './verification_emails.js';
import { menuItemSchema } from './menu_schema.js';
export { deliverBusinessEmails } from './verification_emails.js';
const id = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
const text = max => z.string().trim().max(max);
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
const isUnclaimed = r => r?.listingKind==='unclaimed' &&
  r.verificationStatus==='unclaimed' && r.ownerUid==null &&
  Array.isArray(r.managerUids) && r.managerUids.length===0;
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
  return {
    db,
    async follow(uid, type, target, selected) {
      id.parse(uid); id.parse(target);
      if (!['user','restaurant'].includes(type) || typeof selected !== 'boolean') fail(400,'Invalid follow request.');
      if (type === 'user' && uid === target) fail(403,'You cannot follow yourself.');
      if(type==='user'&&selected&&accountExists&&!(await accountExists(target)))fail(404,'This account is no longer available.');
      const root = type === 'user' ? `users/${target}` : `restaurants/${target}`;
      const edge = doc(`users/${uid}/${type === 'user' ? 'following' : 'followingRestaurants'}/${target}`);
      const reverse = doc(`${root}/followers/${uid}`);
      return db.runTransaction(async tx => {
        const [actor, recipient, relation] = await Promise.all([tx.get(doc(`users/${uid}`)),tx.get(doc(root)),tx.get(edge)]);
        if (!actor.exists || !recipient.exists) fail(404,'This account or restaurant is unavailable.');
        const managers = type === 'user' ? [target] : (recipient.data().managerUids || []);
        if (managers.includes(uid)) fail(403,'You cannot follow your own restaurant.');
        const eventId = createHash('sha256').update(`${type}:${target}:${uid}`).digest('hex');
        const notices = await Promise.all(managers.map(manager => tx.get(doc(`users/${manager}/notifications/${eventId}`))));
        if (relation.exists === selected) return {following:selected};
        const profile = actor.data();
        if (selected) {
          tx.create(edge,{createdAt:FieldValue.serverTimestamp()});
          tx.set(reverse,{createdAt:FieldValue.serverTimestamp()});
          managers.forEach((manager,i) => {
            const last = notices[i].data()?.createdAt?.toMillis() || 0;
            if (Date.now()-last < 86400000) return;
            if(!notices[i].exists||notices[i].data().read===true)tx.set(doc(`users/${manager}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
            tx.set(doc(`users/${manager}/notifications/${eventId}`),{
              type:'followers',actorUid:uid,actorName:profile.displayName || 'Food lover',actorHandle:profile.handle || '',
              recipientUid:manager,targetType:type,targetId:target,targetName:type==='restaurant'?recipient.data().name:'',
              relatedFollowId:edge.path,createdAt:FieldValue.serverTimestamp(),read:false,
            });
          });
        } else { tx.delete(edge); tx.delete(reverse); }
        const delta = selected?1:-1;
        tx.set(doc(`publicProfiles/${uid}`),{[type==='user'?'followingCount':'restaurantFollowingCount']:FieldValue.increment(delta)},{merge:true});
        tx.set(doc(type==='user'?`publicProfiles/${target}`:root),{followerCount:FieldValue.increment(delta)},{merge:true});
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
        const status = submit?'pending':'draft';
        const revision = (old.data()?.revision || 0)+1;
        const application={...data,ownerUid:uid,status,revision,submissionHash,submittedAt:submit?FieldValue.serverTimestamp():null,updatedAt:FieldValue.serverTimestamp()};
        tx.set(ref,application);
        if(submit){
          tx.set(doc(`restaurants/${uid}`),{
            name:data.name,category:data.category,description:data.description,address:data.address,location:data.location,
            logoId:data.logoId,coverId:data.coverId,menuIds:data.menuIds,hours:data.hours,contactComplete:!!data.email&&!!data.phone,
            ownerUid:uid,managerUids:[uid],verificationStatus:status,updatedAt:FieldValue.serverTimestamp(),
          },{merge:true});
          notifySubmission(tx,application,uid,admins);
        }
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
        if(user.data()?.accountKind!=='business') fail(403,'A business account is required.');
        if(old.data()?.status==='pending'){
          if(old.data().claimRestaurantId===restaurantId && old.data().submissionHash===submissionHash){
            return {id:uid,status:'pending'};
          }
          fail(409,'Your application has already been submitted.');
        }
        if(old.data()?.status==='approved' || own.exists) fail(409,'Your account already has a business listing.');
        const r=target.data();
        if(!isUnclaimed(r)) fail(409,'This restaurant is no longer available to claim.');
        const application={
          ownerUid:uid,claimRestaurantId:restaurantId,name:r.name,
          category:r.category||'',address:r.address||'',location:r.location||'',
          applicant,evidence,status:'pending',revision:(old.data()?.revision||0)+1,
          submissionHash,submittedAt:FieldValue.serverTimestamp(),updatedAt:FieldValue.serverTimestamp(),
        };
        tx.set(ref,application);
        notifySubmission(tx,application,restaurantId,admins);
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
        if(a.ownerUid===admin.uid)fail(403,'An independent administrator must review your business.');
        if(details.expectedRevision && details.expectedRevision!==a.revision)fail(409,'This application changed. Review the latest submission.');
        const restaurantId=a.claimRestaurantId||applicationId;
        const restaurant=doc(`restaurants/${restaurantId}`);
        if(a.claimRestaurantId && status==='approved'){
          const [existing,owner]=await Promise.all([
            tx.get(restaurant),tx.get(doc(`users/${a.ownerUid}`)),
          ]);
          if(!isUnclaimed(existing.data())) fail(409,'This restaurant is no longer available to claim.');
          if(owner.data()?.accountKind!=='business') fail(409,'The applicant no longer has a business account.');
        }
        const decision={status,note:details.publicReason,publicReason:details.publicReason,adminUid:admin.uid,decidedAt:FieldValue.serverTimestamp(),revision:a.revision};
        const eventId=queueVerificationEmails(tx,db,applicationId,{...a,...decision},status);
        tx.update(ref,decision);
        if(!a.claimRestaurantId){
          tx.update(restaurant,{verificationStatus:status});
        } else if(status==='approved'){
          tx.update(restaurant,{
            listingKind:'managed',verificationStatus:status,ownerUid:a.ownerUid,
            managerUids:[a.ownerUid],updatedAt:FieldValue.serverTimestamp(),
          });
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
      const data=z.object({name:text(120).min(2),description:text(2000),hours:text(1000)}).strict().parse(body);
      await db.runTransaction(async tx=>{
        const ref=doc(`restaurants/${rid}`), current=await tx.get(ref);
        if(!current.data()?.managerUids?.includes(uid)) fail(403,'Restaurant manager access required.');
        // A renamed business requires a fresh verification decision.
        if(data.name!==current.data().name) fail(409,'Contact an administrator to change the verified business name.');
        tx.update(ref,{...data,updatedAt:FieldValue.serverTimestamp()});
      });
    },
    async saveRestaurant(uid,rid,selected) {
      id.parse(rid);if(typeof selected!=='boolean')fail(400,'Invalid save request.');
      await db.runTransaction(async tx=>{const restaurant=await tx.get(doc(`restaurants/${rid}`));if(!restaurant.exists)fail(404,'Restaurant unavailable.');
        const ref=doc(`users/${uid}/savedRestaurants/${rid}`),old=await tx.get(ref);
        if(old.exists===selected)return;
        if(selected)tx.set(ref,{createdAt:FieldValue.serverTimestamp()});else tx.delete(ref);
      });
      if(selected)await this.metric(uid,rid,'saves');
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
        if(!(restaurant.managerUids||[]).includes(uid)&&isAdmin!==true)fail(403,'Only restaurant managers can update this menu.');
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
    async restaurantMedia(uid,rid,media) {
      const data=z.object({logoId:z.string().uuid(),coverId:z.string().uuid(),menuIds:z.array(z.string().uuid()).max(6),photoIds:z.array(z.string().uuid()).max(6)}).strict().parse(media);
      await db.runTransaction(async tx=>{const ref=doc(`restaurants/${rid}`), current=await tx.get(ref);
        if(!current.data()?.managerUids?.includes(uid))fail(403,'Restaurant manager access required.');
        tx.update(ref,{...data,updatedAt:FieldValue.serverTimestamp()});
      });
    },
    async review(uid,rid,body) {
      id.parse(rid);
      const data=z.object({rating:z.number().int().min(1).max(5),text:text(2000).min(1)}).strict().parse(body);
      await db.runTransaction(async tx=>{
        const [r,user]=await Promise.all([tx.get(doc(`restaurants/${rid}`)),tx.get(doc(`users/${uid}`))]);
        if(!r.exists||!user.exists)fail(404,'Restaurant unavailable.');
        if(r.data().managerUids.includes(uid))fail(403,'You cannot review your own restaurant.');
        const notices=await Promise.all(r.data().managerUids.map(manager=>tx.get(doc(`users/${manager}/notifications/review_${rid}_${uid}`))));
        tx.set(doc(`restaurants/${rid}/reviews/${uid}`),{...data,uid,name:user.data().displayName,createdAt:FieldValue.serverTimestamp()});
        for(const [index,manager] of r.data().managerUids.entries()){
          if(!notices[index].exists||notices[index].data().read===true)tx.set(doc(`users/${manager}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
          tx.set(doc(`users/${manager}/notifications/review_${rid}_${uid}`),{type:'reviews',actorUid:uid,actorName:user.data().displayName,actorHandle:user.data().handle||'',recipientUid:manager,targetType:'restaurant',targetId:rid,targetName:r.data().name,read:false,createdAt:FieldValue.serverTimestamp()});
        }
      });
    },
    async metric(uid,rid,kind) {
      id.parse(rid);
      if(!['views','saves','directions'].includes(kind)) fail(400,'Invalid metric.');
      const day=new Date().toISOString().slice(0,10), key=createHash('sha256').update(`${uid}:${kind}:${day}`).digest('hex');
      await db.runTransaction(async tx=>{
        const restaurant=await tx.get(doc(`restaurants/${rid}`));
        if(!restaurant.exists) fail(404,'Restaurant unavailable.');
        if(restaurant.data().managerUids.includes(uid)) return;
        const event=doc(`restaurants/${rid}/metricEvents/${key}`), old=await tx.get(event);
        if(old.exists) return;
        tx.create(event,{kind,uid,createdAt:FieldValue.serverTimestamp()});
        tx.set(doc(`restaurants/${rid}/dailyMetrics/${day}`),{[kind]:FieldValue.increment(1),day},{merge:true});
      });
    },
  };
}

