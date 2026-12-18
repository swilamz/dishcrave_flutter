// Cold Chromium lab run. Only a local HTTP server and synthetic health/events responses.
const {chromium}=require('playwright-core');
const http=require('node:http');
const fs=require('node:fs');
const path=require('node:path');
const assert=require('node:assert/strict');
const out=path.resolve(process.env.WEBSITE_QA_OUT||'outputs/phase-review/performance');
fs.mkdirSync(out,{recursive:true});
const types={'.html':'text/html; charset=utf-8','.css':'text/css','.js':'text/javascript',
  '.woff2':'font/woff2','.webp':'image/webp','.png':'image/png'};
const results=[];
async function measure(browser,base,width,lang,label){
  const page=await browser.newPage({viewport:{width,height:width===390?844:960},isMobile:width===390,hasTouch:width===390});
  try {
    const cdp=await page.context().newCDPSession(page);
    await cdp.send('Network.enable');
    await cdp.send('Network.emulateNetworkConditions',{offline:false,latency:100,downloadThroughput:500000,uploadThroughput:175000});
    await page.addInitScript(()=>{
      window.DISHCRAVE_WAITLIST_PREVIEW={apiOrigin:location.origin,turnstileSiteKey:'1x00000000000000000000AA'};
      window.lab={cls:0,lcp:0,maxEvent:0,longTasks:0,handlerMax:0};
      for(const type of ['largest-contentful-paint','layout-shift','event','longtask']){
        new PerformanceObserver(list=>{
          for(const e of list.getEntries()){
            if(type==='layout-shift'&&!e.hadRecentInput)lab.cls+=e.value;
            if(type==='largest-contentful-paint')lab.lcp=Math.round(e.startTime);
            if(type==='event'&&e.interactionId){
              lab.maxEvent=Math.max(lab.maxEvent,e.duration);
              lab.handlerMax=Math.max(lab.handlerMax,Math.round(e.processingEnd-e.processingStart));
            }
            if(type==='longtask')lab.longTasks++;
          }
        }).observe({type,buffered:true,durationThreshold:16});
      }
    });
    await page.goto(base+(lang==='ar'?'/ar/':'/'),{waitUntil:'load'});
    await page.waitForTimeout(1800);
    assert(await page.isVisible('#hero-submit'));
    await page.screenshot({path:path.join(out,label+'-'+lang+width+'.png')});
    await page.locator('#lang-toggle').click();
    await page.waitForTimeout(400);
    await page.locator('#lang-toggle').click();
    await page.waitForTimeout(500);
    const data=await page.evaluate(()=>({...lab,bytes:performance.getEntriesByType('resource').reduce((s,r)=>s+r.transferSize,0),
      js:performance.getEntriesByType('resource').filter(r=>r.name.includes('/scripts/')).reduce((s,r)=>s+r.transferSize,0),
      langs:document.documentElement.lang,overflow:document.documentElement.scrollWidth>innerWidth}));
    results.push({label,width,lang,...data});
    console.log(results.at(-1));
    assert.equal(data.langs,lang);
    assert(!data.overflow);
    assert(data.lcp>0);

  }finally{await page.close()}
}
(async()=>{
  const browser=await chromium.launch({channel:'chrome'});
  try{
    const sources=[['after',path.resolve('website')]];
    if(process.env.BASELINE_SITE)sources.unshift(['before',path.resolve(process.env.BASELINE_SITE)]);
    for(const [label,root] of sources){
      const server=http.createServer((req,res)=>{
        let name=new URL(req.url,'http://localhost').pathname;
        if(name.startsWith('/api/')){
          res.writeHead(200,{'Content-Type':'application/json'});
          return res.end(JSON.stringify({ok:true,service:'dishcrave-waitlist'}));
        }
        if(name==='/'||name==='/ar/')name+='index.html';
        const file=path.resolve(root,'.'+name),mime=types[path.extname(file)];
        if(!mime||!file.startsWith(root+path.sep)||!/^\/(ar\/)?(index\.html|(?:scripts|styles|assets)\/[\w./-]+)$/.test(name)||
          !fs.existsSync(file)||!fs.realpathSync(file).startsWith(fs.realpathSync(root)+path.sep)){
          res.writeHead(404);return res.end();
        }
        res.writeHead(200,{'Content-Type':mime});fs.createReadStream(file).pipe(res);
      });
      await new Promise(r=>server.listen(0,'127.0.0.1',r));
      try{
        for(const width of [390,1440])for(const lang of ['en','ar'])
          await measure(browser,'http://127.0.0.1:'+server.address().port,width,lang,label);
      }finally{server.close()}
    }
    for(const data of results.filter(r=>r.label==='after')){
      assert(data.lcp<2500&&data.cls<=.1&&data.maxEvent<=200&&data.bytes<600000,JSON.stringify(data));
    }
  }finally{
    fs.writeFileSync(path.join(out,'metrics.json'),JSON.stringify(results,null,2));
    await browser.close();
  }
})().catch(e=>{console.error(e);process.exitCode=1});
