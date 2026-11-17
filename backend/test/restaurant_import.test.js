import test from 'node:test';import assert from 'node:assert/strict';import{readFile}from'node:fs/promises';
import{validateRestaurantManifest,importPlan,manifestHash,restaurantImportData}from'../src/media/restaurant_import.js';
const source=JSON.parse(await readFile('../data/alexandria_restaurants.json','utf8'));
test('research manifest validates ten real identities and 44 structured partial items',()=>{
 const m=validateRestaurantManifest(source);assert.equal(m.restaurants.length,10);assert.equal(m.restaurants.reduce((n,r)=>n+r.menuItems.length,0),44);
 for(const r of m.restaurants){assert.equal(r.menuCoverage,'partial');assert.ok(r.sources.length>=2);assert.equal(r.latitude,null);assert.ok(r.menuItems.some(i=>i.priceCents===null)||r.id.includes('delices')||r.id.includes('sea-gull'));}
});
test('dry-run plan preserves managed records and repeated imports',()=>{
 const m=validateRestaurantManifest(source),row=m.restaurants[0];
 let plan=importPlan(m,[{id:'real-owner',name:row.name,address:row.address,managerUids:['owner']}]);assert.equal(plan[0].action,'preserve');assert.equal(plan[0].existingId,'real-owner');
 const hash=manifestHash(m),existing=m.restaurants.map(r=>({id:r.id,...restaurantImportData(r,hash)}));
 plan=importPlan(m,existing);assert.ok(plan.every(p=>p.action==='preserve'));
 assert.ok(importPlan(m,[{id:'starbucks',name:'starbucks',address:'alexandria egypt',managerUids:['owner']}]).every(p=>p.action==='create'));
});
test('import never fabricates verification, owners, ratings or remote media',()=>{
 for(const r of source.restaurants){const d=restaurantImportData(r,'hash');assert.deepEqual(d.managerUids,[]);assert.equal(d.ownerUid,undefined);assert.equal(d.verificationStatus,'unclaimed');assert.equal(d.rating,undefined);assert.equal(d.logoId,'');assert.equal(d.coverId,'');}
});
test('strict validation rejects poisoned ownership, unknown price types and duplicate identities',()=>{
 for(const mutate of [m=>m.restaurants[0].ownerUid='attacker',m=>m.restaurants[0].menuItems[0].priceCents='75',m=>m.restaurants.push(m.restaurants[0])]){
 const copy=structuredClone(source);mutate(copy);assert.throws(()=>validateRestaurantManifest(copy));
 }
});
