// One-way, idempotent copy. Original interaction documents remain untouched.
import 'dotenv/config';
import { firebaseServices } from '../src/media/firebase.js';
import { getApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
await firebaseServices();
const db=getFirestore(getApp('local-media'));
const old=await db.collection('postInteractions').where('kind','==','comment').get();
let copied=0,existing=0,skipped=0;
for(const doc of old.docs) {
 const j=doc.data();
 if(!j.postId || !j.uid || !j.text || !j.createdAt) { skipped++; continue; }
 const post=await db.collection('posts').doc(j.postId).get();
 if(!post.exists) { skipped++; continue; }
 const target=post.ref.collection('comments').doc(`legacy-${doc.id}`);
 if((await target.get()).exists) { existing++; continue; }
 const profile=(await db.collection('users').doc(j.uid).get()).data();
 // Old interactions do not contain a trusted operating context. Keep the text
 // and stable principal, but never introduce a business owner's personal label.
 const name=profile?.accountKind==='business'?'Food lover':profile?.handle||profile?.displayName||'Food lover';
 await target.create({uid:j.uid,name, text:j.text, parentId:null, createdAt:j.createdAt});
 copied++;
}
console.log(JSON.stringify({copied,existing,skipped}));
