import {DatabaseSync} from 'node:sqlite';
import test from 'node:test';
import assert from 'node:assert/strict';
import {createMediaApp} from '../src/media/app.js';
import {config} from '../src/media/config.js';

test('Dish Pick cannot exhaust the Taste Match budget, which remains limited and private', async t => {
  const services = {verify:async()=>({uid:'me'}),dishPick:{load:async()=>({})},
    taste:{matches:async(uid,target)=>({uid,target})}};
  const db = new DatabaseSync(':memory:'); t.after(()=>db.close());
  const server = createMediaApp({config:config({}),storage:{db},services}).listen(0,'127.0.0.1');
  await new Promise(resolve=>server.once('listening',resolve));
  t.after(()=>server.close());
  const request = path => fetch('http://127.0.0.1:'+server.address().port+'/v1/'+path,
    {headers:{Authorization:'Bearer test'}});
  for(let i=0;i<12;i++) assert.equal((await request('dish-pick')).status,200);
  assert.equal((await request('dish-pick')).status,429);
  const response=await request('taste/matches?target=peer');
  assert.deepEqual(await response.json(),{uid:'me',target:'peer'});
  assert.equal(response.headers.get('cache-control'),'private, no-store');
});
