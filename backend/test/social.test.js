import test,{before,after,beforeEach} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {doc,setDoc,getDoc,updateDoc} from 'firebase/firestore';
import {initializeApp,deleteApp} from 'firebase-admin/app';
import {getFirestore} from 'firebase-admin/firestore';
import {socialServices} from '../src/media/social.js';
let env,app,db,api;
before(async()=>{env=await initializeTestEnvironment({projectId:'demo-dishcrave',firestore:{rules:await readFile('../firestore.rules','utf8')}});app=initializeApp({projectId:'demo-dishcrave'},'social-test');db=getFirestore(app);api=socialServices(db);});
after(async()=>{await env?.cleanup();if(app)await deleteApp(app);});
beforeEach(async()=>{await env.clearFirestore();await db.doc('users/alice').set({displayName:'Alice',handle:'alice',accountKind:'business'});await db.doc('users/bob').set({displayName:'Bob',handle:'bob'});await db.doc('restaurants/cafe').set({name:'Cafe',ownerUid:'bob',managerUids:['bob'],verificationStatus:'pending'});});
test('follow mirrors, counts, idempotency, cooldown, self prevention',async()=>{
 await api.follow('alice','user','bob',true);await api.follow('alice','user','bob',true);
 assert.equal((await db.doc('publicProfiles/bob').get()).data().followerCount,1);
 assert.equal((await db.collection('users/bob/notifications').get()).size,1);
 assert.equal((await db.doc('users/alice/following/bob').get()).exists,true);
 await api.follow('alice','user','bob',false);assert.equal((await db.doc('users/bob/followers/alice').get()).exists,false);
 await api.follow('alice','user','bob',true);assert.equal((await db.collection('users/bob/notifications').get()).size,1);
 await assert.rejects(api.follow('alice','user','alice',true));
});
test('restaurant follows distinct and own restaurant rejected',async()=>{
 await api.follow('alice','restaurant','cafe',true);assert.equal((await db.doc('restaurants/cafe').get()).data().followerCount,1);
 assert.equal((await db.doc('users/alice/following/cafe').get()).exists,false);
 const n=(await db.collection('users/bob/notifications').get()).docs[0].data();assert.equal(n.targetType,'restaurant');assert.equal(n.actorUid,'alice');
 await assert.rejects(api.follow('bob','restaurant','cafe',true));
});
test('notification private, read-only mutable, client edges denied',async()=>{
 await api.follow('alice','user','bob',true);const n=(await db.collection('users/bob/notifications').get()).docs[0];
 const bob=env.authenticatedContext('bob').firestore(),alice=env.authenticatedContext('alice').firestore();
 await assertSucceeds(getDoc(doc(bob,n.ref.path)));await assertFails(getDoc(doc(alice,n.ref.path)));
 await assertFails(updateDoc(doc(bob,n.ref.path),{read:true}));await api.readNotifications('bob',[n.id]);assert.equal((await db.doc(n.ref.path).get()).data().read,true);assert.equal((await db.doc('users/bob/socialCounters/notifications').get()).data().unread,0);await assertFails(updateDoc(doc(bob,n.ref.path),{actorUid:'bob'}));
 await assertFails(setDoc(doc(alice,'users/bob/notifications/forged'),{read:false,actorUid:'bob'}));
 await assertFails(setDoc(doc(alice,'users/alice/following/bob'),{createdAt:new Date()}));
});
test('application persists, admin-only approval, duplicate rejection',async()=>{
 const data={name:'Test Cafe',category:'Cafe',description:'A good test cafe',email:'cafe@example.com',phone:'123456789',applicant:'Alice Owner',address:'123 Test Street',location:'Cairo',evidence:'Business registration number 123456',logoId:'11111111-1111-4111-8111-111111111111',coverId:'22222222-2222-4222-8222-222222222222',menuIds:[],hours:''};
 await api.application('alice',data,true);await api.application('alice',data,true);assert.equal((await db.collection('businessEmailOutbox').get()).size,2);
 await assert.rejects(api.decide({uid:'alice'},'alice','approved',''));
 await api.decide({uid:'admin',admin:true},'alice','approved','Verified ownership');assert.equal((await db.doc('restaurants/alice').get()).data().verificationStatus,'approved');
 await assertFails(updateDoc(doc(env.authenticatedContext('alice').firestore(),'restaurants/alice'),{verificationStatus:'approved'}));
 await assertFails(getDoc(doc(env.authenticatedContext('bob').firestore(),'businessApplications/alice')));
});
test('analytics deduplicate and stay manager-only',async()=>{
 await api.metric('alice','cafe','views');await api.metric('alice','cafe','views');
 const metric=(await db.collection('restaurants/cafe/dailyMetrics').get()).docs[0];assert.equal(metric.data().views,1);
 await assertFails(getDoc(doc(env.authenticatedContext('alice').firestore(),metric.ref.path)));
 await assertSucceeds(getDoc(doc(env.authenticatedContext('bob').firestore(),metric.ref.path)));
 await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),'restaurants/cafe')));
});
test('preferences remain private and reject invalid fields',async()=>{
 const alice=env.authenticatedContext('alice').firestore(),bob=env.authenticatedContext('bob').firestore();
 const path='users/alice/preferences/notifications',data={followers:true,comments:true,likes:true,restaurantFollowers:true,mentions:true,reviews:true,verification:true,push:false};
 await assertSucceeds(setDoc(doc(alice,path),data));await assertFails(getDoc(doc(bob,path)));await assertFails(updateDoc(doc(alice,path),{push:'yes'}));await assertFails(updateDoc(doc(alice,path),{admin:true}));
});
test('saves persist; owners cannot review their own restaurant',async()=>{
 await api.saveRestaurant('alice','cafe',true);assert.equal((await db.doc('users/alice/savedRestaurants/cafe').get()).exists,true);
 await api.saveRestaurant('alice','cafe',false);assert.equal((await db.doc('users/alice/savedRestaurants/cafe').get()).exists,false);
 await api.review('alice','cafe',{rating:4,text:'A pleasant meal'});assert.equal((await db.doc('restaurants/cafe/reviews/alice').get()).data().rating,4);
 await assert.rejects(api.review('bob','cafe',{rating:5,text:'Own review'}));await assert.rejects(api.editRestaurant('alice','cafe',{name:'Cafe',description:'changed',hours:''}));
});

test('incomplete drafts stay private and do not create restaurant or email records',async()=>{
 await api.application('alice',{name:'C'},false);
 assert.equal((await db.doc('businessApplications/alice').get()).data().status,'draft');
 assert.equal((await db.doc('restaurants/alice').get()).exists,false);
 assert.equal((await db.collection('businessEmailOutbox').get()).size,0);
});
test('unread counters survive pagination and duplicate read requests',async()=>{
 const batch=db.batch();for(let n=0;n<45;n++)batch.set(db.doc(`users/bob/notifications/n_${n}`),{read:false,actorUid:'alice',createdAt:new Date()});
 batch.set(db.doc('users/bob/socialCounters/notifications'),{unread:45});await batch.commit();
 await api.readNotifications('bob',['n_0','n_0','n_1']);await api.readNotifications('bob',['n_0','n_1']);
 assert.equal((await db.doc('users/bob/socialCounters/notifications').get()).data().unread,43);
 await api.readNotifications('alice',['n_2']);assert.equal((await db.doc('users/bob/notifications/n_2').get()).data().read,false);
 await api.readAllNotifications('bob');assert.equal((await db.doc('users/bob/socialCounters/notifications').get()).data().unread,0);
});

test('restaurant menu persists, retries idempotently and rejects non-managers',async()=>{
 const items=[{id:'coffee',name:'Flat white',category:'Coffee',priceCents:12050,currency:'EGP'}];
 const input={items,expectedRevision:0,requestId:'menu-save-1'};
 await assert.rejects(api.restaurantMenu('alice','cafe',input),error=>error.status===403);
 const first=await api.restaurantMenu('bob','cafe',input);assert.equal(first.revision,1);
 const retry=await api.restaurantMenu('bob','cafe',input);assert.equal(retry.revision,1);
 assert.deepEqual((await db.doc('restaurants/cafe').get()).data().menuItems,items);
 const restarted=socialServices(db);assert.equal((await restarted.restaurantMenu('bob','cafe',input)).revision,1);
 await assert.rejects(api.restaurantMenu('bob','cafe',{...input,items:[{...items[0],priceCents:1}]}),error=>error.status===409);
 const bob=env.authenticatedContext('bob').firestore();
 await assertFails(updateDoc(doc(bob,'restaurants/cafe'),{menuItems:[],menuVersion:999}));
 const alice=env.authenticatedContext('alice').firestore();
 assert.deepEqual((await getDoc(doc(alice,'restaurants/cafe'))).data().menuItems,items);
});
test('concurrent menu updates have one winner and never overwrite a newer revision',async()=>{
 const input={items:[{id:'tea',name:'Tea',category:'Drinks',priceCents:4000,currency:'EGP'}],expectedRevision:0};
 const decisions=await Promise.allSettled([
   api.restaurantMenu('bob','cafe',{...input,requestId:'save-a'}),
   api.restaurantMenu('bob','cafe',{...input,requestId:'save-b',items:[{...input.items[0],priceCents:5000}]}),
 ]);
 assert.equal(decisions.filter(x=>x.status==='fulfilled').length,1);
 assert.equal(decisions.filter(x=>x.status==='rejected'&&x.reason.status===409).length,1);
 assert.equal((await db.doc('restaurants/cafe').get()).data().menuVersion,1);
});
test('menu validation rejects bad prices, currencies, duplicate IDs and oversized arrays',async()=>{
 const item={id:'dish',name:'Meal',category:'Food',priceCents:5000,currency:'EGP'};
 for(const items of [[{...item,priceCents:-1}],[{...item,priceCents:1.5}],[{...item,currency:'USD'}],[item,item],Array.from({length:101},(_,i)=>({...item,id:`dish-${i}`}))]){
  await assert.rejects(api.restaurantMenu('bob','cafe',{items,expectedRevision:0,requestId:'bad-menu'}));
 }
 assert.equal((await db.doc('restaurants/cafe').get()).data().menuItems,undefined);
});
test('structured coffee menus preserve variants, modifiers, missing prices and explicit owner approval',async()=>{
 const item={id:'coffee-v2',schemaVersion:2,name:'Cappuccino',category:'Coffee',priceCents:null,currency:'EGP',variants:[{name:'Small',priceCents:9500},{name:'Large',priceCents:13500}],modifiers:[{name:'Oat milk',priceCents:3500,appliesTo:'Cappuccino'}],reviewStatus:'pending',warnings:['missing_price']};
 const input={items:[item],requestId:'rich-menu-save',expectedRevision:0};
 await assert.rejects(api.restaurantMenu('bob','cafe',input),error=>error.status===400);
 item.reviewStatus='approved';await api.restaurantMenu('bob','cafe',input);
 const current=(await db.doc('restaurants/cafe').get()).data();assert.equal(current.menuItems[0].priceCents,null);assert.deepEqual(current.menuItems[0].variants,item.variants);assert.deepEqual(current.menuItems[0].modifiers,item.modifiers);assert.equal(current.menuUpdatedBy,'bob');assert.ok(current.menuUpdatedAt);
 await assert.rejects(api.restaurantMenu('alice','cafe',{...input,requestId:'cross-owner-menu',expectedRevision:1}),error=>error.status===403);
 const modified={...item,name:'Updated Cappuccino',modifiers:[]};await api.restaurantMenu('bob','cafe',{items:[modified],requestId:'update-rich-menu',expectedRevision:1});
 assert.deepEqual((await db.doc('restaurants/cafe').get()).data().menuItems[0].modifiers,[]);
 await api.restaurantMenu('bob','cafe',{items:[],requestId:'delete-rich-menu',expectedRevision:2});assert.deepEqual((await db.doc('restaurants/cafe').get()).data().menuItems,[]);
 // Only a trusted caller's independently verified custom claim can supply this
 // flag; Flutter request bodies cannot grant it.
 await api.restaurantMenu('alice','cafe',{items:[modified],requestId:'admin-menu-change',expectedRevision:3},true);
 assert.equal((await db.doc('restaurants/cafe').get()).data().menuUpdatedBy,'alice');
});

const directoryListing = {
  name: 'Directory Cafe',
  category: 'Cafe',
  address: 'An Alexandria address',
  listingKind: 'unclaimed',
  verificationStatus: 'unclaimed',
  managerUids: [],
  followerCount: 3,
  menuItems: [{id: 'coffee', name: 'Coffee'}],
};
const claimRequest = {
  restaurantId: 'directory-cafe',
  applicant: 'Alice Owner',
  evidence: 'Registration held by Alice Owner',
};
const independentAdmin = {uid: 'admin', admin: true};

test('an optional claim preserves the public listing until independent approval', async () => {
  const listing = db.doc('restaurants/directory-cafe');
  await listing.set(directoryListing);
  await listing.collection('reviews').doc('bob').set({rating: 5});
  await assert.rejects(api.claimRestaurant('bob', claimRequest), {message: 'A business account is required.'});
  await assert.rejects(api.claimRestaurant('alice', {...claimRequest, restaurantId: 'cafe'}));
  await api.claimRestaurant('alice', claimRequest);
  await api.claimRestaurant('alice', claimRequest);
  assert.equal((await db.collection('businessEmailOutbox').get()).size, 2);
  assert.deepEqual((await listing.get()).data(), directoryListing);
  assert.equal((await db.doc('restaurants/alice').get()).exists, false);
  assert.equal((await db.doc('businessApplications/alice').get()).data().claimRestaurantId, listing.id);
  await assert.rejects(api.decide({uid: 'alice', admin: true}, 'alice', 'approved', ''));
  await assert.rejects(api.editRestaurant('alice', listing.id, {name: directoryListing.name, description: '', hours: ''}));
  await assertFails(updateDoc(doc(env.authenticatedContext('alice').firestore(), listing.path), {managerUids: ['alice']}));
  await api.decide(independentAdmin, 'alice', 'approved', {expectedRevision: 1});
  const approved = (await listing.get()).data();
  assert.equal(approved.ownerUid, 'alice');
  assert.deepEqual(approved.managerUids, ['alice']);
  assert.equal(approved.verificationStatus, 'approved');
  assert.deepEqual(approved.menuItems, directoryListing.menuItems);
  assert.equal(approved.followerCount, 3);
  assert.equal((await listing.collection('reviews').doc('bob').get()).data().rating, 5);
  await api.editRestaurant('alice', listing.id, {name: approved.name, description: 'Owner update', hours: ''});
  const notices = await db.collection('users/alice/notifications').get();
  assert.equal(notices.size, 2);
  assert.ok(notices.docs.every(d => d.data().targetId === listing.id));
});

test('claims can be corrected and competing approvals grant management only once', async () => {
  const listing = db.doc('restaurants/directory-cafe');
  await listing.set(directoryListing);
  await db.doc('users/bob').update({accountKind: 'business'});
  await api.claimRestaurant('alice', claimRequest);
  await api.decide(independentAdmin, 'alice', 'changes_requested', {publicReason: 'Confirm registration.'});
  assert.deepEqual((await listing.get()).data(), directoryListing);
  await api.claimRestaurant('alice', {...claimRequest, evidence: 'Updated ownership evidence from Alice'});
  await api.claimRestaurant('bob', {...claimRequest, applicant: 'Bob Manager'});
  const outcomes = await Promise.allSettled([
    api.decide(independentAdmin, 'alice', 'approved', {expectedRevision: 2}),
    api.decide(independentAdmin, 'bob', 'approved', {expectedRevision: 1}),
  ]);
  assert.equal(outcomes.filter(outcome => outcome.status === 'fulfilled').length, 1);
  const owner = (await listing.get()).data().ownerUid;
  const other = owner === 'alice' ? 'bob' : 'alice';
  await api.decide(independentAdmin, other, 'rejected', {publicReason: 'This listing already has a verified manager.'});
  assert.deepEqual((await listing.get()).data().managerUids, [owner]);
});
