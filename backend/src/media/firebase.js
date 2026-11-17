import { initializeApp, cert, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { readFile } from 'node:fs/promises';
import { MediaError } from './config.js';
import { itemReviewService } from './item_reviews.js';
import { socialServices } from './social.js';
import { assertEditable } from './post_permissions.js';
export async function firebaseServices(env = process.env) {
  const projectId = env.FIREBASE_PROJECT_ID || 'dishcrave-app';
  if (projectId !== 'dishcrave-app') throw new Error('Expected Firebase project dishcrave-app');
  const credential = env.FIREBASE_SERVICE_ACCOUNT_PATH
    ? cert(JSON.parse(await readFile(env.FIREBASE_SERVICE_ACCOUNT_PATH, 'utf8')))
    : applicationDefault();
  // Fail startup instead of accepting uploads when credentials are unusable.
  await credential.getAccessToken();
  const app = initializeApp({ credential, projectId }, 'local-media');
  const firestore = getFirestore(app);
  const resolveUser=async uid=>{try{return await getAuth(app).getUser(uid);}catch(error){if(error.code==='auth/user-not-found')return null;throw error;}};
  return {
    resolveUser,
    itemReview: itemReviewService(firestore),
    social: socialServices(firestore,async uid=>{const u=await resolveUser(uid);return !!u&&!u.disabled;},{resolveUser,adminUids:(env.BUSINESS_ADMIN_UIDS||'').split(',').map(v=>v.trim()).filter(Boolean)}),
    async setAvatar(uid, mediaId) {
      const ref = firestore.collection('publicProfiles').doc(uid);
      await ref.set({avatarId:mediaId, updatedAt:FieldValue.serverTimestamp()}, {merge:true});
    },
    async getAvatar(uid) { return (await firestore.collection('publicProfiles').doc(uid).get()).data()?.avatarId; },
    async verify(token) {
      try { return await getAuth(app).verifyIdToken(token, true); }
      catch { throw new MediaError(401, 'Sign in again to continue.'); }
    },
    async getPost(id) { const doc = await firestore.collection('posts').doc(id).get(); return doc.exists ? doc.data() : null; },
    async publish(id, data) {
      const ref = firestore.collection('posts').doc(id);
      return firestore.runTransaction(async tx => {
        const existing = await tx.get(ref);
        if (existing.exists) {
          if (existing.data().authorUid !== data.authorUid || existing.data().publishKey !== data.publishKey) throw new MediaError(409, 'This post ID has already been published.');
          return existing.data();
        }
        const profile = await tx.get(firestore.collection('users').doc(data.authorUid));
        const restaurant=data.businessRestaurantId?await tx.get(firestore.doc(`restaurants/${data.businessRestaurantId}`)):null;
        if(data.businessRestaurantId&&!restaurant.exists)throw new MediaError(404,'Restaurant unavailable.');
        if(data.businessMenuItemId && !(restaurant?.data()?.menuItems||[]).some(item=>item.id===data.businessMenuItemId))throw new MediaError(400,'Choose an item from this restaurant menu.');
        const p = profile.data();
        const post = { ...data, revision:0, authorName: String(p?.displayName || 'Food lover').slice(0,120), authorHandle: String(p?.handle || '').slice(0,64), createdAt: FieldValue.serverTimestamp() };
        tx.create(ref, post);
        for(const manager of restaurant?.data()?.managerUids||[]){
          if(manager===data.authorUid)continue;
          tx.set(firestore.doc(`users/${manager}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
          tx.create(firestore.doc(`users/${manager}/notifications/mention_${id}`),{type:'mentions',actorUid:data.authorUid,actorName:p?.displayName||'Food lover',actorHandle:p?.handle||'',recipientUid:manager,targetType:'post',targetId:id,targetName:restaurant.data().name,post:id,read:false,createdAt:FieldValue.serverTimestamp()});
        }
        return post;
      });
    },
    async publicProfile(uid) {
      try { await getAuth(app).getUser(uid); } catch { throw new MediaError(404,'This account is no longer available.'); }
      const p=(await firestore.collection('users').doc(uid).get()).data();
      if(!p) throw new MediaError(404,'This profile is not available.');
      return {uid, name:p.displayName || 'Food lover',handle:p.handle || '',bio:p.accountKind==='business' ? p.draft?.businessBio || '' : p.draft?.bio || ''};
    },
    async editPost(id, uid, metadata) {
      const ref = firestore.collection('posts').doc(id);
      await firestore.runTransaction(async tx => {
        const snapshot = await tx.get(ref); const post = snapshot.data();
        assertEditable(post,uid);
        const {expectedRevision,...changes}=metadata;
        if(changes.businessRestaurantId){const restaurant=await tx.get(firestore.doc(`restaurants/${changes.businessRestaurantId}`));if(!restaurant.exists)throw new MediaError(404,'Restaurant unavailable.');if(changes.businessMenuItemId&&!(restaurant.data()?.menuItems||[]).some(i=>i.id===changes.businessMenuItemId))throw new MediaError(400,'Choose an item from this restaurant menu.');}else if(changes.businessMenuItemId)throw new MediaError(400,'Choose a restaurant for this menu item.');
        if(expectedRevision !== (post.revision || 0)) throw new MediaError(409,'This post changed on another device. Copy your changes, then reopen the latest version.');
        tx.update(ref, {...changes, revision:(post.revision || 0)+1, editedAt:FieldValue.serverTimestamp()});
      });
    },
    async deletePost(id, uid) {
      const ref = firestore.collection('posts').doc(id);
      await firestore.runTransaction(async tx => {
        const post = await tx.get(ref);
        if (post.exists && post.data().authorUid !== uid) throw new MediaError(403, 'Only the author can delete this post.');
        tx.delete(ref);
      });
      await firestore.recursiveDelete(ref);
      const interactions=await firestore.collection('postInteractions').where('postId','==',id).get();
      for(const doc of interactions.docs) await doc.ref.delete();
    },
  };
}
