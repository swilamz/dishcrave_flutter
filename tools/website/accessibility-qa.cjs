// Optional supplemental QA. No new browser code or repository dependencies.
// npm install --prefix /tmp/dish-web-qa --ignore-scripts playwright-core@1.66.0 axe-core@4.14.1
// NODE_PATH=/tmp/dish-web-qa/node_modules node tools/website/accessibility-qa.cjs
// Set QA_BROWSER=webkit after installing WebKit with playwright-core install webkit.
// Every request is intercepted in a fresh browser context. No live API, mail, or shares.
const { chromium, webkit } = require('playwright-core');
const axe = require('axe-core');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '../../website');
const origin = 'http://127.0.0.1:8788';
const engine = process.env.QA_BROWSER || 'chromium';
const out = path.resolve(process.env.WEBSITE_QA_OUT || 'outputs/phase-review/after', engine);
const views = [[320,800],[375,812],[390,844],[430,932],[768,1024],[834,1194],[1024,900],[1440,960],[1920,1080]];
const report = {engine,axe:axe.version,checks:[],audits:[],errors:[]};
fs.mkdirSync(out,{recursive:true});
async function audit(page,name) {
  await page.evaluate(axe.source);
  const result = await page.evaluate(async () => {
    const {violations,passes,incomplete} = await axe.run(document,{
      runOnly:{type:'tag',values:['wcag2a','wcag2aa','wcag21a','wcag21aa','wcag22aa']},
      resultTypes:['violations'],
    });
    return {passes:passes.length,manualReview:incomplete.map(i=>i.id),
      violations:violations.map(v=>({rule:v.id,items:v.nodes.map(n=>({node:n.target,reason:n.failureSummary}))}))};
  });
  report.audits.push({name,...result});
  if (result.violations.length) console.warn(name,JSON.stringify(result.violations));
}
async function test(browser,isPublicWebsitePath,width,height,lang) {
  const mobile=width<=834, label=lang+'-'+width;
  const page=await browser.newPage({
    viewport:{width,height},isMobile:mobile,hasTouch:mobile,reducedMotion:'reduce',
    serviceWorkers:'block',locale:lang==='en'?'en-US':'ar-EG'
  });
  page.setDefaultTimeout(6000);
  const requests=[], events=[];
  let profileExpired=false;
  page.on('pageerror',error=>report.errors.push(label+': '+error.message));
  await page.context().route('**/*',async route=>{
    const req=route.request(),url=new URL(req.url());
    if (url.origin!==origin) {
      report.errors.push('Unexpected request outside fixture: '+url.origin);
      return route.abort();
    }
    if (url.pathname==='/api/waitlist/health') return route.fulfill({json:{ok:true,service:'dishcrave-waitlist'}});
    if (url.pathname.startsWith('/api/waitlist/')) {
      assert.equal(req.method(),'POST');
      const body=req.postDataJSON();
      if (url.pathname.endsWith('/events')) {
        events.push(body);
        return route.fulfill({json:{accepted:true}});
      }
      requests.push({op:url.pathname,body});
      if(url.pathname.endsWith('/confirm')) {
        const type=body.token.startsWith('b')?'business':'consumer';
        return route.fulfill({json:{confirmed:true,type,followUpToken:'d'.repeat(64),
          ...(type==='business'?{restaurantName:'Fixture cafe',city:'Alexandria'}:{})}});
      }
      if(url.pathname.endsWith('/profile')) return profileExpired
        ? route.fulfill({status:410,json:{error:'profile_expired'}})
        : route.fulfill({json:{updated:true}});
      await new Promise(resolve=>setTimeout(resolve,300));
      return route.fulfill({json:{accepted:true,confirmationRequired:true}});
    }
    const file=url.pathname.slice(1)+(url.pathname.endsWith('/')?'index.html':'');
    if(!isPublicWebsitePath(file) || !fs.existsSync(path.join(root,file))){
      report.errors.push('Unreleased file '+file);
      return route.fulfill({status:404});
    }
    return route.fulfill({path:path.join(root,file)});
  });
  await page.addInitScript(()=>{
    window.DISHCRAVE_WAITLIST_PREVIEW={apiOrigin:location.origin,turnstileSiteKey:'1x00000000000000000000AA'};
    window.turnstile={render(_,options){queueMicrotask(()=>options.callback('fixture'));return 1},remove(){}};
    window.shares=[];
    Object.defineProperty(navigator,'clipboard',{value:{writeText:async text=>window.shares.push(text)}});
    Object.defineProperty(navigator,'share',{value:async data=>window.shares.push(data)});
    window.open=(url)=>{window.shares.push(url);return null};
  });
  const fits=async()=>assert(await page.evaluate(()=>document.documentElement.scrollWidth<=document.documentElement.clientWidth),label+' overflow');
  async function checkFormControlSize() {
    if (!mobile) return;
    const short=await page.locator('form input:visible:not([tabindex="-1"]), form select:visible, form button[type="submit"]:visible:not([data-waitlist-resend])')
      .evaluateAll(fields=>fields.filter(f=>f.getBoundingClientRect().height<44).map(f=>[f.id,f.getBoundingClientRect().height]));
    assert.deepEqual(short,[],label+' small form control '+JSON.stringify(short));
  }
  const picture=async name=>page.screenshot({path:path.join(out,label+'-'+name+'.png'),animations:'disabled'});
  const tap=async selector=>mobile?page.locator(selector).tap():page.locator(selector).click();
  const rtl=lang==='ar';
  try {
    await page.goto(origin+(rtl?'/ar/':'/')+'?lang='+lang+'&utm_source=whatsapp');
    await page.locator('#hero-submit:enabled').waitFor();
    await page.evaluate(()=>document.fonts.ready);
    await fits();
    assert.equal(await page.locator('html').getAttribute('dir'),rtl?'rtl':'ltr');
    assert.equal(await page.evaluate(()=>getComputedStyle(document.documentElement).scrollBehavior),'auto');
    if([320,390,1440].includes(width))await picture('home');
    if([320,1440].includes(width))await audit(page,label+'-home');
    assert(await page.locator('input[type=email]').evaluateAll(fields=>fields.length===3&&fields.every(f=>f.labels.length>0&&f.autocomplete==='email'&&f.inputMode==='email'&&getComputedStyle(f).direction==='ltr')));
    await checkFormControlSize();
    // Show the actual device frame in preview evidence even when a control
    // is already in view just above the fold.
    await page.locator('.preview-stage').evaluate(node=>node.scrollIntoView({block:'center',behavior:'instant'}));
    const previewGeometry = () => page.evaluate(() =>
      ['.hero-visual', '.preview-picker', '.phone-frame', '#how-it-works'].map(selector => {
        const { x, y, width, height } = document.querySelector(selector).getBoundingClientRect();
        return [x, y + scrollY, width, height];
      })
    );
    const initialGeometry = await previewGeometry();
    for(const name of ['places','story','explore']) {
      const selector='[data-preview='+name+']';
      const button=page.locator(selector);
      const size=await button.boundingBox();
      assert(size.width>=44 && size.height>=44,label+' small preview control '+JSON.stringify(size));
      if(mobile) await tap(selector);
      else {
        await button.focus();
        await page.keyboard.press('Enter');
        assert(await button.evaluate(b=>b.matches(':focus-visible')&&getComputedStyle(b).outlineStyle!=='none'));
      }
      await page.locator(selector+'[aria-pressed=true]').waitFor();
      await page.waitForFunction(name=>[...document.querySelectorAll('.phone-screen img')].some(img=>img.currentSrc.endsWith(name+'-v5.webp')&&img.alt&&img.naturalWidth===804&&img.naturalHeight===1748),name);
      assert.equal(await page.locator('[data-preview][aria-pressed=true]').count(),1);
      assert.deepEqual(await previewGeometry(), initialGeometry, label+' preview moved on '+name);
      await fits();
      if(width===390)await picture(name);
    }
    if([320,390,1440].includes(width)) {
      await tap('#biz-submit');
      await page.locator('#biz-status.is-error').waitFor();
      assert.equal(requests.length,0);
      assert.equal(await page.evaluate(()=>document.activeElement.id),'biz-name');
      await page.fill('#biz-name','Fixture cafe');
      await page.fill('#biz-email','fixture@example.test');
      await page.selectOption('#biz-city','Alexandria');
      await page.fill('#hero-email','fixture@example.test');
      await tap('#lang-toggle');
      assert.equal(await page.locator('html').getAttribute('dir'),rtl?'ltr':'rtl');
      assert.equal(await page.inputValue('#biz-name'),'Fixture cafe');
      assert.equal(await page.inputValue('#biz-city'),'Alexandria');
      assert.equal(await page.inputValue('#hero-email'),'fixture@example.test');
      await tap('#biz-submit');
      await page.evaluate(()=>document.getElementById('lang-toggle').click());
      await page.locator('#biz-status.is-success').waitFor();
      assert.equal(await page.locator('#biz-status').getAttribute('role'),'status');
      assert.equal(requests.length,1);
      assert.equal(requests[0].op,'/api/waitlist/business');
      assert.equal(requests[0].body.city,'Alexandria');
      assert.equal(requests[0].body.campaign,'whatsapp');
      assert.equal(requests[0].body.locale,rtl?'en':'ar');
      await fits();
      await picture('business');
      for(const type of ['consumer','business']){
        profileExpired=type==='business';
        const token=(profileExpired?'b':'a').repeat(64);
        const previous=requests.length;
        await page.goto(origin+'/confirm/?type='+type+'&lang='+lang+'#token='+token);
        await page.locator('#token-action:enabled').waitFor();
        assert(!page.url().includes('token'));
        assert.equal(requests.length,previous);
        assert(!await page.isVisible('#post-confirm'));
        await tap('#token-action');
        await page.locator('#post-confirm').waitFor();
        assert.equal(await page.locator('#token-feedback').getAttribute('role'),'status');
        assert.equal(await page.evaluate(()=>window.shares.length),0);
        await page.locator('#share-options').waitFor();
        assert(await page.locator('#profile-status').evaluate(node=>{
          const css=getComputedStyle(node);
          return !node.textContent && (node.getBoundingClientRect().height===0 ||
            (css.borderTopWidth==='0px' && css.borderBottomWidth==='0px'));
        }),label+' empty profile status should not draw an error border');
        await fits(); await picture(type+'-confirmed');
        for(const kind of ['copy','native','whatsapp']) await tap('[data-share="'+kind+'"]');
        const shared=await page.evaluate(()=>window.shares);
        assert.equal(shared.length,3);
        assert.equal(shared[0],'https://dishcrave.online/');
        assert.equal(shared[1].url,shared[0]);
        const target=new URL(shared[2]);
        assert.equal(target.origin,'https://wa.me');
        assert(target.searchParams.get('text').includes(shared[0]));
        assert.equal(/[ء-ي]/.test(target.searchParams.get('text')),rtl);
        assert(!/(@|token|[a-f0-9]{64}|example\.test)/.test(JSON.stringify(shared)));
        await tap('#hero-followup summary');
        await page.locator('#'+type+'-fields').waitFor();
        await checkFormControlSize();
        if(profileExpired) {
          assert.equal(await page.inputValue('#biz-name'),'Fixture cafe');
          assert.equal(await page.inputValue('#biz-city'),'Alexandria');
          await page.fill('#biz-name','Updated cafe');
          await page.fill('#biz-contact','Fixture');
          assert.equal(await page.locator('#biz-phone').getAttribute('autocomplete'),'tel');
          assert.equal(await page.locator('#biz-phone').evaluate(node=>getComputedStyle(node).direction),'ltr');
        } else await page.fill('#hero-first-name','Fixture');
        if(width===320)await audit(page,label+'-'+type);
        await tap('#hero-followup-save');
        await page.locator('#profile-status:not(:empty)').waitFor();
        assert.equal(requests.at(-1).op,'/api/waitlist/'+type+'/profile');
        assert.equal(requests.at(-1).body.followUpToken,'d'.repeat(64));
        if(profileExpired)assert.equal(requests.at(-1).body.restaurantName,'Updated cafe');
        const text=await page.locator('#profile-status').textContent();
        assert.equal(text,(await import('../../website/scripts/i18n.js')).TRANSLATIONS[lang][profileExpired?'profileExpired':'profileSaved']);
        await fits();
        await page.evaluate(()=>location.hash='token='+'e'.repeat(64));
        await page.locator('#token-action:enabled').waitFor();
        assert(!await page.isVisible('#post-confirm'));
        assert.equal(await page.inputValue(profileExpired?'#biz-contact':'#hero-first-name'),'');
      }
      await page.goto(origin+'/privacy/?lang='+lang);
      if(width===320) await audit(page,label+'-privacy');
      await fits();
    }
    for(const event of events)assert.deepEqual(Object.keys(event).sort(),['campaign','event','locale']);
    report.checks.push(label);
    console.log('PASS',engine,label);
  } finally {await page.close();}
}
(async()=>{
  const {isPublicWebsitePath}=await import('./prepare-worker-hosting.mjs');
  const browser=engine==='webkit'?await webkit.launch():await chromium.launch({channel:'chrome'});
  try{
    for(const [width,height] of views)for(const lang of ['en','ar']){
      try{await test(browser,isPublicWebsitePath,width,height,lang)}
      catch(e){console.error(width,lang,e);report.errors.push(width+lang+' '+e.message);if(process.env.QA_STOP)throw e;}
    }
    assert.deepEqual(report.errors,[]);
    assert.equal(report.audits.flatMap(a=>a.violations).length,0);
  }finally{
    fs.writeFileSync(path.join(out,'accessibility.json'),JSON.stringify(report,null,2));
    await browser.close();
  }
})().catch(e=>{console.error(e);process.exitCode=1});
