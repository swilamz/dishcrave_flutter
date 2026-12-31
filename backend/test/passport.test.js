import {test} from 'node:test';
import assert from 'node:assert/strict';
import {passportService} from '../src/media/passport.js';

const visit={id:'cafe',date:'2026-12-21',dish:'Tea',rating:5,cents:3000,area:'',cuisine:''};
function fixture(){
  const data=new Map([['restaurants/cafe',{name:'Cafe',ownerUid:'secret',verificationStatus:'approved'}]]);
  const doc=path=>({path,id:path.split('/').at(-1)});
  const read=ref=>({ref,id:ref.id,exists:data.has(ref.path),data:()=>data.get(ref.path)});
  const query=(name,group=false)=>({
    doc:key=>doc(name+"/"+key),
    where(field,op,uid){assert.deepEqual([field,op,uid],['uid','==','me']);return this;},
    select(){return this;},orderBy(){return this;},
    startAfter(ref){this.after=ref.path;return this;},
    limit(n){this.size=n;return this;},
    async get(){return {docs:[...data.keys()].sort().filter(p=>
      (group?p.split('/').at(-2)===name:p.startsWith(name+'/'))&&(!this.after||p>this.after))
      .slice(0,this.size).map(p=>read(doc(p)))};},
  });
  const db={doc,collectionGroup:name=>query(name,true),collection:name=>query(name),
    getAll:async(...refs)=>refs.map(read),
    runTransaction:fn=>fn({get:async ref=>read(ref),set:(ref,row)=>data.set(ref.path,row)})};
  return {data,service:passportService(db)};
}
test('passport limits review history to the viewer and advances past filtered pages',async()=>{
  const {data,service}=fixture();
  for(let i=0;i<80;i++)data.set('restaurants/cafe/reviews/a'+i,{uid:'other'});
  data.set('restaurants/cafe/reviews/b',{uid:'me',authorRestaurantId:'brand'});
  data.set('restaurants/cafe/reviews/me',{uid:'me',rating:5,private:'secret'});
  const first=await service.history('me',{group:'reviews'});
  assert.deepEqual(first.rows,[]);
  assert.ok(first.after);
  const last=await service.history('me',{group:'reviews',after:first.after});
  assert.deepEqual(last.rows,[{rid:'cafe',rating:5,paid:null,itemId:null,createdAt:null}]);
  await assert.rejects(service.history('me',{group:'visits',after:'users/other/passportVisits/key'}));
  await assert.rejects(service.history('me',{group:'reviews',uid:'other'}));
});
test('private stamps are idempotent, isolated and rejected during closure or suspension',async()=>{
  const {data,service}=fixture();
  await service.stamp('me',visit);
  await service.stamp('me',{...visit,rating:3});
  assert.deepEqual((await service.history('me',{group:'visits'})).rows,[{...visit,rating:3}]);
  assert.deepEqual((await service.history('other',{group:'visits'})).rows,[]);
  await assert.rejects(service.stamp('me',{...visit,uid:'other'}));
  await assert.rejects(service.stamp('me',{...visit,cents:-1}));
  assert.doesNotMatch(JSON.stringify(await service.venues({ids:['cafe']})),/secret/);
  data.set('accountClosureJobs/me',{});
  await assert.rejects(service.stamp('me',visit),{status:403});
  data.get('restaurants/cafe').suspended=true;
  await assert.rejects(service.stamp('other',visit),{status:404});
  assert.deepEqual(await service.venues({ids:['cafe']}),{venues:[]});
});
