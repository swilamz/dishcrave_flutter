#!/bin/bash
# Local preparation only. No Firebase deployment or production API calls.
set -euo pipefail
cd "$(dirname "$0")/../.."
root="$PWD"
if [ "$(node -p 'process.versions.node.split(".")[0]')" != 22 ]; then
  echo "Use Node 22 on PATH for the waitlist release candidate." >&2
  exit 2
fi
name="${1:-waitlist-node22-candidate}"
case "$name" in ""|*[!a-zA-Z0-9_-]*) echo "Invalid candidate name" >&2; exit 2;; esac
dir="$root/outputs/website-qa/v4-release/$name"
mkdir "$dir"
mkdir "$dir/functions"
cp functions/package-lock.json "$dir/functions/"
node --input-type=module - "$dir" <<'JS'
import fs from 'node:fs';
const dir=process.argv[2];
const pkg=JSON.parse(fs.readFileSync('functions/package.json'));
// firebase-admin's declared range accepts 2.1.7. The newer 2.1.8 and
// its database 1.1.6 require Node >=24.12; preserve the rest of the lock.
pkg.overrides={...pkg.overrides,'@firebase/database-compat':'2.1.7'};
fs.writeFileSync(dir+'/functions/package.json',JSON.stringify(pkg,null,2)+'\n');
fs.writeFileSync(dir+'/functions/.npmrc','engine-strict=true\n');
fs.writeFileSync(dir+'/firebase.json',JSON.stringify({functions:[{
  source:'functions',codebase:'verification',runtime:'nodejs22',
  ignore:['node_modules','.git','.env*','*.log']
}]},null,2)+'\n');
fs.writeFileSync(dir+'/functions/index.js',"export {waitlistApi,waitlistEmailCreated,waitlistEmailRetry} from './bundle.js';\n");
JS
backend/node_modules/.bin/esbuild backend/src/verification_functions.js --bundle --platform=node --format=esm --target=node22 --packages=external --outfile="$dir/functions/bundle.js"
(
  cd "$dir/functions"
  unset NODE_AUTH_TOKEN NPM_TOKEN
  export NPM_CONFIG_USERCONFIG="$dir/empty-user-npmrc" NPM_CONFIG_GLOBALCONFIG="$dir/empty-global-npmrc"
  touch "$NPM_CONFIG_USERCONFIG" "$NPM_CONFIG_GLOBALCONFIG"
  npm install --package-lock-only --ignore-scripts --engine-strict --no-audit --no-fund
  npm ci --omit=dev --ignore-scripts --engine-strict --no-audit --no-fund
)
rm -f "$dir/empty-user-npmrc" "$dir/empty-global-npmrc"
node --input-type=module - "$dir" <<'JS'
import fs from 'node:fs';
import assert from 'node:assert/strict';
const dir=process.argv[2];
const a=JSON.parse(fs.readFileSync('functions/package-lock.json')).packages;
const b=JSON.parse(fs.readFileSync(dir+'/functions/package-lock.json')).packages;
const names=[...new Set([...Object.keys(a),...Object.keys(b)])].filter(Boolean);
const changed=names.filter(n=>a[n]?.version!==b[n]?.version);
const packageName=n=>n.slice(n.lastIndexOf('node_modules/')+'node_modules/'.length);
const allowed=['@firebase/database','@firebase/database-compat'];
assert.deepEqual([...new Set(changed.map(packageName))].sort(),allowed);
for(const [name,version] of [['@firebase/database','1.1.5'],['@firebase/database-compat','2.1.7']]){
  const copies=Object.entries(b).filter(([n])=>n&&packageName(n)===name);
  assert.equal(copies.length,1,name);
  assert.equal(copies[0][1].version,version,name);
}
console.log('PASS release candidate lock changes only the two incompatible package versions');
JS
(
  cd "$dir/functions"
  unset GOOGLE_APPLICATION_CREDENTIALS FIREBASE_TOKEN RESEND_API_KEY
  export GCLOUD_PROJECT=demo-dishcrave GOOGLE_CLOUD_PROJECT=demo-dishcrave
  export FIREBASE_CONFIG='{"projectId":"demo-dishcrave"}'
  node --input-type=module <<'JS'
import assert from 'node:assert/strict';
const exports=await import('./index.js');
assert.deepEqual(Object.keys(exports).sort(),['waitlistApi','waitlistEmailCreated','waitlistEmailRetry']);
for(const [name,fn] of Object.entries(exports)){
  assert.equal(typeof fn,'function');
  assert(fn.__endpoint,name);
  assert.deepEqual(fn.__endpoint.region,['europe-west1'],name);
}
assert(exports.waitlistApi.__endpoint.httpsTrigger);
assert(exports.waitlistEmailCreated.__endpoint.eventTrigger);
assert.equal(exports.waitlistEmailRetry.__endpoint.scheduleTrigger.schedule,'every 5 minutes');
console.log('PASS exact three waitlist exports, HTTPS/event/schedule metadata and region');
JS
)
(
  cd "$dir"
  shasum -a 256 firebase.json functions/{index.js,bundle.js,package.json,package-lock.json,.npmrc} > SHA256SUMS
)
echo "Local candidate prepared: $dir"
echo "Not deployed. No provider credentials or admission-enabling configuration included."
