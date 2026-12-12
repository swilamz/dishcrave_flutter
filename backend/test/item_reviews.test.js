import test,{before,after,beforeEach}from'node:test';import assert from'node:assert/strict';import{readFile}from'node:fs/promises';
import{initializeTestEnvironment,assertFails,assertSucceeds}from'@firebase/rules-unit-testing';
import{doc,setDoc,getDoc}from'firebase/firestore';import{initializeApp,deleteApp}from'firebase-admin/app';import{getFirestore,Timestamp}from'firebase-admin/firestore';
import{itemReviewService,itemReviewId}from'../src/media/item_reviews.js';
let env,app,db,review,clock;
before(async()=>{env=await initializeTestEnvironment({projectId:'demo-dishcrave',firestore:{rules:await readFile('../firestore.rules','utf8')}});app=initializeApp({projectId:'demo-dishcrave'},'item-review-test');db=getFirestore(app);review=itemReviewService(db,{now:()=>clock??Date.now()});});
after(async()=>{await env?.cleanup();if(app)await deleteApp(app);});
beforeEach(async()=>{clock=undefined;await env.clearFirestore();await db.doc('users/alice').set({displayName:'Alice'});await db.doc('users/bob').set({displayName:'Bob'});await db.doc('restaurants/cafe').set({managerUids:['owner'],ownerUid:'owner',menuItems:[{id:'coffee',name:'Coffee'}]});await db.doc('users/owner').set({displayName:'Owner'});});
const input=(rating=4,revision=0,requestId='review-test-1')=>({rating,text:'Good coffee',expectedRevision:revision,requestId});
const ref=uid=>db.doc(`restaurants/cafe/menuItemReviews/${itemReviewId('coffee',uid)}`),stats=()=>db.doc('restaurants/cafe/menuItemStats/coffee');
test('one review per UID/item, retry idempotency and correct average across users',async()=>{
 await review('alice','cafe','coffee',input());await review('alice','cafe','coffee',input());await review('bob','cafe','coffee',input(2));
 const d=(await stats().get()).data();assert.equal(d.count,2);assert.equal(d.sum,6);assert.equal(d.average,3);assert.equal((await ref('alice').get()).data().revision,1);
});
test('edit preserves createdAt, revision conflict and deletion update aggregates',async()=>{
 await review('alice','cafe','coffee',input());const first=(await ref('alice').get()).data();
 await ref('alice').update({updatedAt:Timestamp.fromMillis(Date.now()-6000)});
 await review('alice','cafe','coffee',input(5,1,'review-edit-1'));
 assert.equal((await ref('alice').get()).data().createdAt.toMillis(),first.createdAt.toMillis());assert.equal((await stats().get()).data().average,5);
 await assert.rejects(review('alice','cafe','coffee',input(1,0,'review-old-1')),e=>e.status===409);
 await review('alice','cafe','coffee',{expectedRevision:2},true);await review('alice','cafe','coffee',{expectedRevision:2},true);
 assert.equal((await stats().get()).data().count,0);assert.equal((await stats().get()).data().average,null);
});
test('invalid items, spoofed authors, invalid stars and own restaurant rejected',async()=>{
 await assert.rejects(review('alice','cafe','missing',input()),e=>e.status===404);
 await assert.rejects(review('owner','cafe','coffee',input()),e=>e.status===403);
 await assert.rejects(review('alice','cafe','coffee',{...input(),uid:'bob'}));
 for(const rating of [0,6,1.5])await assert.rejects(review('alice','cafe','coffee',input(rating)));
 assert.equal((await db.collection('restaurants/cafe/menuItemReviews').get()).size,0);
});
test('concurrent creation has one winner; stale updates and rapid edits cannot inflate counters',async()=>{
 const result=await Promise.allSettled([review('alice','cafe','coffee',input()),review('alice','cafe','coffee',input(5,0,'other-request'))]);
 assert.equal(result.filter(r=>r.status==='fulfilled').length,1);assert.equal((await stats().get()).data().count,1);
 const savedAt = (await ref('alice').get()).get('updatedAt').toMillis();
 clock = savedAt + 4999;
 await assert.rejects(review('alice','cafe','coffee',input(1,1,'spam-request')),e=>e.status===429);
 clock = savedAt + 5000;
 await review('alice','cafe','coffee',input(2,1,'permitted-update'));
 const totals = (await stats().get()).data();
 assert.equal(totals.count, 1);
 assert.equal(totals.average, 2);
});
test('rules permit authenticated reads, reject direct review/counter/import writes and guest reads',async()=>{
 await review('alice','cafe','coffee',input());const alice=env.authenticatedContext('alice').firestore(),guest=env.unauthenticatedContext().firestore();
 await assertSucceeds(getDoc(doc(alice,ref('alice').path)));await assertSucceeds(getDoc(doc(alice,stats().path)));
 await assertFails(getDoc(doc(guest,ref('alice').path)));
 for(const path of [ref('alice').path,stats().path,'restaurantImportAudit/forged','restaurants/forged'])await assertFails(setDoc(doc(alice,path),{uid:'alice',rating:5}));
});
