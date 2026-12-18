// Isolated demo project only; seeds token documents directly, never queues email.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
const host=process.env.FIRESTORE_EMULATOR_HOST;
const hosting=process.env.WEBSITE_SMOKE_ORIGIN;
assert.match(host||'',/^127\.0\.0\.1:\d+$/);
assert.match(hosting||'',/^http:\/\/127\.0\.0\.1:\d+$/);
assert.equal(process.env.GCLOUD_PROJECT,'demo-dishcrave');
assert.equal(process.env.GOOGLE_CLOUD_PROJECT,'demo-dishcrave');
const mode=process.env.WAITLIST_SMOKE_MODE;
assert(['closed','unconfigured'].includes(mode));
const docs='http://'+host+'/v1/projects/demo-dishcrave/databases/(default)/documents';
const admin={Authorization:'Bearer owner','Content-Type':'application/json'};
const collections=['waitlistEntries','waitlistDeduplication','waitlistConfirmations','waitlistUnsubscribes','waitlistFollowUps','waitlistEmailOutbox','waitlistRateLimits'];
async function read(url,headers=admin){const r=await fetch(url,{headers});assert.equal(r.status,200,await r.clone().text());return r.json();}
async function seed(path,fields){const r=await fetch(docs+'/'+path,{method:'PATCH',headers:admin,body:JSON.stringify({fields})});assert.equal(r.status,200,await r.text());}
async function post(route,body,status,expected){const r=await fetch(hosting+'/api/waitlist/'+route,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});assert.equal(r.status,status,await r.clone().text());const j=await r.json();for(const [key,value] of Object.entries(expected))assert.equal(j[key],value);console.log('PASS',route,status,JSON.stringify(expected));}
for(const c of collections)assert.equal((await read(docs+'/'+c)).documents?.length||0,0,c);
const health=await fetch(hosting+'/api/waitlist/health');assert.equal(health.status,503,await health.clone().text());assert.deepEqual(await health.json(),{ok:false,service:'dishcrave-waitlist'});assert.match(health.headers.get('cache-control')||'',/no-store/);console.log('PASS actual Hosting rewrite health 503',mode);
for (const path of ['/?lang=en','/ar/?lang=ar']) {
  const response = await fetch(hosting + path);
  assert.equal(response.status, 200);
  const preview = (await response.text()).match(/\/(assets\/explore-v\d+\.webp)/)?.[1];
  assert(preview, 'The homepage includes a versioned Explore preview');
  const image = await fetch(hosting + '/' + preview);
  assert.equal(image.status, 200);
  assert.match(image.headers.get('content-type') || '', /^image\/webp/);
  console.log('PASS Hosting', path, 'and Explore image');
}
await post('consumer',{email:'fixture@example.test',locale:'en'},503,{error:'registration_unavailable'});
await post('business',{email:'fixture@example.test',restaurantName:'Fixture only'},503,{error:'registration_unavailable'});
for(const c of collections){assert.equal((await read(docs+'/'+c)).documents?.length||0,0,c);const publicRead=await fetch(docs+'/'+c);assert.equal(publicRead.status,403,c);}
console.log('PASS all seven collections empty after closed submissions; anonymous list denied');
if(mode==='unconfigured'){
  console.log('PASS explicit enabled flag cannot open admissions without either configured sender');
}else{
const str=stringValue=>({stringValue});const hash=t=>createHash('sha256').update(t).digest('hex');
const confirm='a'.repeat(64),unsub='b'.repeat(64),id='paused-admission-fixture';
await seed('waitlistEntries/'+id,{type:str('consumer'),status:str('pending_confirmation'),confirmationStatus:str('pending'),marketingConsent:{booleanValue:true}});
await seed('waitlistConfirmations/'+hash(confirm),{entryId:str(id),type:str('consumer'),expiresAt:{timestampValue:new Date(Date.now()+3600000).toISOString()}});
await seed('waitlistUnsubscribes/'+hash(unsub),{entryId:str(id)});
await post('confirm',{token:confirm},200,{confirmed:true,type:'consumer'});
await post('confirm',{token:confirm},409,{error:'token_used'});
await post('unsubscribe',{token:unsub},200,{unsubscribed:true});
await post('unsubscribe',{token:unsub},200,{unsubscribed:true});
const entry=await read(docs+'/waitlistEntries/'+id);assert.equal(entry.fields.status.stringValue,'unsubscribed');assert.equal(entry.fields.confirmationStatus.stringValue,'confirmed');assert.equal(entry.fields.marketingConsent.booleanValue,false);
assert.equal((await read(docs+'/waitlistEmailOutbox')).documents?.length||0,0);
console.log('PASS paused admissions preserve confirmation, idempotent unsubscribe and consent; no email jobs');
}
