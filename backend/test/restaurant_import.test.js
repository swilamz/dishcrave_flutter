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

import { execFileSync } from 'node:child_process';
import { validateEnrichmentManifest, planEnrichment, reviewImport, applyImport } from '../src/media/restaurant_import.js';
import { authenticatedRestaurant } from '../src/media/public_discovery.js';

const sample = source.restaurants[0];
const checkedAt = sample.researchedAt;
const address = sample.address;
const sourceUrl = sample.sources[0].url;
const pinned = {
  latitude: 31.2, longitude: 29.9,
  locationEvidence: { address, latitude: 31.2, longitude: 29.9, sourceUrl, checkedAt,
    confidence: 'high', precision: 'branch', sourceType: 'field_check',
    method: 'Matched synthetic test entry', reviewer: 'Test fixture' },
};
const hours = '09:00–22:00 daily';
const windows = [{ start: '09:00', end: '22:00' }];
const schedule = {
  hours, hoursEvidence: { hours, address, sourceUrl, checkedAt },
  openingSchedule: {
    sourceUrl, address, checkedAt, timezone: 'Africa/Cairo',
    week: Object.fromEntries(['mon','tue','wed','thu','fri','sat','sun'].map(day => [day, windows])),
    exceptions: { '2027-01-01': [] },
  },
};
const v2 = { ...source, schemaVersion: 2, restaurants: [{ ...sample, ...pinned, ...schedule, publicPhone: '+20123456789' }] };
const original = { id: sample.id, ...restaurantImportData(sample, manifestHash(source)), followerCount: 9 };
const menu = { menuItems: [{ ...sample.menuItems[0], id:'fixture', name:'Fixture' }],
  menuScope: sample.menuScope, menuVerifiedAt: checkedAt, menuSourceUrl: sample.menuSourceUrl, menuFreshness: 'Test excerpt.' };
function proposal(changes) {
  return { schemaVersion:2, project:source.project, researchedAt:checkedAt,
    enrichments:[{ id:sample.id, branch:sample.branch, address, sources:sample.sources, changes }] };
}

test('v2 projects reviewed branch schedules, pins and contacts without reviewer notes', () => {
  const m=validateRestaurantManifest(v2);
  const row=restaurantImportData(m.restaurants[0], manifestHash(m), 2);
  const view=authenticatedRestaurant(sample.id,row);
  assert.equal(view.latitude,pinned.latitude);
  assert.equal(view.locationEvidence.reviewer,undefined);
  assert.equal(view.publicPhone,'+20123456789');
  assert.deepEqual(view.openingSchedule,schedule.openingSchedule);
  assert.equal(row.publicDiscovery,undefined);
  assert.equal(row.ownerUid,undefined);
});

test('new import and enrichment fail closed on bad provenance and schedule metadata', () => {
  for(const changes of [
    { ...pinned, latitude:31.4 },
    { ...pinned, locationEvidence:undefined },
    { ...pinned, locationEvidence:{ ...pinned.locationEvidence, reviewer:'' } },
    { ...pinned, locationEvidence:{ ...pinned.locationEvidence, sourceUrl:'https://unlisted.test/' } },
    { ...schedule, openingSchedule:{...schedule.openingSchedule, timezone:'Europe/London'} },
    { ...schedule, openingSchedule:{...schedule.openingSchedule, week:{...schedule.openingSchedule.week, mon:[{start:'24:00',end:'25:00'}]}} },
    { ...schedule, hoursEvidence:{...schedule.hoursEvidence, hours:'24/7'} },
    { ...schedule, openingSchedule:{ ...schedule.openingSchedule,address:'wrong location'} },
    { ...schedule, openingSchedule:{ ...schedule.openingSchedule, checkedAt:'2099-01-01'} },
    { ...menu,menuItems:[{...menu.menuItems[0],reviewStatus:'pending'}] },
    { ...menu,menuItems:[{...menu.menuItems[0],currency:'USD'}] },
    { ownerUid:'spoofed' }, { customerRating:{count:200} }, { publicDiscovery:true },
  ]) {
    assert.throws(()=>validateEnrichmentManifest(proposal(changes)));
    assert.throws(()=>validateRestaurantManifest({...v2,restaurants:[{...sample,...changes}]}));
  }
  assert.throws(()=>validateEnrichmentManifest(proposal({menuItems:menu.menuItems})));
  assert.throws(()=>validateEnrichmentManifest(proposal({address:'Changed canonical address'})));
});

test('matching branch aliases cannot be imported under a second id', () => {
  const row={...v2.restaurants[0],id:'alex-another-id',name:'Delices',sourceBusinessName:'Delices', nameAr:''};
  assert.equal(importPlan(validateRestaurantManifest({...v2,restaurants:[row]}),[original])[0].action,'preserve');
  assert.throws(()=>validateRestaurantManifest({...v2,restaurants:[...v2.restaurants,row]}),/Duplicate/);
});

test('additive proposal keeps menu identity, social data, old dates and repeat idempotency', () => {
  const m=validateEnrichmentManifest(proposal({...menu,...pinned,...schedule}));
  const [entry]=planEnrichment(m,[original]);
  assert.equal(entry.action,'enrich');
  const updated={...original,...entry.patch};
  assert.deepEqual(updated.menuItems.slice(0,-1),sample.menuItems);
  assert.equal(updated.menuItems.at(-1).id,'fixture');
  assert.equal(updated.menuVersion,2);
  assert.equal(updated.menuVerifiedAt,original.menuVerifiedAt);
  assert.equal(updated.followerCount,9);
  assert.equal(original.menuItems.length,sample.menuItems.length);
  assert.equal(planEnrichment(m,[updated])[0].action,'preserve');
  const missing={...original,menuItems:[{ ...sample.menuItems[0],priceCents:null }]};
  const prices=validateEnrichmentManifest(proposal({...menu,menuItems:[sample.menuItems[0]]}));
  const fixed=planEnrichment(prices,[missing])[0].patch;
  assert.deepEqual(fixed.menuItems,[sample.menuItems[0]]);
});

test('ownership, branch drift, conflicting prices and independently verified data require review and produce no patch', () => {
  const m=validateEnrichmentManifest(proposal({...pinned,...schedule,...menu}));
  for(const delta of [{ownerUid:'owner'}, {managerUids:['manager']}, {verificationStatus:'approved'},
    {listingKind:'managed'}, {address:'Address corrected by staff'}, {branch:'Another branch'},
    {latitude:31.1}, {hours:'09:00–20:00'}, {menuUpdatedBy:'owner'}, {managementReviewRequired:true},
    {menuItems:[{...menu.menuItems[0],priceCents:123}]},
    {menuItems:[{...menu.menuItems[0],id:'legacy-id'}]},
    {menuItems:[{...menu.menuItems[0],name:'Different item'}]},
    {suspended:true}, {importProvider:'different-importer'}]) {
    const [entry]=planEnrichment(m,[{...original,...delta}]);
    assert.equal(entry.action,'review',JSON.stringify(delta));
    assert.ok(entry.conflicts.length>0);
    assert.equal(entry.patch,undefined);
  }
  assert.equal(planEnrichment(m,[])[0].action,'review');
});

test('CLI refuses emulator settings, credentials-free fixture writes and unknown flags', () => {
  const run=(args,env={})=>execFileSync(process.execPath,['scripts/import-alexandria.mjs',...args],
    {env:{...process.env,...env},stdio:'pipe'});
  assert.throws(()=>run(['--apply','--offline']),/offline/i);
  assert.throws(()=>run(['--offline','--unexpected']),/unknown/i);
  for(const key of ['FIRESTORE_EMULATOR_HOST','FIREBASE_AUTH_EMULATOR_HOST']) {
    assert.throws(()=>run([],{[key]:'127.0.0.1:9999'}),/emulator/i);
  }
  // Exercise the project guard independently of the parent emulator settings.
  const offlineEnv = {
    FIRESTORE_EMULATOR_HOST: '', FIREBASE_AUTH_EMULATOR_HOST: '',
    FIREBASE_PROJECT_ID: '',
  };
  assert.throws(() => run(['--offline'], {
    ...offlineEnv, FIREBASE_PROJECT_ID: 'demo-dishcrave',
  }), /Project mismatch/);
  const result=JSON.parse(run(['--offline'],offlineEnv));
  assert.equal(result.mode,'offline-dry-run');
  assert.ok(result.plan.every(p=>p.action==='preserve'));
});

import { publicRestaurant } from '../src/media/public_discovery.js';

test('new partial source follows added items, keeping old dates off new dishes and notes private',()=>{
  const link='https://example.test/branch?tracking=private';
  const change={...menu,menuSourceUrl:link};
  const input=proposal(change);
  input.enrichments[0].sources=[...sample.sources,{url:link,checkedAt,purpose:'Test menu'}];
  const [entry]=planEnrichment(validateEnrichmentManifest(input),[original]);
  const updated={...original,...entry.patch,publicDiscovery:true};
  for(const view of [authenticatedRestaurant(original.id,updated),publicRestaurant(original.id,updated,{detail:true})]) {
    assert.equal(view.menuSourceUrl,undefined);
    assert.equal(view.menuVerifiedAt,undefined);
    assert.equal(view.menuItems[0].menuSourceUrl,original.menuSourceUrl);
    assert.equal(view.menuItems.at(-1).menuSourceUrl,'https://example.test/branch');
    assert.equal(view.menuItems.at(-1).menuVerifiedAt,checkedAt);
    assert.equal(view.menuItems.at(-1).menuFreshness,undefined);
    assert.ok(!JSON.stringify(view).includes('tracking=private'));
  }
});

test('real expansion is distinct from baseline with priced dishes, reviewed hours and trusted pins', async()=>{
  const expansion=validateRestaurantManifest(JSON.parse(await readFile('../data/alexandria_expansion.json','utf8')));
  assert.ok(expansion.restaurants.length>=10);
  assert.ok(importPlan(expansion,source.restaurants).every(p=>p.action==='create'));
  const records=expansion.restaurants.map(r=>({id:r.id,...restaurantImportData(r,manifestHash(expansion),2)}));
  assert.ok(importPlan(expansion,records).every(p=>p.action==='preserve'));
  assert.ok(records.some(row=>row.locationEvidence));
  assert.ok(records.some(row=>row.openingSchedule));
  for(const row of records) {
    const projected=authenticatedRestaurant(row.id,row);
    assert.equal(projected.locationEvidenceVerified,!!row.locationEvidence);
    assert.equal(!!projected.openingSchedule,!!row.openingSchedule);
    assert.equal(projected.menuItems.length,row.menuItems.length);
    assert.ok(projected.menuItems.some(item=>item.priceCents>0));
    assert.equal(projected.claimable,true);
    assert.equal(row.publicDiscovery,undefined);
    assert.equal(projected.research?.reviewer,undefined);
  }
});

test('isolated transactional rehearsal rejects stale approval, preserves conflicts, and cannot double apply',async()=>{
  const originalRows=source.restaurants.map(row=>({id:row.id,...restaurantImportData(row,manifestHash(source))}));
  const records=new Map(originalRows.map(({id,...row})=>['restaurants/'+id,row]));
  const ref=path=>({path,collection:name=>({doc:key=>ref(path+'/'+name+'/'+key)})});
  const snapshot=()=>({docs:Array.from(records).filter(([key])=>key.startsWith('restaurants/'))
    .map(([key,row])=>({id:key.split('/')[1],data:()=>row,updateTime:{seconds:1,nanoseconds:2}}))});
  const db={doc:ref,collection:path=>({collectionPath:path}),runTransaction:callback=>callback({
    get:key=>key.collectionPath?snapshot():{exists:records.has(key.path)},
    create:(key,row)=>{assert.ok(!records.has(key.path));records.set(key.path,row);},
    update:(key,row)=>records.set(key.path,{...records.get(key.path),...row}),
  })};
  const {canonicalRows}=await import('../src/media/restaurant_import.js');
  for(const type of ['expansion','enrichment']){
    const validate=type==='expansion'?validateRestaurantManifest:validateEnrichmentManifest;
    const manifest=validate(JSON.parse(await readFile('../data/alexandria_'+type+'.json','utf8')));
    const {planHash,entries}=reviewImport(manifest,canonicalRows(snapshot()));
    const previous=new Map(records);
    await assert.rejects(applyImport(db,manifest,'stale','fixture'),/Stale/);
    assert.deepEqual(records,previous);
    const result=await applyImport(db,manifest,planHash,'fixture');
    assert.equal(result.created,entries.filter(e=>e.action==='create').length);
    assert.equal(result.enriched,entries.filter(e=>e.action==='enrich').length);
    for(const row of entries.filter(e=>e.action==='review')){
      const path='restaurants/'+row.id;
      assert.equal(records.get(path),previous.get(path));
    }
    const after=new Map(records);
    assert.equal((await applyImport(db,manifest,planHash,'fixture')).alreadyApplied,true);
    assert.deepEqual(records,after);
    assert.ok(reviewImport(manifest,canonicalRows(snapshot())).entries.every(e=>['review','preserve'].includes(e.action)));
  }
  assert.equal(snapshot().docs.length,20);
});

test('a secondary price cites its own reviewed source and preserves the primary menu evidence', async()=>{
  const data=JSON.parse(await readFile('../data/alexandria_expansion.json','utf8'));
  const row=validateRestaurantManifest(data).restaurants.find(r=>r.id==='alex-dominos-smouha');
  const view=authenticatedRestaurant(row.id,restaurantImportData(row,'fixture',2));
  for(const item of view.menuItems){
    assert.equal(new URL(item.menuSourceUrl).hostname,item.id==='pepperoni-medium'?'drivethruindex.com':'store.dominos.com.eg');
  }
  const entry=data.restaurants.find(r=>r.id===row.id).itemSources[0];
  entry.id='absent';
  assert.throws(()=>validateRestaurantManifest(data),/Unknown dish/);
  entry.id='pepperoni-medium';
  entry.url='https://example.org/unreviewed';
  assert.throws(()=>validateRestaurantManifest(data),/unreviewed/);
});
