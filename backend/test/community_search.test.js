import test from 'node:test';
import assert from 'node:assert/strict';
import {initializeApp, deleteApp} from 'firebase-admin/app';
import {getFirestore} from 'firebase-admin/firestore';
import {communitySearch,normalizeSearch} from '../src/media/community_search.js';
import {moderationArchive} from '../src/media/moderation_state.js';

test('Arabic digits, variants, punctuation and accents match restaurant normalization',()=>{
  assert.equal(normalizeSearch('أَكْلـة ١۲٣، کُشرى café'),'اكله 123 كشري cafe');
});

test('full community pages, including non-posters, respect both block directions and moderation',async t=>{
  assert.match(process.env.FIRESTORE_EMULATOR_HOST??'',/^(localhost|127\.0\.0\.1):\d+$/);
  const app=initializeApp({projectId:'demo-dishcrave-search'});
  const db=getFirestore(app);
  const search=communitySearch(db,{getUsers:async ids=>({users:ids.map(({uid})=>({uid,disabled:uid==='disabled'}))})});
  t.after(async()=>{search.close();await deleteApp(app);});
  const batch=db.batch();
  for (const id of ['a','b','hidden','blocked','disabled','business','noPosts']){
    batch.set(db.doc('users/'+id),{displayName:'كُشرى',handle:'cafe',email:'private',profileComplete:true,accountKind:id==='business'?'business':'critic'});
  }
  for(let i=0;i<56;i++)batch.set(db.doc('posts/example-'+i),{caption:'كشري',category:'Food',media:[{mediaId:'pic'}],authorUid:i===55?'blocked':'a',createdAt:new Date()});
  batch.set(db.doc('users/viewer/blockedUsers/hidden'),{});
  batch.set(db.doc('users/blocked/blockedUsers/viewer'),{});
  batch.set(moderationArchive(db,db.doc('posts/example-54')),{held:true});
  batch.set(db.doc('posts/restaurant-post'),{caption:'espresso',authorRestaurantId:'coffeehouse',
    authorUid:'private-manager',authorHandle:'private-handle',publishKey:'private-key',
    media:[{mediaId:'public-pic',width:720,height:900,internal:'private-note'}],createdAt:new Date()});
  await batch.commit();
  const result=await search.read('viewer',{kind:'posts',query:'espresso'});
  assert.equal(result.docs.length,1);
  assert.equal(result.docs[0].data.authorRestaurantId,'coffeehouse');
  assert.equal(result.docs[0].data.media[0].width,720);
  assert.ok(!JSON.stringify(result).includes('private'));
  assert.equal((await search.read('viewer',{kind:'posts',query:'private'})).docs.length,0);
  for(const kind of ['people','posts']){
    let after;
    const ids=[];
    do{
      const page=await search.read('viewer',{kind,query:'كشري',limit:kind==='people'?2:12,after});
      assert.ok(!JSON.stringify(page).includes('private'));
      ids.push(...page.docs.map(r=>r.id));
      after=page.after;
    }while(after);
    if(kind==='people')assert.deepEqual(ids.sort(),['a','b','noPosts']);
    else {assert.equal(new Set(ids).size,54);assert.equal(ids.length,54);}
  }
  await db.doc('users/a/blockedUsers/viewer').set({});
  assert.equal((await search.read('viewer',{kind:'posts',query:'كشري'})).docs.length,0);
});
