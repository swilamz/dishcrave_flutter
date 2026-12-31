import { passportService } from './passport.js';
import { setTimeout as delay } from 'node:timers/promises';
import { communitySearch } from './community_search.js';
import { communityReads } from './community_reads.js';
import { profileHandles } from './profile_handles.js';
import { dishPickService } from './dish_pick.js';
import { initializeApp, cert, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { readFile } from 'node:fs/promises';
import { MediaError } from './config.js';
import { tasteService } from './taste_match.js';
import { itemReviewService } from './item_reviews.js';
import { customerReviewSummary } from './review_summary.js';
import { socialServices } from './social.js';
import { assertEditable } from './post_permissions.js';
import { initialEngagement, postEngagementServices } from './post_engagement.js';
import { moderationReportService } from './moderation_reports.js';
import { moderationCases } from './moderation_cases.js';
import { publicDiscoveryService } from './public_discovery.js';
import { restaurantCollections } from './restaurant_collections.js';
import { assertContentWritable } from './moderation_state.js';
import { accountClosureService, isAccountClosing } from './account_closure.js';
import { blockService, eligibleNotificationRecipients, hasPersonalBlock } from './blocks.js';
import { canManageRestaurant, isDiscoverableRestaurant, managedRestaurantIds, resolveBusinessActor } from './business_identity.js';

export function mediaFirebaseTarget(env) {
  const projectId = env.FIREBASE_PROJECT_ID || 'dishcrave-app';
  const authHost = env.FIREBASE_AUTH_EMULATOR_HOST;
  const firestoreHost = env.FIRESTORE_EMULATOR_HOST;
  if (authHost || firestoreHost) {
    const loopback = /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/;
    if (!/^demo-dishcrave(?:-[a-z0-9]+)*$/.test(projectId) ||
        !loopback.test(authHost ?? '') || !loopback.test(firestoreHost ?? '')) {
      throw new Error('Firebase emulators require a local demo-dishcrave project and both loopback hosts');
    }
    return { projectId, emulated: true };
  }
  if (projectId !== 'dishcrave-app' && (!/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(projectId) ||
      projectId.startsWith('demo-') || projectId !== env.FIREBASE_STAGING_PROJECT_ID)) {
    throw new Error('Set an explicit FIREBASE_STAGING_PROJECT_ID for a non-production Firebase project');
  }
  return { projectId, emulated: false };
}

export async function firebaseServices(env = process.env) {
  const { projectId, emulated } = mediaFirebaseTarget(env);
  if (emulated) {
    const app = initializeApp({ projectId }, 'local-media');
    return firestoreServices(getFirestore(app), getAuth(app));
  }
  const credential = env.FIREBASE_SERVICE_ACCOUNT_PATH
    ? cert(JSON.parse(await readFile(env.FIREBASE_SERVICE_ACCOUNT_PATH, 'utf8')))
    : applicationDefault();
  // Fail startup instead of accepting uploads when credentials are unusable.
  await credential.getAccessToken();
  const app = initializeApp({ credential, projectId }, 'local-media');
  return firestoreServices(getFirestore(app), getAuth(app), {
    adminUids: (env.BUSINESS_ADMIN_UIDS||'').split(',').map(v=>v.trim()).filter(Boolean),
  });
}

// Only retry read-only Auth transport failures. Never reuse a previous decision,
// skip revocation checks, or replay an authenticated action.
const transientAuthErrors = new Set([
  'app/unable-to-parse-response', 'app/network-error', 'app/network-timeout',
  'auth/network-request-failed',
]);

export async function authReadWithRetry(read) {
  try {
    return await read();
  } catch (error) {
    if (!transientAuthErrors.has(error?.code)) throw error;
    await delay(200 + Math.floor(Math.random() * 200));
    return read();
  }
}

export function firestoreServices(firestore, auth, {adminUids=[]} = {}) {
  const resolveUser=async uid=>{try{return await auth.getUser(uid);}catch(error){if(error.code==='auth/user-not-found')return null;throw error;}};
  const profiles = firestore.collection('publicProfiles');
  const users = firestore.collection('users');
  async function getAvatar(uid) {
    return (await profiles.doc(uid).get()).data()?.avatarId;
  }
  async function readBusinessAccess(transaction, post) {
    if (!post?.authorRestaurantId) return null;
    return (await transaction.get(firestore.doc(`restaurants/${post.authorRestaurantId}`))).data();
  }
  function assertBusinessStoryRestaurant(metadata, authorId) {
    const tag = metadata.businessRestaurantId ?? null;
    if (authorId && ((tag !== null && tag !== authorId) || metadata.restaurantId != null)) {
      throw new MediaError(400, 'Business stories can only promote their publishing restaurant.', 'business_story_restaurant_mismatch');
    }
  }
  async function validateStoryAssociation(tx, metadata, authorId, business) {
    const tag = metadata.businessRestaurantId ?? null;
    const itemId = metadata.businessMenuItemId ?? null;
    assertBusinessStoryRestaurant(metadata, authorId);
    const tagged = !authorId && tag ? (await tx.get(firestore.doc(`restaurants/${tag}`))).data() : null;
    if (!authorId && tag && !isDiscoverableRestaurant(tagged)) {
      throw new MediaError(404, 'Restaurant unavailable.');
    }
    const menu = (authorId ? business : tagged)?.menuItems;
    if (itemId !== null && !(Array.isArray(menu) && menu.some(item => item?.id === itemId && item.reviewStatus !== 'pending'))) {
      throw new MediaError(400, 'Choose an item from this restaurant menu.', 'story_menu_item_unavailable');
    }
    if (!authorId) return { fields: { businessRestaurantId: tag, businessMenuItemId: itemId }, tagged };
    const text = key => typeof business[key] === 'string' ? business[key].trim() : '';
    const location = text('address') || text('location') || [text('branch'), text('city')].filter(Boolean).join(', ');
    return {
      fields: { businessRestaurantId: null, businessMenuItemId: itemId, restaurantId: null, location },
      tagged: null,
    };
  }
  const taste = tasteService(firestore, {
    getUsers: ids => authReadWithRetry(() => auth.getUsers(ids)),
  });
  return {
    resolveUser,
    community: communityReads(firestore),
    search: communitySearch(firestore, auth),
    profileHandles: profileHandles(firestore),
    accountClosureWorkerContext: { db: firestore, auth },
    taste,
    passport: passportService(firestore),
    dishPick: dishPickService(firestore, taste),
    itemReview: itemReviewService(firestore),
    reviewSummary: (restaurantId, itemId) => customerReviewSummary(firestore, restaurantId, itemId),
    engagement: postEngagementServices(firestore),
    moderationReports: moderationReportService(firestore, { resolveUser }),
    moderationCases: moderationCases(firestore),
    publicDiscovery: publicDiscoveryService(firestore),
    restaurantCollections: restaurantCollections(firestore),
    blocks: blockService(firestore),
    accountClosure: accountClosureService(firestore, auth),
    social: socialServices(firestore,async uid=>{const u=await resolveUser(uid);return !!u&&!u.disabled;},{resolveUser,adminUids}),
    async setAvatar(uid, mediaId) {
      await firestore.runTransaction(async tx=>{
        const account=await tx.get(users.doc(uid));
        if(account.data()?.accountKind==='business') {
          throw new MediaError(403,'Change your restaurant picture in business settings.');
        }
        tx.set(profiles.doc(uid),{avatarId:mediaId, updatedAt:FieldValue.serverTimestamp()}, {merge:true});
      });
    },
    getAvatar,
    async getPublicAvatar(uid, viewerUid) {
      const account = await users.doc(uid).get();
      if (account.data()?.accountKind==='business' || await isAccountClosing(firestore, uid) ||
          (viewerUid && await hasPersonalBlock(firestore, firestore, viewerUid, uid))) return null;
      return getAvatar(uid);
    },
    async verify(token) {
      try { return await authReadWithRetry(() => auth.verifyIdToken(token, true)); }
      catch (err) {
        const raw = typeof err?.code === 'string' || typeof err?.code === 'number' ? String(err.code) : 'verify_failed';
        const code = /^[a-z0-9_/-]{1,48}$/i.test(raw) ? raw : 'verify_failed';
        const invalidToken = new Set([
          'auth/id-token-expired',
          'auth/id-token-revoked',
          'auth/invalid-id-token',
          'auth/argument-error',
          'auth/user-disabled',
          'auth/user-not-found',
          'auth/invalid-user-token',
        ]);
        if (invalidToken.has(code)) {
          throw new MediaError(401, 'Sign in again to continue.', code);
        }
        throw new MediaError(503, 'Authentication check is temporarily unavailable. Please retry.', code);
      }
    },
    async getPost(id, viewerUid) {
      const post = (await firestore.collection('posts').doc(id).get()).data();
      if (!post) return null;
      if (viewerUid && !post.authorRestaurantId && (!post.authorUid ||
          await isAccountClosing(firestore,post.authorUid) ||
          await hasPersonalBlock(firestore,firestore,viewerUid,post.authorUid))) return null;
      return post;
    },
    async assertPostWritable(id) {
      await assertContentWritable(firestore, firestore, firestore.collection('posts').doc(id));
    },
    async publish(id, data) {
      const ref = firestore.collection('posts').doc(id);
      return firestore.runTransaction(async tx => {
        await assertContentWritable(firestore, tx, ref);
        const existing = await tx.get(ref);
        if (existing.exists) {
          if (existing.data().authorUid !== data.authorUid || existing.data().publishKey !== data.publishKey) throw new MediaError(409, 'This post ID has already been published.');
          if (data.authorRestaurantId !== undefined &&
              (existing.data().authorRestaurantId ?? null) !== data.authorRestaurantId) {
            throw new MediaError(409, 'This post was published under a different identity.');
          }
          if (existing.data().authorRestaurantId) {
            const business = await readBusinessAccess(tx, existing.data());
            if (!canManageRestaurant(business, data.authorUid)) throw new MediaError(403,'Approved restaurant manager access required.');
            assertBusinessStoryRestaurant(data, existing.data().authorRestaurantId);
          }
          return existing.data();
        }
        const profile = await tx.get(users.doc(data.authorUid));
        const p = profile.data();
        const {authorRestaurantId:requestedId, ...content}=data;
        if (requestedId === null && p?.accountKind === 'business') {
          throw new MediaError(403, 'Select an approved restaurant to continue.');
        }
        const authorRestaurantId=await resolveBusinessActor(firestore,tx,data.authorUid,p,requestedId);
        const business = await readBusinessAccess(tx, { authorRestaurantId });
        const { fields, tagged: listing } = await validateStoryAssociation(tx, content, authorRestaurantId, business);
        const identity=authorRestaurantId
          ? {authorRestaurantId}
          : {authorName:String(p?.displayName || 'Food lover').slice(0,120),authorHandle:String(p?.handle || '').slice(0,64)};
        const managers = await eligibleNotificationRecipients(firestore, tx, data.authorUid,
          (listing?.managerUids || []).filter(manager => canManageRestaurant(listing, manager)), 'mentions');
        const post = {...content,...fields,...identity,revision:0,createdAt:FieldValue.serverTimestamp()};
        tx.create(ref, post);
        tx.create(ref.collection('engagement').doc('summary'),initialEngagement);
        for(const manager of managers){
          tx.set(firestore.doc(`users/${manager}/socialCounters/notifications`),{unread:FieldValue.increment(1)},{merge:true});
          tx.create(firestore.doc(`users/${manager}/notifications/mention_${id}`),{
            type:'mentions',actorUid:data.authorUid,
            ...(authorRestaurantId ? {actorRestaurantId:authorRestaurantId} : {actorName:p?.displayName||'Food lover',actorHandle:p?.handle||''}),
            recipientUid:manager,targetType:'post',targetId:id,targetRestaurantId:fields.businessRestaurantId,post:id,read:false,createdAt:FieldValue.serverTimestamp(),
          });
        }
        return post;
      });
    },
    async publicProfile(uid, viewerUid) {
      if (typeof uid !== 'string' || !uid || uid.length>128 || uid.includes('/')) throw new MediaError(404,'This profile is not available.');
      const account=await resolveUser(uid);
      if(!account||account.disabled||await isAccountClosing(firestore,uid))throw new MediaError(404,'This account is no longer available.');
      const p=(await users.doc(uid).get()).data();
      if(!p) throw new MediaError(404,'This profile is not available.');
      if(p.accountKind==='business'){
        const ids=await managedRestaurantIds(firestore,uid);
        if(ids.length!==1)throw new MediaError(404,'This profile is not available.');
        return {restaurantId:ids[0]};
      }
      if (viewerUid && await hasPersonalBlock(firestore, firestore, viewerUid, uid)) {
        throw new MediaError(404, 'This profile is not available.');
      }
      return {uid,name:p.displayName||'Food lover',handle:p.handle||'',bio:p.draft?.bio||''};
    },
    async editPost(id, uid, metadata) {
      const ref = firestore.collection('posts').doc(id);
      await firestore.runTransaction(async tx => {
        await assertContentWritable(firestore, tx, ref);
        const snapshot = await tx.get(ref); const post = snapshot.data();
        const business = await readBusinessAccess(tx, post);
        assertEditable(post,uid,Date.now(),business);
        const {expectedRevision,authorRestaurantId,...changes}=metadata;
        if(authorRestaurantId!==undefined)throw new MediaError(400,'The post author cannot change.');
        if(expectedRevision !== (post.revision || 0)) throw new MediaError(409,'This post changed on another device. Copy your changes, then reopen the latest version.');
        // An edit must explicitly clear a legacy cross-restaurant tag. Missing
        // fields on older clients cannot implicitly approve or remove it.
        const association = {
          restaurantId: changes.restaurantId === undefined ? post.restaurantId : changes.restaurantId,
          businessRestaurantId: changes.businessRestaurantId === undefined ? post.businessRestaurantId : changes.businessRestaurantId,
          businessMenuItemId: changes.businessMenuItemId === undefined ? post.businessMenuItemId : changes.businessMenuItemId,
        };
        const { fields } = await validateStoryAssociation(tx, association, post.authorRestaurantId, business);
        // A legacy product was selected in the context of the old restaurant.
        // Clearing that tag must not reinterpret an identical item ID as a
        // product from the author restaurant without an explicit selection.
        if (post.authorRestaurantId && post.businessMenuItemId != null &&
            (post.restaurantId != null || (post.businessRestaurantId != null && post.businessRestaurantId !== post.authorRestaurantId)) &&
            changes.businessMenuItemId === undefined) {
          throw new MediaError(400, 'Choose an item from this restaurant menu.', 'story_menu_item_unavailable');
        }
        tx.update(ref, {...changes,...fields, revision:(post.revision || 0)+1, editedAt:FieldValue.serverTimestamp()});
      });
    },
    async deletePost(id, uid) {
      const ref = firestore.collection('posts').doc(id);
      const deleted=await firestore.runTransaction(async tx => {
        await assertContentWritable(firestore, tx, ref);
        const post=(await tx.get(ref)).data();
        if(!post)return null;
        if(post.authorRestaurantId) {
          if(!canManageRestaurant(await readBusinessAccess(tx,post),uid)) throw new MediaError(403,'Approved restaurant manager access required.');
        } else if(post.authorUid!==uid) throw new MediaError(403,'Only the author can delete this post.');
        tx.delete(ref);
        return post;
      });
      if(!deleted)return null;
      await firestore.recursiveDelete(ref);
      const interactions=await firestore.collection('postInteractions').where('postId','==',id).get();
      for(const doc of interactions.docs) await doc.ref.delete();
      return deleted;
    },
  };
}
