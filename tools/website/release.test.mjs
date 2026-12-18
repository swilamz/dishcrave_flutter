import test from 'node:test';
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFile, readdir, rm, writeFile, link, mkdtemp, mkdir, symlink} from 'node:fs/promises';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {hostingCommand,verifyHealth} from './release-guard.mjs';

test('the release command locks staging to its preview channel and requires matching intent',()=>{
  assert.deepEqual(hostingCommand('staging','--publish-staging'),
    ['hosting:channel:deploy','waitlist-staging','--only','website','--no-authorized-domains','--project','dishcrave-app']);
  assert.deepEqual(hostingCommand('production','--publish-production'),
    ['deploy','--only','hosting:website','--project','dishcrave-app']);
  for(const mode of ['production','staging']){
    assert.throws(()=>hostingCommand(mode));
    assert.throws(()=>hostingCommand(mode,mode==='production'?'--publish-staging':'--publish-production'));
  }
});
import {copyPublicWebsite, isPublicWebsitePath, workerHostingConfig} from './prepare-worker-hosting.mjs';

const prod='https://dishcrave-waitlist.abdoswilam79.workers.dev';
const canonical='https://dishcrave.online';
const origins=[canonical,'https://dishcrave-online.web.app','https://dishcrave-online.firebaseapp.com'];
const widget='0x4AAAAAAGdRsKlDYmZklON7';
const staging='https://dishcrave-waitlist-staging.abdoswilam79.workers.dev';
const stagingSite='https://dishcrave-online--waitlist-staging-z8r58mi5.web.app';
const build=(...args)=>JSON.parse(execFileSync(process.execPath,['tools/website/prepare-worker-hosting.mjs',...args],{stdio:'pipe'}));
const offline=dir=>execFileSync(process.execPath,['release-guard.mjs','--offline'],{cwd:dir,stdio:'pipe'});
test('both release modes use exact, isolated destinations and tampering fails closed',async()=>{
  for(const [mode,api,key,sites] of [['production',prod,widget,origins],['staging',staging,'0x4'+'A'.repeat(21),[stagingSite]]]){
    const {destination}=build(mode,api,key,...sites);
    try{
      assert.match(offline(destination).toString(),new RegExp('Release files verified for ' + mode));
      const config=JSON.parse(await readFile(join(destination,'firebase.json')));
      assert.deepEqual(Object.keys(config),['hosting']);
      const [site]=config.hosting;
      assert.equal(site.public,'website');
      assert.deepEqual(site.predeploy,['node release-guard.mjs']);
      assert.equal(site.rewrites,undefined);
      assert.equal(JSON.stringify(site).includes('noindex'),mode==='staging');
      const js=await readFile(join(destination,'website/scripts/waitlist-targets.js'),'utf8');
      assert(js.includes(api)&&!js.includes(mode==='production'?staging:prod));
      const files=await readdir(join(destination,'website'),{recursive:true});
      for(const file of files)assert(isPublicWebsitePath(file),file);
      for(const name of ['scripts/growth.js','assets/places-v5.webp','assets/dishcrave-logo.png',
        'assets/fonts/cairo-arabic-v31.woff2','assets/fonts/plus-jakarta-sans-latin-v12.woff2'])assert(files.includes(name));
      await writeFile(join(destination,'website','.env'),'fixture');
      assert.throws(()=>offline(destination));
    }finally{await rm(destination,{recursive:true,force:true});}
  }
  assert.throws(()=>build('production',prod,widget,canonical));
});
test('the guard runs when called through a temporary directory alias',async()=>{
  const {destination}=build('production',prod,widget,...origins);
  const aliasParent=await mkdtemp(join(tmpdir(),'dishcrave-artifact-alias-'));
  try {
    const alias=join(aliasParent,'release');
    await symlink(destination,alias,'dir');
    const args=[join(alias,'release-guard.mjs'),'--offline'];
    const output=execFileSync(process.execPath,args,{encoding:'utf8',stdio:'pipe'});
    assert.match(output,/Release files verified for production/);
    await writeFile(join(destination,'website','.env'),'fixture');
    assert.throws(()=>execFileSync(process.execPath,args,{stdio:'pipe'}),/Release changed/);
  } finally {
    await rm(aliasParent,{recursive:true,force:true});
    await rm(destination,{recursive:true,force:true});
  }
});
test('release rejects hard links and unexpected routing',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'dishcrave-artifact-test-'));
  try{
    await mkdir(join(dir,'source'));
    await writeFile(join(dir,'private'),'fixture');
    await link(join(dir,'private'),join(dir,'source','index.html'));
    await assert.rejects(copyPublicWebsite(join(dir,'source'),join(dir,'public')));
  }finally{await rm(dir,{recursive:true,force:true})}
  const config=JSON.parse(await readFile(new URL('./hosting-template.json',import.meta.url)));
  assert.throws(()=>workerHostingConfig(config,'https://example.org'));
  config.hosting[0].rewrites=[{source:'**',function:'waitlistApi'}];
  assert.throws(()=>workerHostingConfig(config,prod));
});
test('health check requires new contract, healthy status and exact origin',async()=>{
  const targets={[canonical]:{apiOrigin:prod}};
  const response=(version,origin=canonical,ok=true)=>async()=>Response.json(
    {service:'dishcrave-waitlist',ok,contractVersion:version},
    {headers:{'access-control-allow-origin':origin}});
  await verifyHealth(targets,response(2));
  for(const stub of [response(1),response(2,'*'),response(2,canonical,false)])await assert.rejects(verifyHealth(targets,stub));
});
