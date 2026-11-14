#!/usr/bin/env node
import {execFile} from 'node:child_process';
import {promisify} from 'node:util';
import {readFile,writeFile,mkdir,access} from 'node:fs/promises';
import path from 'node:path';
import os from 'node:os';
import {fileURLToPath} from 'node:url';
import {parse} from '../backend/node_modules/dotenv/lib/main.js';
import {config as mediaConfig} from '../backend/src/media/config.js';
const exec=promisify(execFile);
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const label='com.dishcrave.media';
const service=`gui/${process.getuid?.()}/${label}`;
const run=async(file,args=[]) => (await exec(file,args,{timeout:25000,maxBuffer:1024*1024})).stdout;

export function tailnetUrl(status) {
  if(status.BackendState!=='Running'||status.Self?.Online!==true)throw Error('Tailscale is not connected. Open Tailscale and sign in/connect yourself.');
  const dns=status.Self.DNSName?.replace(/\.$/,'');
  if(!dns||!/^[a-z0-9-]+\.[a-z0-9.-]+\.ts\.net$/.test(dns))throw Error('Tailscale has not supplied a valid MagicDNS hostname.');
  if(status.CurrentTailnet?.MagicDNSEnabled!==true)throw Error('Enable MagicDNS in the Tailscale DNS console.');
  return `https://${dns}`;
}
export function inspectServe(config,url,port) {
  if(Object.values(config.AllowFunnel||{}).some(Boolean))throw Error('Funnel is enabled. Stop and review it; this tool never enables or silently changes Funnel.');
  const expected=`http://127.0.0.1:${port}`;
  const handlers=config.Web?.[`${new URL(url).hostname}:443`]?.Handlers;
  if(handlers&&Object.entries(handlers).some(([key,value])=>key!=='/'||value.Proxy!==expected))throw Error('Existing HTTPS Serve routes belong to another service. Nothing was overwritten.');
  if(config.TCP?.['443']&&!config.TCP['443'].HTTPS)throw Error('Port 443 already has a different Tailscale forwarder. Nothing was overwritten.');
  return config.TCP?.['443']?.HTTPS===true&&handlers?.['/']?.Proxy===expected;
}
export function validateBackend(env) {
  const c=mediaConfig(env);
  if(c.port!==8080)throw Error('This team setup expects the existing media service on port 8080. Restore PORT=8080 or review the configuration first.');
  if((env.FIREBASE_PROJECT_ID||'dishcrave-app')!=='dishcrave-app')throw Error('Expected the existing dishcrave-app Firebase environment.');
  const relative=path.relative(root,c.root);
  if(!relative.startsWith('..')&&!path.isAbsolute(relative))throw Error('Media storage must remain outside the source workspace.');
  return c;
}
async function cli() {
  for(const file of [process.env.TAILSCALE_CLI,'/Applications/Tailscale.app/Contents/MacOS/Tailscale','/opt/homebrew/bin/tailscale','/usr/local/bin/tailscale'].filter(Boolean)){
    try{await access(file);return file;}catch{}
  }
  throw Error('Install the official macOS Tailscale app: https://tailscale.com/download/mac. Login/VPN approval must be completed by you.');
}
async function health(url) {
  try{
    const r=await fetch(`${url}/health`,{signal:AbortSignal.timeout(8000),redirect:'error'});
    const data=await r.json();return r.ok&&data.ok===true&&data.service==='dishcrave-local-media';
  }catch{return false;}
}
async function managedAgent() {
  const file=path.join(os.homedir(),'Library','LaunchAgents',`${label}.plist`);
  let plist;
  try{plist=JSON.parse(await run('/usr/bin/plutil',['-convert','json','-o','-',file]));}catch{throw Error(`Install the existing Dishcrave launch agent first (${file}). See docs/TEAM_REMOTE_ACCESS.md. No duplicate server was started.`);}
  const args=plist.ProgramArguments || [];
  if(plist.Label!==label||args.length!==2||path.resolve(args[1])!==path.join(root,'backend/src/media/server.js')||path.resolve(plist.WorkingDirectory||'')!==path.join(root,'backend'))throw Error('The existing launch agent does not match this local project. Refusing to control it.');
  return file;
}
async function ensureMedia() {
  const local='http://127.0.0.1:8080';
  if(await health(local))return;
  let occupied='';try{occupied=await run('/usr/sbin/lsof',['-nP','-iTCP:8080','-sTCP:LISTEN','-t']);}catch{}
  if(occupied.trim())throw Error('Port 8080 is occupied by a service that did not return Dishcrave health. No process was stopped.');
  const file=await managedAgent();
  let loaded=false;try{await run('/bin/launchctl',['print',service]);loaded=true;}catch{}
  if(loaded)await run('/bin/launchctl',['kickstart',service]);
  else await run('/bin/launchctl',['bootstrap',`gui/${process.getuid()}`,file]);
  for(let i=0;i<15;i++){
    if(await health(local))return;
    await new Promise(resolve=>setTimeout(resolve,500));
  }
  throw Error('Dishcrave did not become healthy. Inspect its existing media logs; no extra instance was started.');
}
export async function main(command='start') {
  if(command==='stop'){
    const file=await managedAgent();
    try{await run('/bin/launchctl',['print',service]);}catch{console.log('Dishcrave launch agent is already stopped.');return;}
    await run('/bin/launchctl',['bootout',`gui/${process.getuid()}`,file]);
    console.log('Stopped the Dishcrave launch agent gracefully. Media files and Tailscale Serve were retained.');return;
  }
  if(!['start','status','serve-off'].includes(command))throw Error('Use start, status, stop or serve-off.');
  const tailscale=await cli();
  let status;
  try{status=JSON.parse(await run(tailscale,['status','--json']));}catch{throw Error('Cannot read Tailscale status. Open the macOS Tailscale app, complete login/VPN approval, and retry outside a restricted terminal.');}
  const url=tailnetUrl(status);
  const env=parse(await readFile(path.join(root,'backend','.env'),'utf8'));
  const c=validateBackend(env);
  const config=JSON.parse(await run(tailscale,['serve','status','--json']));
  const configured=inspectServe(config,url,c.port);
  if(command==='serve-off'){
    if(!configured)throw Error('No matching Dishcrave HTTPS Serve route found. Nothing was changed.');
    await run(tailscale,['serve','--bg','--https=443','off']);
    console.log('Disabled only the Dishcrave HTTPS Serve listener. The local media server is still running.');return;
  }
  if(command==='start'){
    await ensureMedia();
    if(!configured){
      if(!status.CertDomains?.includes(new URL(url).hostname))throw Error('Enable HTTPS/Serve for this machine in the Tailscale console, then rerun. No account/security policies were changed.');
      await run(tailscale,['serve','--bg','--https=443',`http://127.0.0.1:${c.port}`]);
    }
  }
  const after=JSON.parse(await run(tailscale,['serve','status','--json']));
  if(!inspectServe(after,url,c.port))throw Error('Dishcrave private HTTPS Serve is not configured. Run scripts/start-team-server.sh.');
  if(!await health('http://127.0.0.1:8080'))throw Error('The local media server is offline.');
  if(!await health(url))throw Error('Private HTTPS health failed. Check Tailscale DNS, certificate status and access policy.');
  const protectedResult=await fetch(`${url}/v1/media/team-auth-check`,{redirect:'error',signal:AbortSignal.timeout(10000)});
  if(protectedResult.status!==401)throw Error('Protected media did not reject a missing Firebase token. Review server authorization before sharing.');
  await mkdir(path.join(root,'.team'),{recursive:true});
  await writeFile(path.join(root,'.team','media-url.json'),JSON.stringify({MEDIA_SERVER_BASE_URL:url},null,2)+'\n',{mode:0o600});
  console.log(`Private HTTPS is healthy: ${url}\nTailscale: connected; Funnel: disabled; Firebase authentication: required.\nBackend bind: ${c.host}:8080 (${c.host==='127.0.0.1'?'private proxy only':'LAN workflow preserved; tailnet grants must restrict teammates to TCP 443'}).\nFlutter: flutter run --dart-define-from-file=.team/media-url.json\nNo teammate was invited. Review the least-privilege policy before sharing this machine.`);
}
if(process.argv[1]&&path.resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  main(process.argv[2]).catch(error=>{console.error(error.message);process.exitCode=1;});
}
