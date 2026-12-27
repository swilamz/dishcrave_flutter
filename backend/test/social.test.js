import test,{before,after,beforeEach} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {initializeTestEnvironment,assertFails,assertSucceeds} from '@firebase/rules-unit-testing';
import {average,collection,count,doc,getAggregateFromServer,setDoc,getDoc,query,updateDoc,where,runTransaction} from 'firebase/firestore';
import {initializeApp,deleteApp} from 'firebase-admin/app';
import {getFirestore} from 'firebase-admin/firestore';
import {socialServices} from '../src/media/social.js';
import {firestoreServices} from '../src/media/firebase.js';
import {migrateBusinessActors} from '../src/media/business_actor_migration.js';
import {syncRestaurantProjection} from '../src/media/restaurant_projection.js';
let env,app,db,api;
before(async()=>{env=await initializeTestEnvironment({projectId:'demo-dishcrave',firestore:{rules:await readFile('../firestore.rules','utf8')}});app=initializeApp({projectId:'demo-dishcrave'},'social-test');db=getFirestore(app);api=socialServices(db);});
after(async()=>{await env?.cleanup();if(app)await deleteApp(app);});
beforeEach(async()=>{await env.clearFirestore();await db.doc('users/alice').set({displayName:'Alice',handle:'alice',accountKind:'reviewer'});await db.doc('users/bob').set({displayName:'Bob',handle:'bob'});await db.doc('restaurants/cafe').set({name:'Cafe',ownerUid:'bob',managerUids:['bob'],verificationStatus:'approved'});});
const useBusinessAccount=uid=>db.doc(`users/${uid}`).update({accountKind:'business'});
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
 await useBusinessAccount('alice');
 const data={name:'Test Cafe',category:'Cafe',description:'A good test cafe',email:'cafe@example.com',phone:'123456789',applicant:'Alice Owner',address:'123 Test Street',location:'Cairo',evidence:'Business registration number 123456',logoId:'11111111-1111-4111-8111-111111111111',coverId:'22222222-2222-4222-8222-222222222222',menuIds:[],hours:''};
 await api.application('alice',data,true);await api.application('alice',data,true);assert.equal((await db.collection('businessEmailOutbox').get()).size,2);
 assert.equal((await db.doc('restaurants/alice').get()).exists,false);
 await assert.rejects(api.editRestaurant('alice','alice',{name:'Unapproved change'}),{status:403});
 await assert.rejects(api.decide({uid:'alice'},'alice','approved',''));
 await api.decide({uid:'admin',admin:true},'alice','approved','Verified ownership');assert.equal((await db.doc('restaurants/alice').get()).data().verificationStatus,'approved');
 await assertFails(updateDoc(doc(env.authenticatedContext('alice').firestore(),'restaurants/alice'),{verificationStatus:'approved'}));
 await assertFails(getDoc(doc(env.authenticatedContext('bob').firestore(),'businessApplications/alice')));
});
test('analytics deduplicate and stay approved-manager-only',async()=>{
 await db.doc('restaurants/cafe').update({verificationStatus:'pending'});
 await api.metric('alice','cafe','views');await api.metric('alice','cafe','views');
 const metric=(await db.collection('restaurants/cafe/dailyMetrics').get()).docs[0];assert.equal(metric.data().views,1);
 await assertFails(getDoc(doc(env.authenticatedContext('alice').firestore(),metric.ref.path)));
 await assertFails(getDoc(doc(env.authenticatedContext('bob').firestore(),metric.ref.path)));
 await db.doc('restaurants/cafe').update({verificationStatus:'approved'});
 await assertSucceeds(getDoc(doc(env.authenticatedContext('bob').firestore(),metric.ref.path)));
 await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),'restaurants/cafe')));
});
test('preferences remain private and reject invalid fields',async()=>{
 const alice=env.authenticatedContext('alice').firestore(),bob=env.authenticatedContext('bob').firestore();
 const path='users/alice/preferences/notifications',data={followers:true,comments:true,likes:true,restaurantFollowers:true,mentions:true,reviews:true,verification:true,push:false};
 await assertSucceeds(setDoc(doc(alice,path),data));await assertFails(getDoc(doc(bob,path)));await assertFails(updateDoc(doc(alice,path),{push:'yes'}));await assertFails(updateDoc(doc(alice,path),{admin:true}));
});
test('notification preference initialization and field updates preserve concurrent choices', async()=>{
 const alice=env.authenticatedContext('alice').firestore(),bob=env.authenticatedContext('bob').firestore();
 const path='users/alice/preferences/notifications';
 const defaults={followers:true,comments:true,likes:true,restaurantFollowers:true,mentions:true,reviews:true,verification:true,push:false};
 const ref=doc(alice,path);
 await assertFails(setDoc(ref,{followers:false}));
 const initialize=(key,value)=>runTransaction(alice,async tx=>{
   const current=await tx.get(ref);
   tx.set(ref,{...defaults,...current.data(),[key]:value});
 });
 await Promise.all([initialize('followers',false),initialize('comments',false)]);
 assert.deepEqual((await getDoc(ref)).data(),{...defaults,followers:false,comments:false});
 await Promise.all([updateDoc(ref,{likes:false}),updateDoc(ref,{reviews:false})]);
 assert.deepEqual((await getDoc(ref)).data(),{...defaults,followers:false,comments:false,likes:false,reviews:false});
 await assertFails(updateDoc(doc(bob,path),{likes:true}));
});
test('saves persist; owners cannot review their own restaurant',async()=>{
 await api.saveRestaurant('alice','cafe',true);assert.equal((await db.doc('users/alice/savedRestaurants/cafe').get()).exists,true);
 await api.saveRestaurant('alice','cafe',false);assert.equal((await db.doc('users/alice/savedRestaurants/cafe').get()).exists,false);
 await api.review('alice','cafe',{rating:4,text:'A pleasant meal'});assert.equal((await db.doc('restaurants/cafe/reviews/alice').get()).data().rating,4);
 await assert.rejects(api.review('bob','cafe',{rating:5,text:'Own review'}));await assert.rejects(api.editRestaurant('alice','cafe',{name:'Cafe',description:'changed',hours:''}));
});

test('review details validate, edits keep one review and preserve the original date', async () => {
  const ref = db.doc('restaurants/cafe/reviews/alice');
  const original = { rating: 4, text: 'A pleasant meal', details: { taste: 5, value: 4, recommended: true } };
  await api.review('alice', 'cafe', original);
  const date = (await ref.get()).get('createdAt');
  assert.deepEqual((await ref.get()).get('details'), original.details);
  await assert.rejects(api.review('alice', 'cafe', { ...original, details: { taste: 6 } }), { name: 'ZodError' });
  await assert.rejects(api.review('alice', 'cafe', { ...original, details: { verifiedVisit: true } }), { name: 'ZodError' });
  await api.review('alice', 'cafe', { rating: 3, text: 'Updated my review' });
  const legacyEdit = await ref.get();
  assert.deepEqual(legacyEdit.get('details'), original.details);
  assert.ok(legacyEdit.get('createdAt').isEqual(date));
  assert.ok(legacyEdit.get('updatedAt').toMillis() >= date.toMillis());
  await api.review('alice', 'cafe', { rating: 2, text: 'New details', details: { recommended: false } });
  assert.deepEqual((await ref.get()).get('details'), { recommended: false });
  assert.equal((await db.collection('restaurants/cafe/reviews').count().get()).data().count, 1);
});

test('Firestore null authorship filter excludes legacy rows where the field is missing', async () => {
  const reviews = db.collection('restaurants/cafe/reviews');
  await reviews.doc('legacy-personal').set({ rating: 4, text: 'Legacy personal review' });
  await reviews.doc('explicit-personal').set({ rating: 5, text: 'New personal review', authorRestaurantId: null });
  await reviews.doc('business').set({ rating: 1, text: 'Business review', authorRestaurantId: 'cafe' });
  const visible = await reviews.where('authorRestaurantId', '==', null).get();
  assert.deepEqual(visible.docs.map(row => row.id).sort(), ['explicit-personal']);
});

test('signed-in rating summaries use real valid reviews and exclude moderated content', async () => {
  await db.doc('restaurants/cafe/reviews/alice').set({rating: 4, text: 'Review one'});
  await db.doc('restaurants/cafe/reviews/carol').set({rating: 5, text: 'Review two'});
  await db.doc('restaurants/cafe/reviews/bad-legacy').set({rating: 10, text: 'Invalid rating'});
  await db.doc('moderationArchives/hidden-review').set({data: {rating: 1, text: 'Hidden'}});
  const fixtureQuery = firestore => query(collection(firestore, 'restaurants/cafe/reviews'), where('rating', 'in', [1, 2, 3, 4, 5]));
  const summary = firestore => getAggregateFromServer(fixtureQuery(firestore), { reviews: count(), rating: average('rating') });
  await assertFails(summary(env.unauthenticatedContext().firestore()));
  await assertFails(summary(env.authenticatedContext('alice').firestore()));
  const result = await firestoreServices(db,{}).reviewSummary('cafe');
  const data = {reviews:result.count,rating:result.average};
  assert.deepEqual(data, { reviews: 2, rating: 4.5 });
});

test('incomplete drafts stay private and do not create restaurant or email records',async()=>{
 await useBusinessAccount('alice');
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
 await assertFails(getDoc(doc(alice, 'restaurants/cafe')));
 await syncRestaurantProjection(db, 'cafe');
 const publicMenu = (await assertSucceeds(getDoc(doc(alice, 'publicRestaurants/cafe')))).get('menuItems');
 assert.deepEqual(publicMenu.map(({id, name, category, priceCents, currency}) =>
   ({id, name, category, priceCents, currency})), items);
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
  await useBusinessAccount('alice');
  const listing = db.doc('restaurants/directory-cafe');
  const reviewer = env.authenticatedContext('bob').firestore();
  const customerListing = doc(reviewer, 'publicRestaurants', listing.id);
  const customerReview = doc(reviewer, listing.collection('reviews').doc('bob').path);
  await listing.set(directoryListing);
  await syncRestaurantProjection(db, listing.id);
  await assertFails(getDoc(doc(reviewer, listing.path)));
  const beforeClaim = await assertSucceeds(getDoc(customerListing));
  assert.equal(beforeClaim.get('name'), directoryListing.name);
  assert.equal(beforeClaim.get('claimable'), true);
  assert.equal(beforeClaim.get('managerUids'), undefined);
  await assert.rejects(api.claimRestaurant('bob', claimRequest), {message: 'A business account is required.'});
  await assert.rejects(api.claimRestaurant('alice', {...claimRequest, restaurantId: 'cafe'}));
  await api.claimRestaurant('alice', claimRequest);
  await api.claimRestaurant('alice', claimRequest);
  assert.equal((await db.collection('businessEmailOutbox').get()).size, 2);
  assert.deepEqual((await listing.get()).data(), directoryListing);
  assert.equal((await db.doc('restaurants/alice').get()).exists, false);
  const application = (await db.doc('businessApplications/alice').get()).data();
  assert.equal(application.claimRestaurantId, listing.id);
  assert.equal(application.status, 'pending');
  await syncRestaurantProjection(db, listing.id);
  const pendingListing = await assertSucceeds(getDoc(customerListing));
  assert.deepEqual(pendingListing.data(), beforeClaim.data());
  await api.review('bob', listing.id, {rating: 5, text: 'Great coffee.'});
  const pendingReview = (await assertSucceeds(getDoc(customerReview))).data();
  assert.equal(pendingReview.uid, 'bob');
  assert.equal(pendingReview.rating, 5);
  assert.equal(pendingReview.text, 'Great coffee.');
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
  await syncRestaurantProjection(db, listing.id);
  const publicApproved = await assertSucceeds(getDoc(customerListing));
  assert.equal(publicApproved.get('verificationStatus'), 'approved');
  assert.equal(publicApproved.get('claimable'), false);
  assert.equal(publicApproved.get('followerCount'), 3);
  assert.equal(publicApproved.get('ownerUid'), undefined);
  assert.deepEqual((await assertSucceeds(getDoc(customerReview))).data(), pendingReview);
  await api.editRestaurant('alice', listing.id, {name: approved.name, description: 'Owner update', hours: ''});
  const notices = await db.collection('users/alice/notifications').get();
  assert.equal(notices.size, 2);
  assert.ok(notices.docs.every(d => d.data().targetId === listing.id));
});

test('claims can be corrected and competing approvals grant management only once', async () => {
  await useBusinessAccount('alice');
  const listing = db.doc('restaurants/directory-cafe');
  await listing.set(directoryListing);
  await db.doc('restaurants/cafe').update({ managerUids: [] });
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

const testAuth={getUser:async uid=>({uid})};
const postInput=(uid,requestedId)=>({
  authorUid:uid,authorRestaurantId:requestedId,
  publishKey:'signed-post',caption:'An update from the café',category:'Cafe',
  businessRestaurantId:null,media:[],kind:'post',
});

test('business activity uses restaurant references and keeps private account details out of responses', async () => {
  await useBusinessAccount('bob');
  await db.doc('users/bob').set({email:'private@example.test',draft:{businessBio:'A stale owner biography'}},{merge:true});
  await db.doc('publicProfiles/bob').set({avatarId:'old-personal-image'});
  const services=firestoreServices(db,testAuth);
  assert.deepEqual(await services.publicProfile('bob'),{restaurantId:'cafe'});
  assert.equal(await services.getPublicAvatar('bob'),null);
  assert.equal(await services.getAvatar('bob'),'old-personal-image');
  await assert.rejects(services.setAvatar('bob','another-personal-image'),{status:403});
  await assert.rejects(services.publish('forged-post',postInput('alice','cafe')),{status:403});
  await services.publish('brand-post',postInput('bob'));
  const post=(await db.doc('posts/brand-post').get()).data();
  assert.equal(post.authorRestaurantId,'cafe');
  assert.equal(post.authorUid,'bob');
  assert.equal(post.authorName,undefined);
  assert.equal(post.authorHandle,undefined);
  await api.follow('bob','user','alice',true,'cafe');
  const notification=(await db.collection('users/alice/notifications').get()).docs[0].data();
  assert.equal(notification.actorRestaurantId,'cafe');
  assert.equal(notification.actorName,undefined);
  assert.equal((await db.doc('users/alice/followers/bob').get()).data().actorRestaurantId,'cafe');
  await assert.rejects(api.follow('alice','user','bob',true),{status:409});
});

test('café edits use current authorization and identity survives a transfer', async () => {
  const services=firestoreServices(db,testAuth);
  await useBusinessAccount('bob');
  await services.publish('brand-post',postInput('bob','cafe'));
  await api.editRestaurant('bob','cafe',{name:'The Renamed Café'});
  await api.decideRename({uid:'staff',admin:true},'cafe',{status:'approved',revision:1});
  await api.restaurantMedia('bob','cafe',{logoId:'11111111-1111-4111-8111-111111111111'});
  assert.equal((await db.doc('restaurants/cafe').get()).data().name,'The Renamed Café');
  assert.equal((await db.doc('posts/brand-post').get()).data().authorRestaurantId,'cafe');
  await db.doc('restaurants/cafe').update({ownerUid:'alice',managerUids:['alice']});
  await assert.rejects(services.publicProfile('bob'),{status:404});
  await assert.rejects(services.editPost('brand-post','bob',{caption:'Unauthorized',expectedRevision:0}),{status:403});
  await assert.rejects(services.deletePost('brand-post','bob'),{status:403});
  await assert.rejects(api.restaurantMedia('bob','cafe',{logoId:null}),{status:403});
  await services.editPost('brand-post','alice',{caption:'Managed by the successor',expectedRevision:0});
  await db.doc('restaurants/cafe').update({suspended:true});
  await assert.rejects(services.deletePost('brand-post','alice'),{status:403});
  await assert.rejects(api.editRestaurant('alice','cafe',{name:'Suspended edit'}),{status:403});
  await db.doc('restaurants/cafe').update({suspended:false});
  await services.deletePost('brand-post','alice');
  assert.equal((await db.doc('posts/brand-post').get()).exists,false);
});

test('personal and explicit business roles can coexist without sharing presentation snapshots', async () => {
  const services=firestoreServices(db,testAuth);
  await services.publish('personal-post',postInput('bob',null));
  await services.publish('brand-post',postInput('bob','cafe'));
  assert.equal((await db.doc('posts/personal-post').get()).data().authorName,'Bob');
  assert.equal((await db.doc('posts/brand-post').get()).data().authorName,undefined);
  await useBusinessAccount('bob');
  await assert.rejects(services.publish('explicit-personal',postInput('bob',null)),{status:403});
  await assert.rejects(services.publish('brand-post',postInput('bob',null)),{status:409});
  await db.doc('restaurants/cafe-two').set({name:'Another Café',verificationStatus:'approved',managerUids:['bob']});
  await assert.rejects(services.publish('ambiguous-post',postInput('bob')),{status:403});
  await assert.rejects(services.publish('selected-post',{...postInput('bob','cafe-two'),businessRestaurantId:'cafe'}),{status:400,errorCode:'business_story_restaurant_mismatch'});
  assert.equal((await db.doc('posts/selected-post').get()).exists,false);
  await services.publish('selected-post',postInput('bob','cafe-two'));
  assert.equal((await db.doc('posts/selected-post').get()).data().authorRestaurantId,'cafe-two');
  assert.equal((await db.doc('posts/selected-post').get()).data().businessRestaurantId,null);
  await db.doc('restaurants/cafe-two').update({managerUids:[]});
  await assert.rejects(services.publish('revoked-post',postInput('bob','cafe-two')),{status:403});
  assert.equal((await db.doc('posts/revoked-post').get()).exists,false);
  assert.equal((await db.doc('posts/explicit-personal').get()).exists,false);
  await db.doc('restaurants/cafe-two').update({managerUids:['bob']});
  await db.doc('restaurants/cafe-two').update({deletedAt:new Date()});
  await assert.rejects(services.publish('archived-post',postInput('bob','cafe-two')),{status:403});
});

test('restaurant and item reviews authored as a business use only the canonical restaurant ID', async () => {
  await db.doc('restaurants/reviewed').set({...directoryListing});
  await useBusinessAccount('bob');
  const services=firestoreServices(db,testAuth);
  await api.review('bob','reviewed',{rating:4,text:'Lovely café'});
  const review=(await db.doc('restaurants/reviewed/reviews/bob').get()).data();
  assert.equal(review.authorRestaurantId,'cafe');
  assert.equal(review.name,undefined);
  await services.itemReview('bob','reviewed','coffee',{
    rating:5,text:'Great coffee',expectedRevision:0,requestId:'review-business',
  });
  const item=(await db.collection('restaurants/reviewed/menuItemReviews').get()).docs[0].data();
  assert.equal(item.authorRestaurantId,'cafe');
  assert.equal(item.name,undefined);
  await assert.rejects(api.review('alice','reviewed',{rating:5,text:'Fake',authorRestaurantId:'cafe'}),{status:403});
});

test('legacy attribution needs explicit evidence and preserves prior fields in an external backup', async () => {
  const post=db.doc('posts/legacy-post');
  const original={authorUid:'bob',authorName:'Personal owner name',authorHandle:'old-owner',caption:'Original content',media:[{mediaId:'legacy-photo'}]};
  await post.set(original);
  await db.doc('posts/another-post').set(original);
  const manifest={entries:[{path:post.path,actorUid:'bob',restaurantId:'cafe',evidence:'Verified historical brand campaign record'}]};
  assert.deepEqual(await migrateBusinessActors(db,manifest),{planned:1,unchanged:0,applied:0});
  assert.deepEqual((await post.get()).data(),original);
  await assert.rejects(migrateBusinessActors(db,{entries:[{...manifest.entries[0],actorUid:'alice'}]}),/does not match/);
  await assert.rejects(migrateBusinessActors(db,manifest,{backup:async()=>{throw new Error('Backup unavailable')}}),/Backup unavailable/);
  assert.deepEqual((await post.get()).data(),original);
  let archived;
  assert.deepEqual(await migrateBusinessActors(db,manifest,{backup:async entries=>{archived=entries}}),{planned:1,unchanged:0,applied:1});
  assert.deepEqual(archived[0].prior,{authorName:original.authorName,authorHandle:original.authorHandle});
  assert.deepEqual((await post.get()).data(),{
    authorUid:'bob',authorRestaurantId:'cafe',caption:original.caption,media:original.media,
  });
  assert.deepEqual((await db.doc('posts/another-post').get()).data(),original);
  assert.deepEqual(await migrateBusinessActors(db,manifest),{planned:0,unchanged:1,applied:0});
});

test('only the current manager publishes opt-in business contacts', async () => {
  await db.doc('users/bob').update({email:'private-login@example.com'});
  await assert.rejects(
    api.editRestaurant('alice','cafe',{publicEmail:'fake@example.com'}),
    {status:403},
  );
  await assert.rejects(api.editRestaurant('bob','cafe',{publicPhone:'......'}));
  await api.editRestaurant('bob','cafe',{publicEmail:'orders@example.com',publicPhone:'+20 100 123 4567'});
  let restaurant=(await db.doc('restaurants/cafe').get()).data();
  assert.equal(restaurant.publicEmail,'orders@example.com');
  assert.equal(restaurant.publicPhone,'+20 100 123 4567');
  assert.equal(restaurant.email,undefined);
  assert.equal((await db.doc('users/bob').get()).data().email,'private-login@example.com');
  await api.editRestaurant('bob','cafe',{publicEmail:''});
  restaurant=(await db.doc('restaurants/cafe').get()).data();
  assert.equal(restaurant.publicEmail,'');
  assert.equal(restaurant.publicPhone,'+20 100 123 4567');
});

test('a revoked manager can remove their account follow without reauthorizing the business', async () => {
  await api.follow('bob','user','alice',true,'cafe');
  assert.equal((await db.doc('users/alice/followers/bob').get()).data().actorRestaurantId,'cafe');
  await db.doc('restaurants/cafe').update({managerUids:[]});
  await api.follow('bob','user','alice',false,'cafe');
  assert.equal((await db.doc('users/alice/followers/bob').get()).exists,false);
  assert.equal((await db.doc('publicProfiles/alice').get()).data().followerCount,0);
  await assert.rejects(api.follow('bob','user','alice',true,'cafe'),{status:403});
});

test('committed restaurant saves survive a metrics outage and retries do not double count',async()=>{
 const service=socialServices(db);
 let attempts=0;
 service.metric=async()=>{attempts++;throw new Error('metrics offline');};
 await service.saveRestaurant('alice','cafe',true);
 const ref=db.doc('users/alice/savedRestaurants/cafe');
 assert.equal((await ref.get()).exists,true);
 await service.saveRestaurant('alice','cafe',true);
 assert.equal(attempts,1);
 await service.saveRestaurant('alice','cafe',false);
 assert.equal((await ref.get()).exists,false);
 await assert.rejects(service.saveRestaurant('alice','missing',true),{status:404});
 assert.equal(attempts,1);
});

test('verified names stay public until an independent administrator approves the exact revision',async()=>{
  const ref=db.doc('restaurants/cafe'), request=db.doc('restaurantRenameRequests/cafe');
  const rename=name=>api.editRestaurant('bob','cafe',{name,description:'New hours'});
  const decide=(uid,admin,revision,status='approved')=>api.decideRename({uid,admin},'cafe',{status,revision});
  await rename('New Café');
  assert.equal((await ref.get()).get('name'),'Cafe');
  assert.equal((await ref.get()).get('description'),'New hours');
  assert.equal((await rename('New Café')).renamePending,true);
  assert.equal((await request.get()).get('revision'),1);
  const client=(uid,admin=false)=>doc(env.authenticatedContext(uid,{admin}).firestore(),request.path);
  await assertFails(getDoc(client('alice')));
  await assertSucceeds(getDoc(client('bob')));
  await assertSucceeds(getDoc(client('staff',true)));
  await assertFails(updateDoc(client('bob'),{status:'approved'}));
  await assertFails(updateDoc(client('staff',true),{status:'approved'}));
  await assert.rejects(decide('staff',false,1),{status:403});
  await assert.rejects(decide('bob',true,1),{status:403});
  await rename('Corrected Café');
  await assert.rejects(decide('staff',true,1),{status:409});
  await decide('staff',true,2,'rejected');
  assert.equal((await ref.get()).get('name'),'Cafe');
  await rename('Next Café');
  const outcomes=await Promise.allSettled([decide('staff',true,3),decide('staff2',true,3)]);
  assert.equal(outcomes.filter(o=>o.status==='fulfilled').length,1);
  assert.equal((await ref.get()).get('name'),'Next Café');
  assert.equal((await db.doc('publicRestaurants/cafe').get()).get('name'),'Next Café');
  assert.equal((await request.collection('decisions').get()).size,2);
  await rename('Stale proposal');
  await ref.update({managerUids:['alice'],ownerUid:'alice'});
  await assert.rejects(decide('staff',true,4),{status:409});
});
