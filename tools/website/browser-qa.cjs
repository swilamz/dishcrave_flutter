// Real Chromium browser QA. Loopback fixture API only; refuses non-local writes.
const http=require('node:http'),fs=require('node:fs'),path=require('node:path'),os=require('node:os'),{spawn}=require('node:child_process'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'../../website'),out=path.resolve(__dirname,process.env.WEBSITE_QA_OUT || '../../outputs/website-qa/v4-release');fs.mkdirSync(out,{recursive:true});
const profile=fs.mkdtempSync(path.join(os.tmpdir(),'dishcrave-webqa-'));const sleep=ms=>new Promise(r=>setTimeout(r,ms));
let browser,socket,sequence=0,mode='ok',requests=[],pending=new Map(),exceptions=[];
const events=[];
const workerOrigin = process.env.WEBSITE_QA_WORKER_ORIGIN || '';
if (workerOrigin && !/^http:\/\/127\.0\.0\.1:\d{1,5}$/.test(workerOrigin)) {
  throw Error('Browser QA requires an isolated loopback Worker.');
}
const allHosting = JSON.parse(fs.readFileSync(path.join(__dirname,'hosting-template.json')));
let headers, isPublicWebsitePath;
const server=http.createServer(async(req,res)=>{const u=new URL(req.url,'http://localhost');const json=(status,data)=>{res.writeHead(status,{'Content-Type':'application/json','Cache-Control':'no-store'});res.end(JSON.stringify(data));};if(u.pathname==='/api/waitlist/health'){if(mode==='health-slow')await sleep(800);return json(mode==='closed'?503:200,{ok:mode!=='closed',service:'dishcrave-waitlist'});}if(u.pathname.startsWith('/api/')){let body='';for await(const chunk of req)body+=chunk;if(u.pathname.endsWith('/events')){
  events.push(JSON.parse(body));
  return json(202,{accepted:true});
}
requests.push({route:u.pathname,body:JSON.parse(body||'{}')});if(mode==='offline'){req.socket.destroy();return}if(mode==='servererror')return json(503,{error:'service_unavailable'});if(mode==='html'){res.writeHead(200,{'Content-Type':'text/html'});return res.end('<h1>Unexpected HTML</h1>')}if(mode==='limited'||mode==='daily'){res.setHeader('Retry-After','1');return json(429,{error:mode==='limited'?'rate_limited':'daily_capacity'});}if(mode==='slow')await sleep(650);if(u.pathname.endsWith('/confirm'))return json(200,{confirmed:true,type:'consumer',followUpToken:'b'.repeat(64)});if(u.pathname.endsWith('/unsubscribe'))return json(200,{unsubscribed:true});if(u.pathname.endsWith('/profile'))return json(200,{updated:true});return json(200,{accepted:true,confirmationRequired:true});}
if(req.method!=='GET'){res.writeHead(405);return res.end()};let file=path.resolve(root,'.'+u.pathname);if(!file.startsWith(root+'/')&&file!==root){res.writeHead(403);return res.end()};try{if(fs.statSync(file).isDirectory())file=path.join(file,'index.html');if(!isPublicWebsitePath(path.relative(root,file))){res.writeHead(404);return res.end();}const types={'.html':'text/html; charset=utf-8','.css':'text/css','.js':'text/javascript','.png':'image/png','.webp':'image/webp','.woff2':'font/woff2','.json':'application/json','.xml':'application/xml','.txt':'text/plain'};res.writeHead(200,{...headers,...(/^\/(confirm|unsubscribe)(\/|$)/.test(u.pathname)?{'Cache-Control':'no-store'}:{}),'Content-Type':types[path.extname(file)]||'application/octet-stream'});fs.createReadStream(file).pipe(res)}catch{res.writeHead(404);res.end()}});
function cdp(method,params={}){const id=++sequence;return new Promise((resolve,reject)=>{pending.set(id,{resolve,reject});socket.send(JSON.stringify({id,method,params}));});}
async function evaluate(expression){const r=await cdp('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true});if(r.exceptionDetails)throw Error(JSON.stringify(r.exceptionDetails));return r.result.value;}
async function until(fn,description,ms=12000){const end=Date.now()+ms;while(Date.now()<end){if(await Promise.resolve().then(fn).catch(()=>false))return;await sleep(120)}throw Error('Timeout: '+description);}
async function viewport(w,h,dpr=1){await cdp('Emulation.setDeviceMetricsOverride',{width:w,height:h,deviceScaleFactor:dpr,mobile:w<600});}
async function go(url, finalUrl = url) {
  await cdp('Page.navigate', { url });
  await until(
    () => evaluate(`location.href === ${JSON.stringify(finalUrl)} && document.readyState === 'complete'`),
    'page ready', 25000,
  );
}
async function screenshot(name,full=false){if(full){
  await evaluate(`(async()=>{const lazy=[...document.images].filter(i=>i.loading==='lazy');for(const img of lazy){img.scrollIntoView({behavior:'instant',block:'center'});await img.decode();}window.scrollTo({top:0,behavior:'instant'});await new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)));})()`);
  assert(await evaluate('[...document.images].every(i=>i.complete&&i.naturalWidth>0)'));
}const clip=full?(await cdp('Page.getLayoutMetrics')).cssContentSize:null;const r=await cdp('Page.captureScreenshot',{format:'png',...(clip?{captureBeyondViewport:true,clip:{x:0,y:0,width:clip.width,height:clip.height,scale:1}}:{})});fs.writeFileSync(path.join(out,name+'.png'),Buffer.from(r.data,'base64'));}
(async()=>{
  const hostingTools = await import('./prepare-worker-hosting.mjs');
  isPublicWebsitePath = hostingTools.isPublicWebsitePath;
  const website = hostingTools.workerHostingConfig(allHosting, workerOrigin || 'http://127.0.0.1').hosting[0];
  headers = Object.fromEntries(website.headers.find(entry=>entry.source==='**').headers.map(h=>[h.key,h.value]));
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(workerOrigin ? 8788 : 0, '127.0.0.1', resolve);
  });
  const base = `http://127.0.0.1:${server.address().port}`;
const exe=process.env.CHROME_BIN||'/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';const log=fs.openSync(path.join(out,'chrome.log'),'a');browser=spawn(exe,['--headless=new','--disable-gpu','--no-first-run','--no-default-browser-check','--disable-background-networking','--disable-extensions','--disable-component-update','--disable-sync','--disable-crash-reporter','--remote-debugging-port=0',`--user-data-dir=${profile}`,'about:blank'],{stdio:['ignore',log,log]});let port;
await until(async()=>{try{port=fs.readFileSync(path.join(profile,'DevToolsActivePort'),'utf8').split('\n')[0];return !!port}catch{if(browser.exitCode!==null)throw Error('Chrome exited '+browser.exitCode);return false}},'Chrome debug startup',90000);const pages=await(await fetch(`http://127.0.0.1:${port}/json/list`)).json();socket=new WebSocket(pages.find(p=>p.type==='page').webSocketDebuggerUrl);await new Promise((r,j)=>{socket.onopen=r;socket.onerror=j});socket.onmessage=e=>{const m=JSON.parse(e.data);if(m.id){const p=pending.get(m.id);pending.delete(m.id);if(m.error)p?.reject(m.error);else p?.resolve(m.result)}else if(m.method==='Runtime.exceptionThrown')exceptions.push(m.params.exceptionDetails.text)};await cdp('Page.enable');await cdp('Runtime.enable');await cdp('Network.enable');await cdp('Network.setCacheDisabled',{cacheDisabled:true});
await cdp('Page.addScriptToEvaluateOnNewDocument',{source:`window.__qaVitals={lcp:0,cls:0};try{new PerformanceObserver(l=>{for(const e of l.getEntries())window.__qaVitals.lcp=e.startTime}).observe({type:'largest-contentful-paint',buffered:true});new PerformanceObserver(l=>{for(const e of l.getEntries())if(!e.hadRecentInput)window.__qaVitals.cls+=e.value}).observe({type:'layout-shift',buffered:true})}catch{}`});
await cdp('Page.addScriptToEvaluateOnNewDocument', {
  source: `(() => {
    if (location.origin !== ${JSON.stringify(base)}) return;
    window.DISHCRAVE_WAITLIST_PREVIEW = {
      apiOrigin: ${JSON.stringify(workerOrigin || base)},
      turnstileSiteKey: '1x00000000000000000000AA'
    };
    if (${Boolean(workerOrigin)}) return;
    window.__fixtureChallenges = [];
    window.turnstile = {
      render(slot, options) {
        window.__fixtureChallenges.push({ action: options.action, language: options.language, size: options.size });
        queueMicrotask(() => window.__fixtureChallengeError
          ? options['error-callback']()
          : options.callback('loopback-browser-fixture'));
        return window.__fixtureChallenges.length;
      },
      remove() {}
    };
  })()`,
});
if (workerOrigin) {
  const runWorkerQa = (await import('./worker-browser-checks.mjs')).runWorkerQa;
  await runWorkerQa({ base, workerOrigin, viewport, go, evaluate, until, screenshot, cdp });
  assert.equal(events.length,0,'No events posted to the website origin');
  assert.equal(requests.length, 0, 'No website origin or Firebase Function requests');
  assert.deepEqual(exceptions, [], 'No uncaught browser exceptions');
  return;
}
// Narrow follow-up: exercise previously untested mobile navigation and Arabic form controls.
if(process.env.WEBSITE_QA_MOBILE_NAV_ONLY==='1'){
 const key=async(name,code)=>{await cdp('Input.dispatchKeyEvent',{type:'keyDown',key:name,code:name,windowsVirtualKeyCode:code});await cdp('Input.dispatchKeyEvent',{type:'keyUp',key:name,code:name,windowsVirtualKeyCode:code});};
 mode='ok';
 for(const w of [320,390])for(const lang of ['en','ar']){
  await viewport(w,844);
  await go(base+(lang==='ar'?'/ar/':'/')+'?lang='+lang);
  await until(()=>evaluate("!document.querySelector('#hero-waitlist-form').hidden"),'fixture forms available');
  await cdp('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'reduce'}]});
  assert(await evaluate("getComputedStyle(document.documentElement).scrollBehavior==='auto'"));
  // Reset the sequential focus origin after navigation between test cases.
  await evaluate("document.body.tabIndex=-1;document.body.focus();document.body.removeAttribute('tabindex');window.scrollTo({top:0,behavior:'instant'})");
  await key('Tab',9);
  await evaluate("new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r)))");
  const skip=await evaluate("({tag:document.activeElement.tagName,cls:document.activeElement.className,visible:document.activeElement.matches(':focus-visible'),top:document.activeElement.getBoundingClientRect().top,cssTop:getComputedStyle(document.activeElement).top,scroll:scrollY})");
  assert(skip.cls==='skip-link'&&skip.visible&&skip.top>=0,JSON.stringify({w,lang,skip}));
  await key('Enter',13);
  await until(()=>evaluate("location.hash==='#main-content'"),'skip link activation');
  await evaluate("window.scrollTo({top:0,behavior:'instant'})");
  const info=await evaluate(`(()=>{const all=[...document.querySelectorAll('.nav-links a,#lang-toggle,.nav-cta')];return all.map(e=>{const r=e.getBoundingClientRect();return {href:e.getAttribute('href'),text:e.textContent.trim(),visible:r.width>0&&r.height>0&&r.left>=0&&r.right<=document.documentElement.clientWidth+1};});})()`);
  assert.equal(info.length,5);assert(info.every(e=>e.visible&&e.text),'all mobile navigation is visible');
  for(const target of ['#how-it-works','#business','#signup']){
   await evaluate(`document.querySelector(${JSON.stringify('header a[href="'+target+'"]')}).focus()`);
   assert(await evaluate("document.activeElement.matches(':focus-visible')"),'keyboard nav focus');
   await key('Enter',13);
   await until(()=>evaluate(`location.hash===${JSON.stringify(target)}`),'anchor '+target);
   // Check the destination's heading, not its decorative padded section edge.
   const pos=await evaluate(`(()=>{const target=document.querySelector(${JSON.stringify(target)}),r=(target.querySelector('h2')||target).getBoundingClientRect(),h=document.querySelector('.site-header').getBoundingClientRect();return {top:r.top,bottom:r.bottom,header:h.bottom,height:innerHeight};})()`);
   assert(pos.top>=pos.header-2&&pos.top<pos.height,JSON.stringify({w,lang,target,pos}));
  }
  assert(await evaluate(`(()=>{const inputs=[...document.querySelectorAll('input[type=email]')];return inputs.length===3&&inputs.every(e=>e.labels.length>0&&e.labels[0].textContent.trim()&&getComputedStyle(e).direction==='ltr'&&e.autocomplete==='email')})()`),'all email inputs named and LTR');
  await evaluate("document.querySelector('#hero-email').focus()");
  assert(await evaluate("document.activeElement.id==='hero-email'&&document.activeElement.matches(':focus-visible')"),'email keyboard focus');
  await evaluate(`document.querySelector('.nav-links [data-privacy-link]').focus()`);
  await key('Enter',13);
  await until(()=>evaluate("location.pathname==='/privacy/'&&document.readyState==='complete'"),'privacy navigation');
  assert.equal(await evaluate('document.documentElement.dir'),lang==='ar'?'rtl':'ltr');
  console.log('PASS mobile navigation, skip-link, anchor visibility, LTR labelled emails, focus, reduced motion, privacy locale',w,lang);
 }
 assert.deepEqual(exceptions,[]);assert.equal(requests.length,0);return;
}
const metrics=[];if(!process.env.WEBSITE_QA_INTERACTIONS_ONLY)for(const [w,h] of (process.env.WEBSITE_QA_CAPTURES_ONLY?[[390,844],[1440,1000]]:[[320,800],[375,812],[390,844],[430,932],[768,1024],[834,1194],[1024,900],[1440,1000],[1920,1080]]))for(const lang of ['en','ar']){await viewport(w,h,w===390?3:1);await go(base+(lang==='ar'?'/ar/':'/')+'?lang='+lang);await until(()=>evaluate(`!document.querySelector('#hero-waitlist-form').hidden && !document.querySelector('#hero-submit').disabled && document.querySelector('.phone-screen img').naturalWidth>0`),'open form');await evaluate('document.fonts.ready.then(()=>new Promise(r=>requestAnimationFrame(()=>requestAnimationFrame(r))))');await sleep(1650);const data=await evaluate(`(()=>{const q=s=>document.querySelector(s),a=q('.phone-screen').getBoundingClientRect(),b=q('.dynamic-island').getBoundingClientRect(),nav=q('.nav-cta').getBoundingClientRect();return{w:document.documentElement.clientWidth,scroll:document.documentElement.scrollWidth,dir:document.documentElement.dir,title:document.title,src:q('.phone-screen img').currentSrc,ratio:a.height/a.width,island:Math.abs((a.left+a.right-b.left-b.right)/2)<1&&b.bottom<a.top+a.height*.06&&Math.abs(b.width/a.width-19.74/66.57)<.002&&Math.abs(b.height/b.width-5.12/19.74)<.003&&getComputedStyle(q('.phone-frame')).direction==='ltr',bodyRatio:q('.phone-frame').getBoundingClientRect().height/q('.phone-frame').getBoundingClientRect().width,displayWidth:a.width/q('.phone-frame').getBoundingClientRect().width,displayTop:(a.top-q('.phone-frame').getBoundingClientRect().top)/q('.phone-frame').getBoundingClientRect().height,radius:getComputedStyle(q('.phone-screen')).borderTopLeftRadius,clip:getComputedStyle(q('.phone-screen')).clipPath,hardware:q('.phone-hardware').getAttribute('viewBox'),stylesheet:q('link[href*=main]').href,controls:q('.phone-frame').querySelectorAll('.phone-control').length,hidden:[...document.querySelectorAll('[data-waitlist-form]')].every(e=>e.hidden),nav:nav.height,faq:q('#faq')!==null,alt:[...document.images].every(i=>i.hasAttribute('alt')),vitals:window.__qaVitals,bytes:performance.getEntriesByType('resource').reduce((s,e)=>s+e.transferSize,0)}})()`);assert(data.scroll<=data.w+1,JSON.stringify(data));assert.equal(data.dir,lang==='ar'?'rtl':'ltr');assert(data.title.includes('Dishcrave')&&!data.title.includes('DishCrave'));assert(data.island&&Math.abs(data.displayWidth-66.57/71.85)<.001&&Math.abs(data.displayTop-2.64/150.01)<.001&&data.radius==='0px'&&data.clip.includes('iphone-active-area')&&data.hardware==='-.7 -.2 73.25 150.41'&&data.stylesheet.includes('v=9')&&Math.abs(data.bodyRatio-150.01/71.85)<.002&&data.controls===5&&Math.abs(data.ratio-2622/1206)<.035,JSON.stringify(data));assert(!data.hidden&&data.faq&&data.alt&&data.nav>=44);assert(data.src.includes('explore-v5.webp'));assert(await evaluate(`(()=>{const q=s=>document.querySelector(s),time=q('.phone-time'),right=q('.phone-status-right'),battery=q('.phone-battery'),island=q('.dynamic-island').getBoundingClientRect(),screen=q('.phone-screen').getBoundingClientRect(),left=time.getBoundingClientRect(),r=right.getBoundingClientRect();return time.textContent==='9:41'&&battery.querySelector('text').textContent==='100'&&left.right<island.left&&r.left>island.right&&r.right<screen.right&&left.top>screen.top&&r.bottom<screen.top+screen.height*.06&&q('.phone-status').getAttribute('aria-hidden')==='true'&&q('[data-preview=explore]').textContent.trim().length>0})()`),'status indicators and caption');metrics.push({viewport:w,lang,...data});console.log('PASS',w,lang,'LCP',Math.round(data.vitals.lcp),'CLS',data.vitals.cls.toFixed(4),'bytes',data.bytes);if([320,390,1440].includes(w))await screenshot(`${w}-${lang}`);if([390,1440].includes(w))await screenshot(w+'-'+lang+'-full',true);if(w===1440&&lang==='en'){await evaluate(`window.scrollTo({top:document.querySelector('#how-it-works').offsetTop-90,behavior:'instant'})`);await sleep(200);await screenshot('1440-features');await evaluate(`window.scrollTo({top:document.querySelector('#business').offsetTop-90,behavior:'instant'})`);await sleep(200);await screenshot('1440-business')}}
if(process.env.WEBSITE_QA_CAPTURES_ONLY)return;
if(process.env.WEBSITE_QA_VERIFY_PREVIEW==='1'){
 for(const lang of ['en','ar']){
  await viewport(1440,1000);
  const url='http://127.0.0.1:8788/'+(lang==='ar'?'ar/':'')+'?lang='+lang+'&preview=waitlist-review';
  await go(url);
  await until(()=>evaluate("document.querySelector('.phone-screen img').naturalWidth>0 && !document.querySelector('#hero-submit').disabled"),'actual preview image');
  assert(await evaluate("document.querySelector('link[href*=main]').href.includes('v=9')&&document.querySelector('.phone-hardware').getAttribute('viewBox')==='-.7 -.2 73.25 150.41'&&document.querySelector('.phone-screen img').currentSrc.includes('explore-v5.webp')&&getComputedStyle(document.querySelector('.phone-screen')).clipPath.includes('iphone-active-area')"));
  await screenshot('actual-preview-'+lang);
  console.log('PASS actual loopback preview',lang);
 }
}
if(metrics.length)fs.writeFileSync(path.join(out,'metrics.json'),JSON.stringify(metrics,null,2));await viewport(390,844);await cdp('Page.navigate',{url:base+'/?lang=ar&preview=4'});await until(()=>evaluate(`location.pathname==='/ar/'&&document.documentElement.dir==='rtl'&&document.readyState==='complete'`),'legacy Arabic link');console.log('PASS legacy Arabic query redirects to pre-localized page');mode='closed';await go(base+'/?lang=en');await until(()=>evaluate(`!document.querySelector('[data-waitlist-unavailable]').hidden && !document.querySelector('[data-waitlist-retry]').disabled`),'retry shown');mode='slow';await evaluate(`document.querySelector('[data-waitlist-retry]').click()`);await until(()=>evaluate(`document.querySelector('[data-waitlist-unavailable]').hidden`),'retry restores availability');assert(await evaluate(`getComputedStyle(document.querySelector('#hero-email')).direction==='ltr'`));
await cdp('Emulation.setEmulatedMedia',{features:[{name:'prefers-reduced-motion',value:'reduce'}]});assert.equal(await evaluate("getComputedStyle(document.documentElement).scrollBehavior"),'auto');
await cdp('Input.dispatchKeyEvent',{type:'keyDown',key:'Tab',code:'Tab',windowsVirtualKeyCode:9});await cdp('Input.dispatchKeyEvent',{type:'keyUp',key:'Tab',code:'Tab',windowsVirtualKeyCode:9});
assert(await evaluate("document.activeElement.matches('.skip-link') || document.activeElement.matches(':focus-visible')"));console.log('PASS reduced motion and keyboard focus');
const submit=async email=>{await evaluate(`document.querySelector('#hero-email').value=${JSON.stringify(email)};document.querySelector('#hero-waitlist-form').requestSubmit()`);};const status=async cls=>until(()=>evaluate(`document.querySelector('#hero-status').classList.contains(${JSON.stringify(cls)})`),'form '+cls);
await submit('');await status('is-error');await submit('.broken@example.test');await status('is-error');assert.equal(requests.length,0);await screenshot('390-en-invalid-email');console.log('PASS empty/invalid email does not send request');await evaluate("window.__fixtureChallengeError=true");
await submit('challenge@example.test');
await until(()=>evaluate("document.querySelector('#hero-status').dataset.messageKey==='challengeUnavailable'"),'challenge failed');
assert.equal(requests.length,0);
assert(await evaluate("document.querySelector('#hero-email').value==='challenge@example.test' && !document.querySelector('#hero-submit').disabled"));
await evaluate("window.__fixtureChallengeError=false");
await submit('fixture@example.test');await evaluate(`document.querySelector('#hero-waitlist-form').requestSubmit();document.querySelector('#closing-email').value='FIXTURE@example.test';document.querySelector('#closing-waitlist-form').requestSubmit()`);await status('is-success');
await until(()=>evaluate("document.querySelector('#closing-status').classList.contains('is-success') && document.querySelector('#closing-status').textContent===document.querySelector('#hero-status').textContent"),'duplicate form settles with the same neutral response');
await screenshot('390-en-pending');assert.equal(requests.filter(r=>r.route.endsWith('/consumer')).length,1);await submit('fixture@example.test');await sleep(100);assert.equal(requests.filter(r=>r.route.endsWith('/consumer')).length,1);console.log('PASS rapid and cross-form duplicate protection');
for(const m of ['html','servererror','offline','limited','daily']){mode=m;const before=requests.length;await submit(m+'@example.test');await until(()=>requests.length>=before+1,'new '+m+' request');await status('is-error');
if (m==='limited'||m==='daily') assert.equal(await evaluate("document.querySelector('#hero-status').dataset.messageKey"),m==='daily'?'errCapacity':'errRateLimited');
assert.equal(await evaluate("document.querySelector('#hero-email').value"),m+'@example.test');
if (m==='limited'||m==='daily') {
 const count=requests.length;
 await submit(m+'@example.test');
 await sleep(100);
 assert.equal(requests.length,count,'Retry-After enforced');
 await sleep(1000);
}
await until(()=>evaluate("!document.querySelector('#hero-submit').disabled"),'retry available');
console.log('PASS',m,'error recovery')}
mode='ok';await submit('retry@example.test');await status('is-success');await evaluate(`document.querySelector('#lang-toggle').click()`);assert.equal(await evaluate('document.documentElement.dir'),'rtl');assert(await evaluate(`document.querySelector('#hero-status').dataset.messageKey==='accepted'&&/[ء-ي]/.test(document.querySelector('#hero-status').textContent)`));await cdp('Page.reload');await until(()=>evaluate(`document.documentElement.dir==='rtl'&&!document.querySelector('#hero-waitlist-form').hidden`),'persisted Arabic');await screenshot('390-ar-open');
for (const page of ['confirm', 'unsubscribe']) {
  const before = requests.length;
  const pageUrl = base + '/' + page + '/?lang=en';
  const delimiter = page === 'confirm' ? '#token=' : '&token=';
  await go(pageUrl + delimiter + 'a'.repeat(64), pageUrl);
  assert.equal(requests.length, before);
  assert(await evaluate("!document.querySelector('#token-action').hidden"));
  mode = 'servererror';
  await evaluate("document.querySelector('#token-action').click()");
  await until(() => evaluate("document.querySelector('#token-feedback').dataset.state==='error' && !document.querySelector('#token-action').disabled"), 'token retry');
  mode = 'ok';
  await evaluate("document.querySelector('#token-action').click()");
  await until(() => evaluate("document.querySelector('#token-action').hidden"), 'token acknowledged');
  assert.equal(await evaluate("document.querySelector('#token-feedback').dataset.state"),'ok');
  await screenshot('390-en-'+page+'-acknowledged');
  console.log('PASS', page, 'scrubbed token, explicit action, retry and acknowledgement');
}
for(const lang of ['en','ar']){
  await go(base+'/privacy/?lang='+lang);
  assert(await evaluate(`document.documentElement.scrollWidth<=document.documentElement.clientWidth`));
  assert.equal(await evaluate('document.documentElement.dir'),lang==='ar'?'rtl':'ltr');
  await screenshot('390-'+lang+'-privacy',true);
}
for (const event of events) {
 assert.deepEqual(Object.keys(event).sort(),['campaign','event','locale']);
 assert(!JSON.stringify(event).includes('@')&&!/[a-f0-9]{64}/.test(JSON.stringify(event)));
}
assert.deepEqual(exceptions,[]);console.log('PASS form and token flows, no uncaught JS exceptions');
})().catch(e=>{console.error(e);process.exitCode=1}).finally(async()=>{try{socket?.close()}catch{}browser?.kill();server.close();await sleep(300);try{fs.rmSync(profile,{recursive:true,force:true})}catch{}});
