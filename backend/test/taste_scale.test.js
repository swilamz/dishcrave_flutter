import assert from 'node:assert/strict';
import { test, after } from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { tasteService } from '../src/media/taste_match.js';

assert.match(process.env.FIRESTORE_EMULATOR_HOST || '', /^(localhost|127\.0\.0\.1):\d+$/);
const app = initializeApp({ projectId:'demo-dishcrave' });
const db = getFirestore(app);
after(() => deleteApp(app));

test('both taste discovery and direct comparison find shared dishes beyond global and combined cutoffs', async () => {
  const batch = db.batch();
  const write = (path,data) => batch.set(db.doc(path),data);
  for (const uid of ['tasteViewer','tasteFriend']) {
    write('users/'+uid,{profileComplete:true,accountKind:'reviewer'});
  }
  for(let i=0;i<225;i++) {
    write('restaurants/aaa/menuItemReviews/'+i,{uid:'other'+i,itemId:'cup',rating:2});
  }
  const menuItems = Array.from({length:96},(_,i)=>({id:'cup'+i,name:'Cup '+i}));
  write('restaurants/zzz',{name:'Cafe',verificationStatus:'approved',menuItems});
  for(const {id} of menuItems) {
    for (const uid of ['tasteViewer','tasteFriend']) {
      write('restaurants/zzz/menuItemReviews/'+uid+id,{uid,itemId:id,rating:4});
    }
  }
  await batch.commit();
  const service=tasteService(db,{getUsers:async () => ({users:[{uid:'tasteFriend'}]})});
  for(const target of [undefined,'tasteFriend']){
    const {matches}=await service.matches('tasteViewer',target);
    assert.equal(matches[0]?.count,96);
    assert.equal(matches[0]?.score,100);
  }
});
