import assert from 'node:assert/strict';
import { test, after } from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { dishPickService } from '../src/media/dish_pick.js';

assert.match(process.env.FIRESTORE_EMULATOR_HOST || '', /^(localhost|127\.0\.0\.1):\d+$/);
const app = initializeApp({projectId:'demo-dishcrave'});
const db = getFirestore(app);
after(() => deleteApp(app));

test('DishPick keeps viewer ratings, legacy customers and later restaurants past 200 reviews',async()=>{
  const batch=db.batch();
  const write=(path,data)=>batch.set(db.doc(path),data);
  for(let i=0;i<71;i++){
    write('publicRestaurants/pick'+String(i).padStart(2,'0'),{
      name:'Cafe '+i,verificationStatus:'approved',menuItems:[{id:'cup',name:'Cup'}],
    });
  }
  const reviews='restaurants/pick00/menuItemReviews/';
  for(let i=0;i<220;i++) write(reviews+i,{uid:'guest'+i,itemId:'cup',rating:4});
  write(reviews+'z',{uid:'viewer',itemId:'cup',rating:1,authorRestaurantId:null});
  write(reviews+'business',{uid:'owner',itemId:'cup',rating:5,authorRestaurantId:'other'});
  write('restaurants/pick00/menuItemStats/cup',{average:5,count:222});
  write('restaurants/pick70/menuItemReviews/last',{uid:'viewer',itemId:'cup',rating:5});
  await batch.commit();
  const service=dishPickService(db,{matches:async()=>{}});
  const results=new Map();
  let after;
  do {
    const page=await service.load('viewer',after);
    for(const row of page.restaurants){
      assert.ok(!results.has(row.id));
      results.set(row.id,row.menuItems[0]);
    }
    after=page.next;
  }while(after);
  const first=results.get('pick00');
  assert.equal(first.disliked,true);
  assert.equal(first.count,221);
  assert.equal(first.average,881/221);
  assert.equal(results.get('pick70').tried,true);
  assert.equal(results.get('pick70').average,5);
  assert.equal(results.get('pick69').average,null);
});
