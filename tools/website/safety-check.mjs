// Local, value-redacted checks for the release surface. Do not traverse private exports.
import {readFile,readdir} from 'node:fs/promises';
import {join} from 'node:path';
import assert from 'node:assert/strict';
import {isPublicWebsitePath} from './prepare-worker-hosting.mjs';

const check = async path => {
  const text=await readFile(path,'utf8');
  for(const pattern of [
    /-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----/,
    /\b(?:re_[\w-]{24,}|gh[pousr]_[a-zA-Z0-9]{30,}|AKIA[A-Z0-9]{16})\b/,
    /(?:TURNSTILE_SECRET_KEY|TOKEN_SIGNING_SECRET|RATE_LIMIT_SECRET|RESEND_API_KEY|CLOUDFLARE_API_TOKEN)["']?\s*[:=]\s*["'][\w-]{16,}["']/,
    /"private_key"\s*:\s*"/,
  ]) assert(!pattern.test(text),'Review possible credential in '+path);
  if(path.startsWith('website/')) {
    assert(!/\.innerHTML\s*=|\beval\s*\(|document\.write\s*\(|\bRESEND_API_KEY\b|\bTOKEN_SIGNING_SECRET\b/.test(text),'Unsafe browser sink or binding in '+path);
  }
};
for(const dir of ['website','backend/waitlist-worker/src','backend/waitlist-worker/migrations','backend/waitlist-worker/scripts']){
  for(const name of await readdir(dir,{recursive:true})){
    if(dir==='website'&&!isPublicWebsitePath(name))continue;
    if(/\.(?:js|mjs|html|css|sql)$/.test(name))await check(join(dir,name));
  }
}
for(const file of ['backend/waitlist-worker/wrangler.jsonc','backend/src/waitlist/email_template.js','backend/src/media/verification_templates.js','tools/website/hosting-template.json'])await check(file);
const config=JSON.parse((await readFile('backend/waitlist-worker/wrangler.jsonc','utf8')).replace(/^\s*\/\/.*$/gm,''));
const {staging,production}=config.env;
assert.equal(config.d1_databases[0].remote,false);
assert.notEqual(staging.d1_databases[0].database_id,production.d1_databases[0].database_id);
assert.notEqual(staging.ratelimits[0].namespace_id,production.ratelimits[0].namespace_id);
assert(staging.vars.WAITLIST_STAGING_RECIPIENTS.split(',').every(v=>v.endsWith('@resend.dev')));
for(const [period,max] of [['DAILY',100],['MONTHLY',3000]]){
  const key='WAITLIST_EMAIL_'+period+'_LIMIT';
  assert(Number(production.vars[key])+Number(staging.vars[key])<=max);
}
console.log('Waitlist source, credentials patterns and environment checks passed');
