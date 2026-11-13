import 'dotenv/config';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import {getApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {getFirestore} from 'firebase-admin/firestore';
import {firebaseServices} from '../src/media/firebase.js';
if(!process.argv.includes('--live')) throw new Error('Pass --live for the isolated integration test.');
const services=await firebaseServices(), app=getApp('local-media'), auth=getAuth(app), db=getFirestore(app);
const uid=`social-smoke-${randomUUID()}`, other=`social-smoke-${randomUUID()}`, postId=`post-${randomUUID()}`;
const options=await readFile(new URL('../../lib/firebase_options.dart',import.meta.url),'utf8');
const key=options.match(/static const FirebaseOptions ios[\s\S]*?apiKey: '([^']+)'/)[1];
const base=process.env.MEDIA_SERVER_BASE_URL || 'http://127.0.0.1:8080';
const root='projects/dishcrave-app/databases/(default)/documents';
const mediaIds=[];
async function identity(id) {
 await auth.createUser({uid:id});
 const token=await auth.createCustomToken(id);
 const r=await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=${key}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token,returnSecureToken:true})});
 assert.equal(r.status,200);return (await r.json()).idToken;
}
async function commit(token,path,fields) {
 return fetch(`https://firestore.googleapis.com/v1/${root}:commit`,{method:'POST',headers:{Authorization:`Bearer ${token}`,'Content-Type':'application/json'},body:JSON.stringify({writes:[{update:{name:`${root}/${path}`,fields},updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}],currentDocument:{exists:false}}]})});
}
const str=value=>({stringValue:value});let token;
try {
 token=await identity(uid);const bob=await identity(other);
 const headers={Authorization:`Bearer ${token}`};
 const photo=await readFile(new URL('../../assets/food/pasta.jpg',import.meta.url));
 async function upload(post) {
  const r=await fetch(`${base}/v1/media/upload?postId=${post}&slot=0`,{method:'POST',headers:{...headers,'Content-Type':'application/octet-stream'},body:photo});assert.equal(r.status,201);const m=await r.json();mediaIds.push(m.mediaId);return m.mediaId;
 }
 const id=await upload(postId);
 const pub=await fetch(`${base}/v1/posts/${postId}/publish`,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({caption:'Temporary social integration check',category:'Pasta',mediaIds:[id]})});assert.equal(pub.status,200);
 const editBody={caption:'Edited temporary test',category:'Pasta',expectedRevision:0};
 const edit=(user)=>fetch(`${base}/v1/posts/${postId}`,{method:'PATCH',headers:{Authorization:`Bearer ${user}`,'Content-Type':'application/json'},body:JSON.stringify(editBody)});
 assert.equal((await edit(bob)).status,403);
 assert.equal((await edit(token)).status,200);
 assert.equal((await edit(token)).status,409);
 assert.equal((await services.getPost(postId)).revision,1);
 const comment=`posts/${postId}/comments/root`;
 const fields={uid:str(uid),name:str('Integration test'),text:str('Keyboard test — تجربة'),parentId:{nullValue:null}};
 assert.equal((await commit(token,comment,fields)).status,200);
 assert.equal((await commit(bob,`posts/${postId}/comments/forged`,fields)).status,403);
 assert.equal((await commit(token,`posts/${postId}/comments/reply`,{...fields,text:str('Reply'),parentId:str('root')})).status,200);
 assert.equal((await commit(token,`posts/${postId}/comments/deep`,{...fields,parentId:str('reply')})).status,403);
 assert.equal((await commit(token,`${comment}/likes/${uid}`,{})).status,200);
 assert.equal((await commit(bob,`${comment}/likes/${uid}`,{})).status,403);
 assert.equal((await db.doc(comment).collection('likes').get()).size,1);
 const avatar=await upload(`avatar-${randomUUID()}`);
 const save=await fetch(`${base}/v1/profile/avatar`,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({mediaId:avatar})});assert.equal(save.status,200);
 assert.equal(await services.getAvatar(uid),avatar);
 assert.equal((await fetch(`${base}/v1/media/${avatar}/thumbnail`,{headers:{Authorization:`Bearer ${bob}`}})).status,200);
 console.log('PASS: real Firebase tokens; comments/replies persist; UID spoofing and nested replies denied; independent comment likes; stable avatar reference and authenticated retrieval.');
} finally {
 await db.recursiveDelete(db.collection('posts').doc(postId));
 await db.collection('publicProfiles').doc(uid).delete();
 if(token) {
  const headers={Authorization:`Bearer ${token}`};
  await fetch(`${base}/v1/posts/${postId}`,{method:'DELETE',headers});
  for(const id of mediaIds) await fetch(`${base}/v1/media/${id}`,{method:'DELETE',headers});
 }
 await auth.deleteUser(uid).catch(()=>{}); await auth.deleteUser(other).catch(()=>{});
}
