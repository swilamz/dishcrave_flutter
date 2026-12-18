import test from 'node:test';
import assert from 'node:assert/strict';
import { campaignFrom, initSharing, track } from '../../website/scripts/growth.js';

test('campaign parameters never act as identities or private reporting overrides', () => {
  for (const source of ['whatsapp','instagram','facebook','restaurant_community','startup_community','other','direct']) {
    assert.equal(campaignFrom('?utm_source=' + source),source);
  }
  for (const source of ['internal_release_test_1','hello@example.test','WhatsApp','<script>','', 'whatsapp&token']) {
    assert.equal(campaignFrom('?campaign=' + encodeURIComponent(source)), 'direct');
  }
});

test('only approved aggregate actions are emitted, without credentials, URL or referrer', async t => {
  const requests = [];
  t.mock.method(globalThis,'fetch',async (...args)=>{requests.push(args); throw Error('offline');});
  globalThis.window = {location:new URL('http://localhost:8788/confirm/?email=private#token=secret'),
    DISHCRAVE_WAITLIST_PREVIEW:{apiOrigin:'http://127.0.0.1:8787',turnstileSiteKey:'1x00000000000000000000AA'}};
  globalThis.document = {documentElement:{lang:'ar'}};
  t.after(()=>{delete globalThis.window;delete globalThis.document;});
  for(const event of ['confirmed','accepted','secret','landing','landing']) track(event);
  assert.equal(requests.length,1);
  const [[url,opts]]=requests;
  assert.equal(url,'http://127.0.0.1:8787/api/waitlist/events');
  assert.equal(opts.credentials,'omit');
  assert.equal(opts.referrerPolicy,'no-referrer');
  assert.deepEqual(JSON.parse(opts.body),{event:'landing',locale:'ar',campaign:'direct'});
});

test('sharing is explicit, language changes replace handlers, cancellation is quiet',async t=>{
  const buttons=['native','whatsapp','copy'].map(share=>({dataset:{share}}));
  const status={};
  let opened, shared;
  globalThis.window={location:new URL('https://dishcrave.online/confirm/?token=private'),open:u=>opened=u};
  globalThis.document={querySelector:()=>status,querySelectorAll:()=>buttons};
  Object.defineProperty(navigator,'share',{configurable:true,value:async payload=>{
    shared=payload;throw new DOMException('Cancelled','AbortError');
  }});
  t.after(()=>{delete globalThis.window;delete globalThis.document;delete navigator.share;});
  initSharing({message:'old'});
  initSharing({message:'شارك',failed:'copy manually'});
  assert.equal(opened,undefined);
  assert.equal(shared,undefined);
  await buttons[0].onclick();
  assert.deepEqual(shared,{url:'https://dishcrave.online/',text:'شارك'});
  assert.equal(status.textContent,'');
  await buttons[1].onclick();
  assert.equal(new URL(opened).searchParams.get('text'),'شارك https://dishcrave.online/?utm_source=whatsapp');
  await buttons[2].onclick();
  assert.equal(status.textContent,'copy manually https://dishcrave.online/');
});
