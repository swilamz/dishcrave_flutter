import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import sharp from 'sharp';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { config, MediaError } from '../src/media/config.js';
import { firestoreServices } from '../src/media/firebase.js';
import { createMediaApp } from '../src/media/app.js';
import { openStorage } from '../src/media/storage.js';

test('authenticated business story acceptance with real uploads, expiry, lost response and revocation', async t => {
  for (const host of [process.env.FIREBASE_AUTH_EMULATOR_HOST, process.env.FIRESTORE_EMULATOR_HOST]) {
    assert.match(host ?? '', /^(127\.0\.0\.1|localhost):\d+$/);
  }
  const projectId = process.env.GCLOUD_PROJECT || 'demo-dishcrave';
  assert.match(projectId, /^demo-dishcrave(?:-[a-z0-9-]+)?$/);
  const app = initializeApp({ projectId }, 'story-acceptance');
  t.after(() => deleteApp(app));
  const auth = getAuth(app), db = getFirestore(app);
  async function account(kind) {
    const email = `${kind}-${randomUUID()}@example.test`;
    const password = 'local-only-test-password';
    const user = await auth.createUser({ email, password });
    await db.doc(`users/${user.uid}`).set({ accountKind: kind, displayName: 'Synthetic diner' });
    const signIn = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=local`, {
      method: 'POST', headers: {'Content-Type':'application/json'},
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    });
    assert.equal(signIn.status, 200);
    return {uid: user.uid, token: (await signIn.json()).idToken};
  }
  const manager = await account('business'), diner = await account('reviewer');
  const a = `cafe-a-${randomUUID()}`, b = `cafe-b-${randomUUID()}`;
  const listing = (address, id) => ({ verificationStatus:'approved', managerUids:[manager.uid], address,
    menuItems:[{id, name:id, priceCents:5000, reviewStatus:'approved'}] });
  const ref = db.doc(`restaurants/${a}`);
  await ref.set(listing('Official A Street','espresso'));
  await db.doc(`restaurants/${b}`).set(listing('Official B Street','latte'));
  const root = await mkdtemp(path.join(os.tmpdir(),'dishcrave-story-acceptance-'));
  const cfg = config({MEDIA_STORAGE_ROOT:root, MIN_FREE_MB:'1'});
  const storage = await openStorage(cfg);
  t.after(async () => { await storage.close(); await rm(root,{recursive:true,force:true}); });
  const services = firestoreServices(db, auth);
  let loseResponse = true;
  const server = createMediaApp({config:cfg,storage,services:{...services, async publish(id,data) {
    const result = await services.publish(id,data);
    if (loseResponse) { loseResponse = false; throw new Error('synthetic response loss after commit'); }
    return result;
  }}}).listen(0,'127.0.0.1');
  await once(server,'listening');
  t.after(() => new Promise(resolve => server.close(resolve)));
  const base = `http://127.0.0.1:${server.address().port}`;
  const post = `post-${randomUUID()}`;
  const photo = await sharp({create:{width:20,height:20,channels:3,background:'teal'}}).png().toBuffer();
  const request = (url, actor, method='GET', body, raw=false) => fetch(base+url,{method,headers:{
    ...(actor ? {Authorization:`Bearer ${actor.token}`} : {}),
    ...(body === undefined ? {} : {'Content-Type':raw?'application/octet-stream':'application/json'}),
  },body:body === undefined ? undefined : raw?body:JSON.stringify(body)});
  const upload = async actor => {
    const response = await request(`/v1/media/upload?postId=${post}&slot=0`,actor,'POST',photo,true);
    assert.ok([200,201].includes(response.status), `upload status ${response.status}`);
    return (await response.json()).mediaId;
  };
  const publish = (actor, body) => request(`/v1/posts/${post}/publish`,actor,'POST',body);
  const payload = {caption:'Fresh espresso #coffee',category:'Coffee',authorRestaurantId:a,businessMenuItemId:'espresso',location:'Forged location'};
  const expired = await upload(manager);
  await storage.cleanup(Date.now()+cfg.retention+1000);
  assert.equal(storage.get(expired),undefined);
  const unavailable = await publish(manager,{...payload,mediaIds:[expired]});
  assert.equal(unavailable.status,403);
  assert.equal((await unavailable.json()).errorCode,'story_media_unavailable');
  const mediaId = await upload(manager), foreign = await upload(diner);
  const body = {...payload,mediaIds:[mediaId]};
  assert.equal((await publish(null,body)).status,401);
  assert.equal((await publish({token:'invalid'},body)).status,401);
  assert.equal((await publish(manager,{...body,mediaIds:[foreign]})).status,403);
  assert.equal((await publish(diner,{...body,mediaIds:[foreign]})).status,403);
  assert.equal((await publish(manager,{...body,businessRestaurantId:b})).status,400);
  assert.equal((await publish(manager,{...body,businessMenuItemId:'latte'})).status,400);
  assert.equal((await publish(manager,{...body,authorUid:diner.uid})).status,400);
  assert.equal((await publish(manager,body)).status,503);
  const doc = db.doc(`posts/${post}`);
  const first = (await doc.get()).data();
  assert.equal(first.authorUid,manager.uid);
  assert.equal(first.authorRestaurantId,a);
  assert.equal(first.businessRestaurantId,null);
  assert.equal(first.businessMenuItemId,'espresso');
  assert.equal(first.location,'Official A Street');
  assert.equal(storage.get(mediaId).state,'publishing');
  await storage.cleanup(Date.now()+cfg.retention+1000);
  assert.ok(storage.get(mediaId));
  assert.equal(await upload(manager),mediaId);
  assert.equal((await publish(manager,body)).status,200);
  assert.equal(storage.get(mediaId).state,'published');
  assert.equal((await doc.get()).data().createdAt.toMillis(),first.createdAt.toMillis());
  assert.equal((await publish(manager,{...body,authorRestaurantId:b})).status,409);
  const edit = {caption:'Updated espresso',category:'Coffee',expectedRevision:0};
  assert.equal((await request(`/v1/posts/${post}`,manager,'PATCH',{...edit,authorRestaurantId:b})).status,400);
  assert.equal((await request(`/v1/posts/${post}`,manager,'PATCH',{...edit,location:'Another fake location'})).status,200);
  assert.equal((await doc.get()).data().location,'Official A Street');
  assert.equal((await request(`/v1/media/${mediaId}`,diner)).status,200);
  await ref.update({managerUids:[]});
  assert.equal((await publish(manager,body)).status,403);
  assert.equal((await request(`/v1/posts/${post}`,manager,'PATCH',{...edit,expectedRevision:1})).status,403);
  assert.equal((await doc.get()).data().revision,1);
});
