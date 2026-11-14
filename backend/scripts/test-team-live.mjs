// Explicit disposable integration check against the current development project.
// No existing user account, business application or approval is modified.
import 'dotenv/config';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile,mkdtemp,rm} from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {getApp,deleteApp as deleteAdminApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {initializeApp,deleteApp} from 'firebase/app';
import {getAuth as clientAuth,signInWithCustomToken} from 'firebase/auth';
import {getFirestore,doc,setDoc,getDoc,deleteDoc,onSnapshot,serverTimestamp} from 'firebase/firestore';
import {firebaseServices} from '../src/media/firebase.js';
if(!process.argv.includes('--live'))throw Error('Pass --live to authorize disposable test accounts and posts.');
const base=process.env.MEDIA_SERVER_BASE_URL;
const url=new URL(base);
if(url.protocol!=='https:'||!url.hostname.endsWith('.ts.net')||url.username||url.password||url.search)throw Error('Use the actual private HTTPS Tailscale endpoint.');
const services=await firebaseServices(),auth=getAuth(getApp('local-media')),db=services.social.db;
const key=(await readFile(new URL('../../lib/firebase_options.dart',import.meta.url),'utf8')).match(/static const FirebaseOptions ios[\s\S]*?apiKey: '([^']+)'/)[1];
const run=promisify(execFile),folder=await mkdtemp(path.join(os.tmpdir(),'dishcrave-team-'));
const uids=[`team-qa-${randomUUID()}`,`team-qa-${randomUUID()}`],post=`team-post-${randomUUID()}`,apps=[],media=[],stops=[];
const tokens=[];
const events=[];
const request=(token,route,body,method='POST',headers={})=>fetch(`${base}${route}`,{method,headers:{...(token?{Authorization:`Bearer ${token}`} : {}),...(body&&!Buffer.isBuffer(body)?{'Content-Type':'application/json'}:{}),...headers},...(body?{body:Buffer.isBuffer(body)?body:JSON.stringify(body)}:{}),signal:AbortSignal.timeout(30000)});
function waitFor(ref,predicate){
 return new Promise((resolve,reject)=>{
  let stop;const timeout=setTimeout(()=>{stop?.();reject(Error('Timed out waiting for cross-account synchronization'));},20000);
  stop=onSnapshot(ref,snapshot=>{if(predicate(snapshot)){clearTimeout(timeout);stop?.();resolve(snapshot);}},error=>{clearTimeout(timeout);reject(error);});stops.push(stop);
 });
}
async function upload(bytes,postId,slot){
 const r=await request(tokens[0],`/v1/media/upload?postId=${postId}&slot=${slot}`,bytes,'POST',{'Content-Type':'application/octet-stream'});
 assert.equal(r.status,201);const item=await r.json();media.push(item.mediaId);return item.mediaId;
}
try{
 for(const [i,uid] of uids.entries()){
  await auth.createUser({uid,displayName:`Disposable team QA ${i+1}`});
  await db.doc(`users/${uid}`).set({displayName:`Disposable team QA ${i+1}`,handle:`teamqa${i}`,accountKind:'reviewer'});
  const app=initializeApp({projectId:'dishcrave-app',apiKey:key},uid);apps.push(app);
  const signed=await signInWithCustomToken(clientAuth(app),await auth.createCustomToken(uid));tokens.push(await signed.user.getIdToken());
 }
 assert.equal((await request(null,'/v1/media/missing-media',null,'GET')).status,401);
 assert.equal((await request('invalid','/v1/media/missing-media',null,'GET')).status,401);
 const alice=getFirestore(apps[0]),bob=getFirestore(apps[1]);
 const photo=await readFile(new URL('../../assets/food/pasta.jpg',import.meta.url));
 const videoFile=path.join(folder,'test.mp4');
 await run('ffmpeg',['-nostdin','-v','error','-f','lavfi','-i','color=c=teal:s=160x120:d=2','-c:v','libx264','-pix_fmt','yuv420p',videoFile]);
 const ids=[await upload(photo,post,0),await upload(photo,post,1),await upload(await readFile(videoFile),post,2)];
 assert.equal((await request(tokens[1],`/v1/media/${ids[0]}`,null,'GET')).status,404);
 const seen=waitFor(doc(bob,'posts',post),s=>s.exists()&&s.data().caption==='Disposable Tailscale integration post');
 assert.equal((await request(tokens[0],`/v1/posts/${post}/publish`,{caption:'Disposable Tailscale integration post',category:'Pasta',mediaIds:ids})).status,200);
 const published=(await seen).data();assert.deepEqual(published.media.map(m=>m.mediaId),ids);assert.ok(!JSON.stringify(published).includes(url.hostname));
 for(const id of ids){assert.equal((await request(tokens[1],`/v1/media/${id}`,null,'GET')).status,200);assert.equal((await request(tokens[1],`/v1/media/${id}/thumbnail`,null,'GET')).status,200);}
 const range=await request(tokens[1],`/v1/media/${ids[2]}`,null,'GET',{Range:'bytes=0-31'});assert.equal(range.status,206);assert.equal((await range.arrayBuffer()).byteLength,32);assert.ok(range.headers.get('content-range').startsWith('bytes 0-31/'));
 const seek=await request(tokens[1],`/v1/media/${ids[2]}`,null,'GET',{Range:'bytes=32-63'});assert.equal(seek.status,206);
 assert.equal((await request(tokens[1],`/v1/media/${ids[0]}`,null,'DELETE')).status,403);
 events.push('Authenticated HTTPS image/video/thumbnail retrieval, video ranges/seeking and ownership isolation');
 const like=`${uids[1]}_${post}_like`,likeSeen=waitFor(doc(alice,'postInteractions',like),s=>s.exists());
 await setDoc(doc(bob,'postInteractions',like),{uid:uids[1],postId:post,kind:'like',text:'',createdAt:serverTimestamp()});await likeSeen;
 const commentSeen=waitFor(doc(alice,'posts',post,'comments','team-comment'),s=>s.exists());
 await setDoc(doc(bob,'posts',post,'comments','team-comment'),{uid:uids[1],name:'Disposable QA',text:'Cross-account test — اختبار',parentId:null,createdAt:serverTimestamp()});await commentSeen;
 const edited=waitFor(doc(bob,'posts',post),s=>s.exists()&&s.data().caption==='Edited team test');
 assert.equal((await request(tokens[0],`/v1/posts/${post}`,{caption:'Edited team test',category:'Pasta',expectedRevision:0},'PATCH')).status,200);await edited;
 assert.equal((await request(tokens[1],`/v1/posts/${post}`,null,'DELETE')).status,403);
 events.push('Real Firestore listeners synchronized publication, caption edits, likes and comments between two separate accounts');
 const followed=waitFor(doc(alice,'users',uids[0],'followers',uids[1]),s=>s.exists());
 assert.equal((await request(tokens[1],`/v1/social/follow/user/${uids[0]}`,{selected:true},'PUT')).status,200);await followed;
 const avatar=await upload(photo,`avatar-team-${randomUUID()}`,0);
 const avatarSeen=waitFor(doc(bob,'publicProfiles',uids[0]),s=>s.exists()&&s.data().avatarId===avatar);
 assert.equal((await request(tokens[0],'/v1/profile/avatar',{mediaId:avatar})).status,200);await avatarSeen;
 assert.equal((await request(tokens[1],`/v1/media/${avatar}`,null,'GET')).status,200);
 events.push('Following and stable avatar references synchronized; another authenticated user retrieved the avatar');
 const gone=waitFor(doc(bob,'posts',post),s=>!s.exists());
 assert.equal((await request(tokens[0],`/v1/posts/${post}`,null,'DELETE')).status,204);await gone;
 events.push('Owner deletion synchronized; foreign deletion rejected');
 console.log(events.map(message=>`PASS: ${message}`).join('\n'));
}finally{
 stops.forEach(stop=>stop());
 // Remove only deterministic resources belonging to this disposable run.
 await db.recursiveDelete(db.doc(`posts/${post}`));
 for(const uid of uids){await db.recursiveDelete(db.doc(`users/${uid}`));await db.doc(`publicProfiles/${uid}`).delete();}
 if(tokens[0]){
  await request(tokens[0],`/v1/posts/${post}`,null,'DELETE');
  for(const id of media){const r=await request(tokens[0],`/v1/media/${id}`,null,'DELETE');if(r.status!==204)console.error('Disposable media cleanup needs attention.');}
 }
 const leftovers=await db.collection('postInteractions').where('postId','==',post).get();for(const d of leftovers.docs)await d.ref.delete();
 for(const uid of uids)await auth.deleteUser(uid).catch(()=>{});
 for(const app of apps)await deleteApp(app);
 await rm(folder,{recursive:true,force:true});
 console.log('Removed this run’s disposable accounts, posts, interactions and attachments. No existing business or personal records changed.');
}
