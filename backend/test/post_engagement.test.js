import assert from 'node:assert/strict';
import { once } from 'node:events';
import { DatabaseSync } from 'node:sqlite';
import test, { before, after } from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { createMediaApp } from '../src/media/app.js';
import { firestoreServices } from '../src/media/firebase.js';
import { postEngagementServices } from '../src/media/post_engagement.js';

let app, db, engagement;
before(() => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST,'The engagement tests require the Firestore emulator.');
  app=initializeApp({projectId:'demo-dishcrave-engagement'},'post-engagement-tests');
  db=getFirestore(app);
  engagement=postEngagementServices(db);
});
after(async () => {
  await db?.terminate();
  if(app)await deleteApp(app);
});

const post=id=>db.doc(`posts/${id}`);
const summary=id=>post(id).collection('engagement').doc('summary');
const edge=(uid,id)=>db.doc(`postInteractions/${uid}_${id}_like`);
const saved=(uid,id)=>db.doc(`users/${uid}/savedPosts/${id}`);
const likeDoc=(uid,postId)=>({uid,postId,kind:'like',text:'',createdAt:new Date(2020,1,1)});

test('older posts initialize exact counts after 500 unrelated interactions and remain idempotent',async()=>{
  const id='historical-post';
  await post(id).set({authorUid:'author'});
  await edge('viewer',id).set(likeDoc('viewer',id));
  await edge('friend',id).set(likeDoc('friend',id));
  await post(id).collection('comments').doc('legacy-copy').set({uid:'friend',text:'From the old history',parentId:null});
  await db.doc('postInteractions/legacy-copy').set({uid:'friend',kind:'comment',postId:id});
  for(let start=0;start<510;start+=100){
    const batch=db.batch();
    for(let n=start;n<Math.min(start+100,510);n++){
      const uid=`unrelated-${n}`;
      batch.set(edge(uid,'different-post'),{...likeDoc(uid,'different-post'),createdAt:new Date(2026,10,1)});
    }
    await batch.commit();
  }

  // Even a no-op on a legacy post returns real counts, and never silently
  // overwrites that post's old summary.
  assert.deepEqual(await engagement.like('viewer',id,{selected:true}),{likes:2,comments:1,revision:0,selected:true});
  assert.equal((await summary(id).get()).exists,false);
  assert.deepEqual(await engagement.like('viewer',id,{selected:false}),{likes:1,comments:1,revision:1,selected:false});
  assert.deepEqual(await engagement.like('viewer',id,{selected:false}),{likes:1,comments:1,revision:1,selected:false});
  assert.deepEqual(await engagement.like('viewer',id,{selected:true}),{likes:2,comments:1,revision:2,selected:true});
  assert.equal((await edge('friend',id).get()).exists,true);
  assert.equal((await saved('viewer',id).get()).exists,false);
});

test('simultaneous first mutations on legacy posts share one consistent summary',async()=>{
  const id='concurrent-post';
  await post(id).set({authorUid:'author'});
  await edge('historical-user',id).set(likeDoc('historical-user',id));
  await post(id).collection('comments').doc('root').set({uid:'author',text:'First comment',parentId:null});
  await Promise.all([
    engagement.like('other',id,{selected:true}),
    engagement.comment('writer',id,'reply',{text:'Reply',parentId:'root'}),
  ]);
  assert.deepEqual((await summary(id).get()).data(),{likes:2,comments:2,revision:2});
  await Promise.all([
    engagement.like('other',id,{selected:false}),
    engagement.comment('writer',id,'reply',{text:'Reply',parentId:'root'}),
  ]);
  assert.deepEqual((await summary(id).get()).data(),{likes:1,comments:2,revision:3});
  await assert.rejects(engagement.comment('writer',id,'deep',{text:'Nested',parentId:'reply'}),{status:400});
  await assert.rejects(engagement.deleteComment('other',id,'reply'),{status:403});
  const reply = post(id).collection('comments').doc('reply');
  await reply.update({createdAt:new Date(Date.now()-301000)});
  await engagement.editComment('writer',id,'reply',{text:'Updated reply'});
  assert.equal((await reply.get()).data().parentId,'root');
  await engagement.deleteComment('writer',id,'reply');
  await engagement.deleteComment('writer',id,'reply');
  assert.deepEqual((await summary(id).get()).data(),{likes:1,comments:1,revision:4});
});

test('account principal owns reaction; business context requires verified membership for authorship',async()=>{
  const id='business-post';
  await post(id).set({authorUid:'account',authorRestaurantId:'cafe'});
  await db.doc('users/account').set({accountKind:'business',displayName:'Private'},
    {merge:true});
  const restaurant=db.doc('restaurants/cafe');
  await restaurant.set({verificationStatus:'pending',managerUids:['account']});
  await assert.rejects(engagement.comment('account',id,'c1',{text:'Pending',authorRestaurantId:'cafe'}),{status:403});
  await restaurant.update({verificationStatus:'approved'});
  await assert.rejects(engagement.comment('other',id,'c1',{text:'Forged',authorRestaurantId:'cafe'}),{status:403});
  await engagement.comment('account',id,'c1',{text:'From our team',authorRestaurantId:'cafe'});
  const author=(await post(id).collection('comments').doc('c1').get()).data();
  assert.equal(author.uid,'account');
  assert.equal(author.authorRestaurantId,'cafe');
  assert.equal(author.name,undefined);
  await engagement.like('account',id,{selected:true});
  assert.equal((await edge('account',id).get()).exists,true);
  assert.equal((await edge('cafe',id).get()).exists,false);
  await restaurant.update({managerUids:['successor']});
  await assert.rejects(engagement.deleteComment('account',id,'c1'),{status:403});

  await assert.rejects(engagement.editComment('account',id,'c1',{text:'x'}),{status:403});
  await engagement.editComment('successor',id,'c1',{text:'Updated'});
  await engagement.deleteComment('successor',id,'c1');
  assert.deepEqual((await summary(id).get()).data(),{likes:1,comments:0,revision:3});
});

test('trusted post publisher creates and recursive cleanup removes engagement summary',async()=>{
  const services=firestoreServices(db,{});
  const id='creatable-post';
  await services.publish(id,{authorUid:'writer',publishKey:'stable',caption:'News',category:'Cafe',media:[]});
  assert.deepEqual((await summary(id).get()).data(),{likes:0,comments:0,revision:0});
  await services.engagement.like('reader',id,{selected:true});
  await services.deletePost(id,'writer');
  assert.equal((await summary(id).get()).exists,false);
  assert.equal((await edge('reader',id).get()).exists,false);
  await assert.rejects(services.engagement.like('reader',id,{selected:true}),{status:404});
});

test('like and comment endpoints require verified bearer and ignore no spoofed author field',async t=>{
  const id='api-test-post';
  await post(id).set({authorUid:'poster'});
  const storage={db:new DatabaseSync(':memory:')};
  const services={verify:async token=>token==='token'?{uid:'signed-account'}:null, engagement};
  const server=createMediaApp({config:{},storage,services}).listen(0,'127.0.0.1');
  await once(server,'listening');
  t.after(async()=>{
    await new Promise(resolve=>server.close(resolve));
    storage.db.close();
  });
  const url=`http://127.0.0.1:${server.address().port}/v1/posts/${id}`;
  const request=(path,payload,token,method='PUT')=>fetch(url+path,{
    method,
    headers:{'Content-Type':'application/json',...(token?{Authorization:`Bearer ${token}`}:{})},
    body:JSON.stringify(payload),
  });
  assert.equal((await request('/like',{selected:true})).status,401);
  assert.equal((await request('/like',{selected:true,uid:'someone'},'token')).status,400);
  const response=await request('/like',{selected:true},'token');
  assert.equal(response.status,200);
  assert.deepEqual(await response.json(),{likes:1,comments:0,revision:1,selected:true});
  assert.equal((await edge('signed-account',id).get()).exists,true);
  assert.equal((await request('/comments/c1',{text:'No spoof',uid:'someone'},'token')).status,400);
  assert.equal((await request('/comments/c1',{text:'Safe'},'token')).status,200);
  assert.equal((await post(id).collection('comments').doc('c1').get()).data().uid,'signed-account');

  const path='/comments/c1', ref=post(id).collection('comments').doc('c1');
  const edit=(text,token='token')=>request(path,{text},token,'PATCH');
  assert.equal((await edit('Update',null)).status,401);
  assert.equal((await edit('Early')).status,200);

  const createdAt=new Date(Date.now()-301000);
  await ref.update({createdAt});
  await assert.rejects(engagement.editComment('other',id,'c1',{text:'spoof'}),{status:403});
  await assert.rejects(engagement.deleteComment('other',id,'c1'),{status:403});
  assert.equal((await edit('   ')).status,400);
  assert.equal((await request(path,{text:'test',uid:'other'},'token','PATCH')).status,400);
  assert.equal((await edit(' Updated ')).status,200);
  const updated=(await ref.get()).data();
  assert.equal(updated.text,'Updated');
  assert.equal(updated.createdAt.toMillis(),createdAt.getTime());
  assert.ok(updated.editedAt);
  assert.equal((await summary(id).get()).data().comments,1);
  await ref.update({createdAt:new Date(Date.now()-600001)});
  assert.equal((await edit('Late')).status,409);
  assert.equal((await ref.get()).data().text,'Updated');
  assert.equal((await request(path,{},'token','DELETE')).status,204);
  assert.equal((await ref.get()).exists,false);
  assert.equal((await summary(id).get()).data().comments,0);
  assert.equal((await request(path,{text:'Safe'},'token')).status,409);
});

test('a new comment can be deleted immediately',async()=>{
  const id='immediate-delete';
  await post(id).set({authorUid:'author'});
  await engagement.comment('writer',id,'fresh',{text:'Typo'});
  await engagement.deleteComment('writer',id,'fresh');
  assert.equal((await post(id).collection('comments').doc('fresh').get()).exists,false);
});

test('activity is atomic, idempotent, private and addresses the immediate reply target',async()=>{
  const id='activity-post', owner='noticeOwner', visitor='noticeVisitor', third='noticeThird';
  await post(id).set({authorUid:owner});
  await summary(id).set({likes:0,comments:0,revision:0});
  const inbox=async uid=>(await db.collection(`users/${uid}/notifications`).get()).docs.map(d=>d.data());
  for(let i=0;i<2;i++){
    await engagement.like(visitor,id,{selected:true});
    await engagement.comment(visitor,id,'comment',{text:'hello'});
    await engagement.comment(third,id,'reply',{text:'hi',parentId:'comment'});
    await engagement.comment(owner,id,'nested',{text:'thanks',parentId:'comment',replyToId:'reply'});
  }
  await engagement.like(owner,id,{selected:true});
  await engagement.like(visitor,id,{selected:false});
  await engagement.like(visitor,id,{selected:true});
  for(const uid of [owner,visitor,third]){
    for(const notice of await inbox(uid))assert.match(notice.text,/^New .+ \/ [\p{Script=Arabic} ]+$/u);
  }
  assert.deepEqual((await inbox(owner)).map(n=>n.type).sort(),['comments','likes']);
  assert.equal((await db.doc(`users/${owner}/socialCounters/notifications`).get()).get('unread'),2);
  for(const uid of [visitor,third]){
    const rows=await inbox(uid);
    assert.equal(rows.length,1);
    assert.equal(rows[0].reply,true);
    assert.equal(rows[0].post,id);
  }
  await db.doc(`users/${owner}/preferences/notifications`).set({likes:false,comments:false});
  await engagement.like(third,id,{selected:true});
  await engagement.comment(third,id,'silent',{text:'silent'});
  assert.equal((await inbox(owner)).length,2);
  await db.doc(`users/${owner}/blockedUsers/blocked`).set({});
  await assert.rejects(engagement.like('blocked',id,{selected:true}),{status:403});
  assert.equal((await inbox(owner)).length,2);
});
