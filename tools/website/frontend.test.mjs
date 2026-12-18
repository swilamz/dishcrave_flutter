import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import vm from 'node:vm';
import { TRANSLATIONS, EGYPT_CITIES, BUSINESS_ROLES } from '../../website/scripts/i18n.js';
import { resolveWaitlistTarget } from '../../website/scripts/config.js';
import { isPublicWebsitePath, workerHostingConfig, selectWaitlistTargets, copyPublicWebsite } from './prepare-worker-hosting.mjs';

// Run the actual homepage module's request boundary without a browser or live backend.
function homepage(fetch) {
  const source = fs.readFileSync(new URL('../../website/scripts/app.js', import.meta.url), 'utf8').replace(/^import .*;\n/gm, '');
  const context = vm.createContext({fetch, URLSearchParams, AbortController, setTimeout, clearTimeout,
    window:{location:{search:'?lang=en'}}, navigator:{language:'en'}, localStorage:{getItem:()=>null},
    track:()=>{},campaign:"direct", document:{addEventListener:()=>{},querySelectorAll:()=>[]}, getWaitlistTarget:()=>({apiOrigin:'http://127.0.0.1:8787'}), SITE_CONFIG:{requestTimeoutMs:50}, TRANSLATIONS:{en:{}}});
  vm.runInContext(source+'\nthis.api={postJson,isValidEmail,checkWaitlistAvailability,getWaitlistState:()=>waitlistState};',context);
  return context.api;
}
test('consumer does not acknowledge a 200 HTML response', async () => {
  const api = homepage(async()=>new Response('<html>Not an API</html>',{status:200}));
  await assert.rejects(api.postJson('/api/waitlist/consumer',{email:'fixture@example.test'}));
});
test('business does not acknowledge unrelated JSON', async () => {
  const api = homepage(async()=>Response.json({ok:true}));
  await assert.rejects(api.postJson('/api/waitlist/business',{}));
});
test('registration and resend acknowledge only a neutral acceptance',async()=>{
  const api=homepage(async()=>Response.json({accepted:true,confirmationRequired:true}));
  for(const op of ['consumer','business','resend']){
    assert.deepEqual(await api.postJson('/api/waitlist/'+op,{}),{accepted:true,confirmationRequired:true});
  }
  const client=fs.readFileSync(new URL('../../website/scripts/app.js',import.meta.url),'utf8');
  assert.doesNotMatch(client,/alreadyJoined|emailStatus|followUpToken/);
});
test('rate limit, server failure and network failure remain errors',async()=>{
  for(const status of [429,503]) await assert.rejects(homepage(async()=>Response.json({error:'failed'},{status})).postJson('/api/waitlist/consumer',{}),e=>e.status===status);
  await assert.rejects(homepage(async()=>{throw Error('offline')}).postJson('/api/waitlist/consumer',{}));
});
test('email validation matches backend dot and length constraints',()=>{
  const {isValidEmail}=homepage(()=>{});
  for(const email of ['', 'foo', '.test@example.test', 'a..b@example.test','a.@example.test','a'.repeat(65)+'@example.test','a@-example.test','a@example-.test','a@'+'a'.repeat(64)+'.test']) assert.equal(isValidEmail(email),false,email);
  assert.equal(isValidEmail(' Food.Lover+invite@Example.test '),true);
});

test('loopback preview cannot redirect forms to a remote API or override remote pages', () => {
  const turnstileSiteKey = '1x00000000000000000000AA';
  const apiOrigin = 'http://127.0.0.1:8787';
  assert.deepEqual(resolveWaitlistTarget(new URL('http://127.0.0.1:8766'), { apiOrigin, turnstileSiteKey }),
    { apiOrigin, turnstileSiteKey });
  assert.equal(resolveWaitlistTarget(new URL('https://dishcrave.online'), { apiOrigin, turnstileSiteKey }), null);
  assert.equal(resolveWaitlistTarget(new URL('https://untrusted.example'), { apiOrigin, turnstileSiteKey }), null);
  assert.equal(resolveWaitlistTarget(new URL('http://127.0.0.1:8766'), {
    apiOrigin: 'https://dishcrave-waitlist.example.workers.dev',
    turnstileSiteKey,
  }), null);
});

test('requests target the configured Worker and keep sensitive credentials and referrers off the wire', async () => {
  let sent;
  const api = homepage(async (url, options) => {
    sent = { url, options };
    return Response.json({accepted:true,confirmationRequired:true});
  });
  assert.equal((await api.postJson('/api/waitlist/resend',{email:'fixture@example.test',type:'consumer'})).confirmationRequired,true);
  assert.equal(sent.url,'http://127.0.0.1:8787/api/waitlist/resend');
  assert.equal(sent.options.credentials,'omit');
  assert.equal(sent.options.redirect,'error');
  assert.equal(sent.options.referrerPolicy,'no-referrer');
});

test('the standalone Hosting artifact excludes private and legacy paths', () => {
  for (const path of ['', 'index.html', 'ar/index.html', 'privacy/index.html',
    'confirm/index.html', 'unsubscribe/index.html', 'assets/food/pizza.webp',
    'assets/fonts/cairo-arabic-v31.woff2', 'scripts/turnstile.js','scripts/growth.js','assets/explore-v5.webp','assets/places-v5.webp','assets/story-v5.webp']) {
    assert.equal(isPublicWebsitePath(path), true, path);
  }
  for (const path of ['.env.example', 'admin', 'admin/waitlist.html', 'README.md',
    'scripts/private-config.js', 'scripts/app.js.map', 'assets/subscribers.json',
    'assets/backup/cover.png', 'assets/unapproved.png','assets/explore-preview-v1.png','assets/og-image-v3.png']) {
    assert.equal(isPublicWebsitePath(path), false, path);
  }
  const root = JSON.parse(fs.readFileSync(new URL('../../firebase.json', import.meta.url), 'utf8'));
  assert(!root.hosting.some(target=>target.target==='website' || target.public==='website'));
  const base = JSON.parse(fs.readFileSync(new URL('./hosting-template.json', import.meta.url), 'utf8'));
  const worker = 'https://dishcrave-waitlist.abdoswilam79.workers.dev';
  const hosting = workerHostingConfig(base, worker).hosting[0];
  assert.equal(hosting.target, 'website');
  assert.ok(!hosting.rewrites?.some(rule => rule.source === '/api/waitlist/**'));
  const policy = hosting.headers.find(rule => rule.source === '**').headers
    .find(header => header.key === 'Content-Security-Policy').value;
  for (const directive of [worker, 'https://challenges.cloudflare.com', "frame-ancestors 'none'",
    "base-uri 'none'", "object-src 'none'", "font-src 'self'"]) assert.ok(policy.includes(directive));
  for (const legacy of ['firebaseapp.com', 'cloudfunctions.net', 'gstatic.com', 'fonts.googleapis.com']) {
    assert.ok(!policy.includes(legacy));
  }
  for (const source of ['/confirm', '/confirm/**', '/unsubscribe', '/unsubscribe/**', '/scripts/waitlist-targets.js']) {
    assert.deepEqual(hosting.headers.find(rule => rule.source === source).headers,
      [{key: 'Cache-Control', value: 'no-store'}]);
  }
});

test('confirmation and unsubscribe links never mutate just by rendering',async()=>{
  const tokenPage = fs.readFileSync(new URL('../../website/scripts/token-page.js',import.meta.url),'utf8').replace(/^import .*;\n/gm,'').replace(/^export /gm,'');
  const cases = [
    {page:'confirm', linkKind:'query', locale:'ar'},
    {page:'confirm', linkKind:'fragment', locale:'ar'},
    {page:'unsubscribe', linkKind:'query', locale:'ar'},
    {page:'unsubscribe', linkKind:'fragment', locale:'ar'},
    {page:'confirm', linkKind:'fragment', locale:'en', inactiveTitle:'You’re unsubscribed'},
    {page:'confirm', linkKind:'fragment', locale:'ar', inactiveTitle:'تم إلغاء اشتراكك في قائمة الانتظار'},
    {page:'confirm', linkKind:'fragment', locale:'en', expiredTitle:'This link has expired'},
  ];
  for(const {page,linkKind,locale,inactiveTitle,expiredTitle} of cases){
    const source=fs.readFileSync(new URL(`../../website/scripts/${page}.js`,import.meta.url),'utf8').replace(/^import .*;\n/gm,'');
    const calls=[];
    const elements=new Map();
    const element=id=>{
      if (id === 'token-consent' && page === 'unsubscribe') return null;
      if(!elements.has(id))elements.set(id,{
        listeners:{}, classList:{toggle(){},add(){},remove(){}},dataset:{},focus(){},reset(){},replaceChildren(){},querySelectorAll:()=>[],parentElement:{}, textContent:'', hidden:false,
        disabled:false, checked:false, addEventListener(type,callback){this.listeners[type]=callback},setAttribute(){},removeAttribute(){},
      });
      return elements.get(id);
    };
    const token = 'a'.repeat(64);
    const href = `http://localhost/${page}/?lang=${locale}${linkKind === 'query' ? '&' : '#'}token=${token}`;
    let scrubbed;
    const listeners = {};
    const window = {location:{href}, addEventListener(type, handler) { listeners[type] = handler; }};
    const hints = [];
    const document={querySelectorAll:()=>[],querySelector:()=>null,documentElement:{},getElementById:element,createElement:()=>({}),
      head:{append(hint){hints.push(hint)}}};
    const ctx=vm.createContext({
      URLSearchParams,AbortController,setTimeout,clearTimeout,URL,navigator:{language:'en'},
      localStorage:{getItem:()=>null,setItem(){}},
      getWaitlistTarget:()=>({apiOrigin:'http://127.0.0.1:8787'}),
      history:{replaceState(_state,_title,url){scrubbed=String(url)}},
      SITE_CONFIG:{requestTimeoutMs:50},window,document,TRANSLATIONS,EGYPT_CITIES,BUSINESS_ROLES,localizeSelect(){},initSharing(){},track(){},
      fetch:async(url,options)=>{
        calls.push({url,options});
        if (inactiveTitle) return Response.json({error:'token_unsubscribed'},{status:409});
        if (expiredTitle) return Response.json({error:'token_expired'},{status:410});
        return Response.json(page==='confirm'?{confirmed:true,type:'consumer',followUpToken:'c'.repeat(64)}:{unsubscribed:true});
      },
    });
    vm.runInContext(tokenPage+'\n'+source,ctx);
    assert.equal(calls.length,0,`${page} must require a human action`);
    assert.deepEqual(hints, page === 'confirm' ? [
      {rel:'preconnect', href:'http://127.0.0.1:8787', crossOrigin:'anonymous'},
    ] : []);
    assert.equal(scrubbed,`http://localhost/${page}/?lang=${locale}`);
    assert.equal(document.documentElement.dir,locale==='ar'?'rtl':'ltr');
    const consent = element('token-consent');
    if (consent && linkKind === 'fragment') consent.checked = true;
    await element('token-action').listeners.click();
    assert.equal(calls.length,1);
    assert.equal(calls[0].url,`http://127.0.0.1:8787/api/waitlist/${page}`);
    assert.equal(calls[0].options.method,'POST');
    assert.deepEqual(JSON.parse(calls[0].options.body),consent ? {token, marketingConsent: consent.checked} : {token});
    assert.equal(element('token-action').hidden,true);
    if(inactiveTitle || expiredTitle){
      assert.equal(element('title').textContent,inactiveTitle || expiredTitle);
      assert.equal(element('home-link').href,locale==='ar'?'/ar/?lang=ar#signup':'/?lang=en#signup');
    }
    if (page === 'confirm') {
      const next = 'b'.repeat(64);
      window.location.href = `${scrubbed}#token=${next}`;
      listeners.hashchange();
      assert.equal(element('token-action').hidden, false);
      assert.equal(consent.checked, false);
      assert.equal(calls.length, 1, 'New links still require an explicit action');
      await element('token-action').listeners.click();
      assert.deepEqual(JSON.parse(calls[1].options.body), {token: next, marketingConsent: false});
    }
  }
});

test('availability recheck never preserves stale open state', async () => {
  let status = 200;
  const api = homepage(async()=>Response.json({ok:status===200,service:'dishcrave-waitlist'},{status}));
  await api.checkWaitlistAvailability();
  assert.equal(api.getWaitlistState(),'open');
  status=503;
  await api.checkWaitlistAvailability();
  assert.equal(api.getWaitlistState(),'closed');
  status=200;
  await api.checkWaitlistAvailability();
  assert.equal(api.getWaitlistState(),'open');
});

test('bilingual privacy notice preserves rights and links without naming infrastructure', () => {
  const html=fs.readFileSync(new URL('../../website/privacy/index.html',import.meta.url),'utf8');
  assert.doesNotMatch(html,/Firebase|Cloudflare|Turnstile|Resend|Firestore|workers\.dev/i);
  for(const locale of ['en','ar']){
    for(const [index,section] of ['information','use','choices','retention'].entries()){
      assert.ok(html.includes('href="#'+section+'-'+locale+'"'));
      assert.ok(html.includes('id="'+section+'-'+locale+'">'+(index+1)+'.'));
    }
  }
  assert.match(html,/access, correct, or delete/);
  assert.match(html,/الاطلاع على بياناتك أو تصحيحها أو حذفها/);
});


test('release generator rejects foreign and cross-environment Worker origins', () => {
  const key = '0x4AAAAAAGdRsKlDYmZklON7';
  const origins = ['https://dishcrave.online'];
  const production = 'https://dishcrave-waitlist.abdoswilam79.workers.dev';
  const staging = 'https://dishcrave-waitlist-staging.abdoswilam79.workers.dev';
  assert.equal(selectWaitlistTargets('production', production, key, origins)[origins[0]].apiOrigin, production);
  for (const invalid of ['1x00000000000000000000AA', 'synthetic_public_site_key_for_test_only', key.slice(0,-1)+'8']) {
    assert.throws(() => selectWaitlistTargets('production', production, invalid, origins));
  }
  assert.throws(() => selectWaitlistTargets('staging', staging, key, ['https://dishcrave-online--waitlist-staging-z8r58mi5.web.app']));
  assert.throws(() => selectWaitlistTargets('production', staging, key, origins));
  assert.throws(() => selectWaitlistTargets('production', 'https://untrusted.example.workers.dev', key, origins));
  assert.throws(() => selectWaitlistTargets('staging', production, key, ['https://dishcrave-online--test.web.app']));
});


test('allowlisted paths cannot smuggle private files into the Hosting artifact through symlinks', async () => {
  const temp = fs.mkdtempSync(path.join(os.tmpdir(),'dishcrave-public-fixture-'));
  try {
    const source=path.join(temp,'website'), target=path.join(temp,'public');
    fs.mkdirSync(source);
    fs.writeFileSync(path.join(temp,'private.txt'),'synthetic private fixture');
    fs.symlinkSync(path.join(temp,'private.txt'),path.join(source,'index.html'));
    await assert.rejects(copyPublicWebsite(source,target),/regular files or directories/);
    fs.unlinkSync(path.join(source,'index.html'));
    fs.writeFileSync(path.join(source,'index.html'),'safe fixture');
    fs.writeFileSync(path.join(source,'.env'),'synthetic secret fixture');
    await copyPublicWebsite(source,path.join(temp,'safe'));
    assert.equal(fs.readFileSync(path.join(temp,'safe/index.html'),'utf8'),'safe fixture');
    assert.equal(fs.existsSync(path.join(temp,'safe/.env')),false);
  } finally {fs.rmSync(temp,{recursive:true,force:true});}
});

test('request timeout aborts the actual fetch and allows a fresh attempt', async () => {
  let attempts = 0;
  const client = homepage(async (_, {signal}) => {
    attempts++;
    if(attempts === 1) return new Promise((_,reject)=>signal.addEventListener('abort',()=>reject(signal.reason)));
    return Response.json({accepted:true,confirmationRequired:true});
  });
  await assert.rejects(client.postJson('/api/waitlist/consumer',{}),{name:'AbortError'});
  assert.equal((await client.postJson('/api/waitlist/consumer',{})).accepted,true);
  assert.equal(attempts,2);
});

test('consumer and restaurant optional details are never requested before confirmation', () => {
  for (const filename of ['index.html', 'ar/index.html']) {
    const source=fs.readFileSync(new URL('../../website/'+filename,import.meta.url),'utf8');
    const form=source.match(/<form id="business-form"[^>]*>([\s\S]*?)<\/form>/)?.[1];
    assert.ok(form);
    assert.deepEqual([...form.matchAll(/<(?:input|select|textarea)\b[^>]*id="([^"]+)"[^>]*>/g)]
      .map(match=>match[1]).filter(id=>id!=='biz-hp').sort(),['biz-city','biz-email','biz-name']);
    assert.doesNotMatch(source,/id="hero-(?:first-name|city|platform|followup-form)"/);
  }
  const confirm=fs.readFileSync(new URL('../../website/confirm/index.html',import.meta.url),'utf8');
  for (const id of ['hero-first-name','hero-city','hero-platform','biz-website','biz-role','biz-branches','biz-contact','biz-phone']){
    assert(confirm.includes('id="'+id+'"'),id);
  }
});
