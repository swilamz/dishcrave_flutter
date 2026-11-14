// Explicitly opt-in live two-account smoke test. No posts, restaurant listings,
// external emails, or real-user notifications are created. All test data removed.
import 'dotenv/config';
import {readFile} from 'node:fs/promises';
import {getApp} from 'firebase-admin/app';
import {getAuth} from 'firebase-admin/auth';
import {initializeApp as clientApp,deleteApp as deleteClientApp} from 'firebase/app';
import {getAuth as clientAuth,signInWithCustomToken,signOut} from 'firebase/auth';
import {getFirestore as clientFirestore,collection,onSnapshot} from 'firebase/firestore';
import {firebaseServices} from '../src/media/firebase.js';
if(process.env.RUN_LIVE_SOCIAL_TEST!=='1')throw new Error('Explicit RUN_LIVE_SOCIAL_TEST=1 required');
const services=await firebaseServices(),db=services.social.db,auth=getAuth(getApp('local-media'));
const config=await readFile('../ios/Runner/GoogleService-Info.plist','utf8');
const apiKey=config.match(/<key>API_KEY<\/key>\s*<string>([^<]+)<\/string>/)[1];
const suffix=Date.now(),a=`qa-social-a-${suffix}`,b=`qa-social-b-${suffix}`;
const ids=[a,b];
let recipientApp,unsubscribe;
try{
 for(const uid of ids){await auth.createUser({uid,displayName:'Dishcrave temporary QA'});await db.doc(`users/${uid}`).set({displayName:'Temporary QA',handle:uid,accountKind:'reviewer'});}
 async function token(uid){const custom=await auth.createCustomToken(uid);const response=await fetch(`https://identitytoolkit.googleapis.com/v1/accounts:signInWithCustomToken?key=${apiKey}`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({token:custom,returnSecureToken:true})});const data=await response.json();if(!data.idToken)throw new Error('Test authentication failed');return data.idToken;}
 const ta=await token(a),tb=await token(b);
 recipientApp=clientApp({apiKey,projectId:'dishcrave-app'},'recipient-qa');
 await signInWithCustomToken(clientAuth(recipientApp),await auth.createCustomToken(b));
 const notificationArrived=new Promise((resolve,reject)=>{
   const timer=setTimeout(()=>reject(new Error('Real-time listener timed out')),15000);
   unsubscribe=onSnapshot(collection(clientFirestore(recipientApp),`users/${b}/notifications`),snapshot=>{if(snapshot.docs.some(d=>d.data().actorUid===a)){clearTimeout(timer);resolve();}},error=>{clearTimeout(timer);reject(error);});
 });
 async function follow(selected,target=b){const response=await fetch(`http://127.0.0.1:8080/v1/social/follow/user/${target}`,{method:'PUT',headers:{Authorization:`Bearer ${ta}`,'Content-Type':'application/json'},body:JSON.stringify({selected})});return response.status;}
 if(await follow(true)!==200)throw new Error('Follow failed');
 await notificationArrived;
 if(await follow(true)!==200)throw new Error('Idempotent follow failed');
 const relation=await db.doc(`users/${a}/following/${b}`).get(),notifications=await db.collection(`users/${b}/notifications`).get();
 if(!relation.exists||notifications.size!==1)throw new Error('Persistence/notification mismatch');
 const path=notifications.docs[0].ref.path,url=`https://firestore.googleapis.com/v1/projects/dishcrave-app/databases/(default)/documents/${path}`;
 if((await fetch(url,{headers:{Authorization:`Bearer ${ta}`}})).status!==403)throw new Error('Notification privacy failed');
 const read=await fetch('http://127.0.0.1:8080/v1/social/notifications/read',{method:'POST',headers:{Authorization:`Bearer ${tb}`,'Content-Type':'application/json'},body:JSON.stringify({ids:[notifications.docs[0].id]})});
 if(!read.ok||(await db.doc(`users/${b}/socialCounters/notifications`).get()).data().unread!==0)throw new Error('Recipient read-state/counter failed');
 if(await follow(false)!==200)throw new Error('Unfollow failed');
 if((await db.doc(`users/${b}/followers/${a}`).get()).exists)throw new Error('Reverse relation remains');
 if(await follow(true,a)!==403)throw new Error('Self-follow was accepted');
 console.log('PASS: authenticated real-time recipient listener, live authenticated A→B follow, duplicate prevention, Firestore persistence, recipient privacy, read state, unfollow and self-follow rejection.');
}finally{
 unsubscribe?.();if(recipientApp){await signOut(clientAuth(recipientApp));await deleteClientApp(recipientApp);}
 for(const uid of ids){await db.recursiveDelete(db.doc(`users/${uid}`));await db.doc(`publicProfiles/${uid}`).delete();await auth.deleteUser(uid).catch(()=>{});}
 console.log('Temporary test accounts and records cleaned up.');
}
