// One-way, idempotent copy. Original interaction documents remain untouched.
import 'dotenv/config';
import { firebaseServices } from '../src/media/firebase.js';
import { getApp } from 'firebase-admin/app';
import { FieldPath, FieldValue, getFirestore } from 'firebase-admin/firestore';
await firebaseServices();
const db=getFirestore(getApp('local-media'));
const legacy=db.collection('postInteractions').where('kind','==','comment').orderBy(FieldPath.documentId()).limit(100);
let copied=0,existing=0,skipped=0;
let boundary;
while(true){
 const page=await (boundary?legacy.startAfter(boundary):legacy).get();
 if(page.empty)break;
 for(const doc of page.docs) {
  const j=doc.data();
  if(!j.postId || !j.uid || !j.text || !j.createdAt) { skipped++; continue; }
  const post=db.collection('posts').doc(j.postId);
  const target=post.collection('comments').doc(`legacy-${doc.id}`);
  const summary=post.collection('engagement').doc('summary');
  const account=db.collection('users').doc(j.uid);
  const result=await db.runTransaction(async tx=>{
   const [available,present,current,profile]=await tx.getAll(post,target,summary,account);
   if(!available.exists)return 'skipped';
   if(present.exists)return 'existing';
   // Legacy rows have no trusted operating context. Preserve their actual text
   // and principal without introducing a business owner's personal label.
   const p=profile.data();
   const name=p?.accountKind==='business'?'Food lover':p?.handle||p?.displayName||'Food lover';
   tx.create(target,{uid:j.uid,name,text:j.text,parentId:null,createdAt:j.createdAt});
   if(current.exists){
    const totals=current.data();
    if(!Number.isSafeInteger(totals.comments)||!Number.isSafeInteger(totals.revision)){
     throw new Error('Engagement summary needs reconciliation before import.');
    }
    tx.update(summary,{comments:FieldValue.increment(1),revision:FieldValue.increment(1)});
   }
   return 'copied';
  });
  if(result==='copied')copied++;
  else if(result==='existing')existing++;
  else skipped++;
 }
 boundary=page.docs.at(-1);
 if(page.size<100)break;
}
console.log(JSON.stringify({copied,existing,skipped}));
