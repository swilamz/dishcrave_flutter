// Explicit live smoke test: creates a temporary Firebase test identity/post,
// verifies both stores, then removes only that test's resources.
import 'dotenv/config';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { getApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { firebaseServices } from '../src/media/firebase.js';
if (!process.argv.includes('--live')) throw new Error('Pass --live to authorize the temporary Firebase smoke test.');
const services = await firebaseServices();
const auth=getAuth(getApp('local-media'));
const uid=`media-smoke-${randomUUID()}`, postId=`post-${randomUUID()}`;
const options=await readFile(new URL('../../lib/firebase_options.dart',import.meta.url),'utf8');
const apiKey=options.match(/static const FirebaseOptions ios[\s\S]*?apiKey: '([^']+)'/)[1];
const base=process.env.MEDIA_SERVER_BASE_URL || 'http://127.0.0.1:8080';
let token;
try {
 await auth.createUser({uid});
 const customToken=await auth.createCustomToken(uid);
 const signIn=await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=${apiKey}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:customToken,returnSecureToken:true})});
 if(!signIn.ok)throw new Error('Test sign-in failed');
 token=(await signIn.json()).idToken;
 const headers={Authorization:`Bearer ${token}`};
 const file=await readFile(new URL('../../assets/food/pasta.jpg',import.meta.url));
 const response=await fetch(`${base}/v1/media/upload?postId=${postId}&slot=0`,{method:'POST',headers:{...headers,'Content-Type':'application/octet-stream'},body:file});
 if(!response.ok)throw new Error(`Upload failed: ${response.status}`);
 const media=await response.json();
 const publish=await fetch(`${base}/v1/posts/${postId}/publish`,{method:'POST',headers:{...headers,'Content-Type':'application/json'},body:JSON.stringify({caption:'Temporary media integration check',category:'Pasta',mediaIds:[media.mediaId]})});
 if(!publish.ok)throw new Error(`Publish failed: ${publish.status}`);
 const post=await services.getPost(postId);
 if(post?.authorUid!==uid || post.media[0].mediaId!==media.mediaId)throw new Error('Firestore reference mismatch');
 const download=await fetch(`${base}/v1/media/${media.mediaId}`,{headers});
 if(!download.ok || (await download.arrayBuffer()).byteLength===0)throw new Error('Retrieval failed');
 console.log('PASS: real Firebase token → authenticated upload → Firestore publication → authenticated media retrieval.');
} finally {
 if(token) {
  const response=await fetch(`${base}/v1/posts/${postId}`,{method:'DELETE',headers:{Authorization:`Bearer ${token}`}});
  if(!response.ok) console.error('Test media cleanup requires attention.');
 }
 await auth.deleteUser(uid);
}
