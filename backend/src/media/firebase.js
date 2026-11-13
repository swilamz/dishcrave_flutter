import { initializeApp, cert, applicationDefault } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { readFile } from 'node:fs/promises';
import { MediaError } from './config.js';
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
  return {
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
        const p = profile.data();
        const post = { ...data, revision:0, authorName: String(p?.displayName || 'Food lover').slice(0,120), authorHandle: String(p?.handle || '').slice(0,64), createdAt: FieldValue.serverTimestamp() };
        tx.create(ref, post);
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
