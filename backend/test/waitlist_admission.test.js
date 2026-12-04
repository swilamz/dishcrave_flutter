import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import {createWaitlistRouter} from '../src/waitlist/http.js';
import {buildWaitlistEmailTemplate} from '../src/waitlist/emails.js';

test('closed admissions fail before any Firestore writes', async t => {
  let writes = 0;
  const db = {collection(){writes++;throw Error('unexpected database access');}};
  const server = http.createServer(createWaitlistRouter(db, {env:{NODE_ENV:'test'}, admissionsReady:()=>false}));
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  t.after(()=>server.close());
  const base=`http://127.0.0.1:${server.address().port}/api/waitlist`;
  const health=await fetch(base+'/health');
  assert.equal(health.status,503);
  assert.equal((await health.json()).ok,false);
  for(const route of ['/consumer','/business']) {
    const r=await fetch(base+route,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'fixture@example.test'})});
    assert.equal(r.status,503);
    assert.equal((await r.json()).error,'registration_unavailable');
  }
  assert.equal(writes,0);
});
test('ready admissions advertise healthy service; callback exceptions fail closed', async t=>{
  let state=true;
  let accesses=0;
  const db={collection(){accesses++;throw Error('database unavailable');}};
  const server=http.createServer(createWaitlistRouter(db, {admissionsReady:()=>{if(state===null)throw Error('config unavailable');return state;}}));
  await new Promise(r=>server.listen(0,'127.0.0.1',r));t.after(()=>server.close());
  const base=`http://127.0.0.1:${server.address().port}/api/waitlist`;
  const post=route=>fetch(base+route,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({email:'fixture@example.test'})});
  assert.equal((await fetch(base+'/health')).status,200);
  const unavailable=await post('/consumer');
  assert.equal(unavailable.status,503);
  assert.equal((await unavailable.json()).error,'service_unavailable');
  assert.equal(accesses,1);
  for(const value of [false,undefined,1,'true',null]){
    state=value;
    const health=await fetch(base+'/health');
    assert.equal(health.status,503);
    assert.deepEqual(await health.json(),{ok:false,service:'dishcrave-waitlist'});
    assert.match(health.headers.get('cache-control'),/no-store/);
    for(const route of ['/consumer','/business']){
      const response=await post(route);
      assert.equal(response.status,503);
      assert.equal((await response.json()).error,'registration_unavailable');
    }
  }
  assert.equal(accesses,1,'closed or ambiguous readiness must prevent every database access');
  state=true;
  assert.equal((await fetch(base+'/health')).status,200);
});
test('confirmation email uses exact brand spelling in both languages',()=>{
 for(const locale of ['en','ar'])for(const type of ['consumer_confirm','business_confirm']){
  const result=buildWaitlistEmailTemplate({locale,type,confirmUrl:'https://dishcrave.online/confirm/?token=fixture',unsubscribeUrl:'https://dishcrave.online/unsubscribe/?token=fixture',logoUrl:'https://dishcrave.online/assets/dishcrave-logo.png'});
  assert(!JSON.stringify(result).includes('DishCrave'));
  assert(JSON.stringify(result).includes('Dishcrave'));
 }
});

test('production router defaults to closed admissions without explicit readiness', async t=>{
  const server=http.createServer(createWaitlistRouter({}, {env:{NODE_ENV:'production'}}));
  await new Promise(r=>server.listen(0,'127.0.0.1',r));t.after(()=>server.close());
  const response=await fetch(`http://127.0.0.1:${server.address().port}/api/waitlist/health`);
  assert.equal(response.status,503);
  assert.deepEqual(await response.json(),{ok:false,service:'dishcrave-waitlist'});
});
