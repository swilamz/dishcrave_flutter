// Copied outside the Hosting public directory. Firebase runs this before upload.
import {createHash} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {lstat, readFile, readdir, realpath} from 'node:fs/promises';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import assert from 'node:assert/strict';

export async function fingerprint(root) {
  const hashes = {};
  async function visit(name) {
    const file = join(root,name);
    const stat = await lstat(file);
    if (stat.isDirectory()) {
      for (const item of (await readdir(file)).sort()) await visit(name + '/' + item);
      return;
    }
    if (!stat.isFile() || stat.nlink !== 1) throw Error('Unexpected file type in release.');
    hashes[name] = createHash('sha256').update(await readFile(file)).digest('hex');
  }
  for(const name of ['website','firebase.json','.firebaserc']) await visit(name);
  return hashes;
}

export async function verifyHealth(targets, request = fetch) {
  for (const [origin,{apiOrigin}] of Object.entries(targets)) {
    const response = await request(apiOrigin + '/api/waitlist/health',{
      headers:{Origin:origin}, redirect:'error',signal:AbortSignal.timeout(10000),
    });
    const body = await response.json();
    if(response.status !== 200 || body.service !== 'dishcrave-waitlist' || body.ok !== true ||
      body.contractVersion !== 2 || response.headers.get('access-control-allow-origin') !== origin) {
      throw Error('Worker must be healthy with contract v2 and matching CORS for ' + origin);
    }
  }
}

export function hostingCommand(mode, action) {
  assert(['production','staging'].includes(mode) && action === '--publish-'+mode,
    'Choose the exact artifact environment.');
  const args = mode === 'production'
    ? ['deploy','--only','hosting:website']
    : ['hosting:channel:deploy','waitlist-staging','--only','website','--no-authorized-domains'];
  return [...args,'--project','dishcrave-app'];
}

// Node resolves symlinks in import.meta.url. The caller may use a temporary
// directory alias such as /var/folders on macOS.
const entryPath = process.argv[1] && await realpath(process.argv[1]).catch(() => null);
if (entryPath === fileURLToPath(import.meta.url)) {
  const root = fileURLToPath(new URL('.',import.meta.url));
  const {hashes,targets,mode} = JSON.parse(await readFile(join(root,'manifest.json'),'utf8'));
  assert.deepEqual(await fingerprint(root),hashes,'Release changed. Rebuild from reviewed files.');
  const action = process.argv[2];
  assert(process.argv.length <= 3);
  if(action && action !== '--offline'){
    const args = hostingCommand(mode, action);
    await verifyHealth(targets);
    execFileSync('firebase',args,{cwd:root,stdio:'inherit',
      env:{...process.env,DISHCRAVE_HOSTING_ACTION:action}});
  } else if(!action){
    assert.equal(process.env.GCLOUD_PROJECT,'dishcrave-app');
    hostingCommand(mode,process.env.DISHCRAVE_HOSTING_ACTION);
    await verifyHealth(targets);
  }
  console.log('Release files verified for ' + mode);
}
