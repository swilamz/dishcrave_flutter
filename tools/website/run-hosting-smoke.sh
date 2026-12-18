#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
root="$PWD"
mode="${1:-closed}"
sender=fixture@example.test
rules_source="$root/firestore.rules"
only=firestore,functions,hosting
case "$mode" in
  closed) flag=false; smoke=hosting-smoke.mjs ;;
  open) flag=true; smoke=hosting-open-smoke.mjs ;;
  unconfigured) flag=true; sender=''; smoke=hosting-smoke.mjs ;;
  deployed-rules) flag=false; only=firestore; smoke=deployed-rules-smoke.mjs
    rules_source="$root/outputs/website-qa/v4-release/deployed-firestore-rules.snapshot" ;;
  *) echo "Usage: $0 [closed|open|unconfigured|deployed-rules]" >&2; exit 2 ;;
esac
test -f "$rules_source"
if [ "${WAITLIST_REQUIRE_NODE22:-0}" = 1 ] && [ "$mode" != deployed-rules ]; then
  if [ "$(node -p 'process.versions.node.split(".")[0]')" != 22 ]; then
    echo "Release smoke requires Node 22 on PATH; refusing to validate on $(node --version)." >&2
    exit 2
  fi
fi
echo "Host Node runtime: $(node --version)"
mkdir -p "$root/outputs/website-qa"
tmp=$(mktemp -d "$root/outputs/website-qa/hosting-smoke.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/functions" "$tmp/runtime"
source_dir="$root/functions"
if [ -n "${WAITLIST_RELEASE_CANDIDATE:-}" ]; then
  candidate="$(cd "$WAITLIST_RELEASE_CANDIDATE" && pwd -P)"
  case "$candidate" in "$root"/outputs/website-qa/v4-release/*) ;; *) echo "Candidate must be in release QA directory" >&2; exit 2;; esac
  (cd "$candidate" && shasum -a 256 -c SHA256SUMS)
  source_dir="$candidate/functions"
fi
cp "$source_dir/package.json" "$source_dir/package-lock.json" "$tmp/functions/"
ln -s "$source_dir/node_modules" "$tmp/functions/node_modules"
ln -s "$root/website" "$tmp/website"
cp "$rules_source" "$tmp/firestore.rules"
cp firestore.indexes.json "$tmp/"
echo "Local test rules SHA-256: $(shasum -a 256 "$tmp/firestore.rules" | cut -d ' ' -f 1)"
if [ "$mode" != deployed-rules ]; then
if [ -n "${WAITLIST_RELEASE_CANDIDATE:-}" ]; then
  cp "$source_dir/bundle.js" "$tmp/functions/bundle.js"
else
  backend/node_modules/.bin/esbuild backend/src/verification_functions.js --bundle --platform=node --format=esm --target=node22 --packages=external --outfile="$tmp/functions/bundle.js"
fi
# Export the real bundled HTTP function only; do not load email trigger/scheduler exports.
printf "export {waitlistApi} from './bundle.js';\n" > "$tmp/functions/index.js"
printf "WAITLIST_ACCEPT_REGISTRATIONS=%s\nWAITLIST_EMAIL_FROM=%s\nBUSINESS_EMAIL_FROM=\n" "$flag" "$sender" > "$tmp/functions/.env.local"
printf "RESEND_API_KEY=fixture-not-a-real-key\n" > "$tmp/functions/.secret.local"
fi
node --input-type=module - "$tmp" <<'JS'
import fs from 'node:fs';
import net from 'node:net';
const tmp=process.argv[2],source=JSON.parse(fs.readFileSync('firebase.json')),hosting=JSON.parse(fs.readFileSync('tools/website/hosting-template.json')).hosting[0];
// Historical emulator fixtures only. Never used by the Hosting release.
hosting.rewrites=[{source:'/api/waitlist/**',function:{functionId:'waitlistApi',region:'europe-west1'}}];
delete hosting.target;hosting.site='demo-dishcrave';
const emulators={ui:{enabled:false},singleProjectMode:true};
const keys=['hosting','functions','firestore','hub','logging','eventarc','tasks'];const sockets=[];
for(const key of keys){const server=net.createServer();await new Promise(r=>server.listen(0,'127.0.0.1',r));sockets.push(server);emulators[key]={host:'127.0.0.1',port:server.address().port};}
const websocket=net.createServer();await new Promise(r=>websocket.listen(0,'127.0.0.1',r));sockets.push(websocket);emulators.firestore.websocketPort=websocket.address().port;
fs.writeFileSync(tmp+'/firebase.json',JSON.stringify({hosting,functions:[{source:'functions',codebase:'verification',runtime:'nodejs22'}],firestore:source.firestore,emulators},null,2));
fs.writeFileSync(tmp+'/ports.env','export WEBSITE_SMOKE_ORIGIN=http://127.0.0.1:'+emulators.hosting.port+'\nexport FIRESTORE_EMULATOR_HOST=127.0.0.1:'+emulators.firestore.port+'\n');
for(const server of sockets)server.close();
JS
source "$tmp/ports.env"
export GCLOUD_PROJECT=demo-dishcrave GOOGLE_CLOUD_PROJECT=demo-dishcrave
export WAITLIST_SMOKE_MODE="$mode"
# Isolate emulator locator files from other demo-dishcrave sessions on this Mac.
export TMPDIR="$tmp/runtime"
unset GOOGLE_APPLICATION_CREDENTIALS FIREBASE_TOKEN RESEND_API_KEY FIREBASE_EMULATOR_HUB FIREBASE_CONFIG
unset WAITLIST_ACCEPT_REGISTRATIONS WAITLIST_EMAIL_FROM BUSINESS_EMAIL_FROM
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export PATH="$JAVA_HOME/bin:$PATH"
cd "$tmp"
firebase emulators:exec --project demo-dishcrave --config firebase.json --only "$only" "node '$root/tools/website/$smoke'"
