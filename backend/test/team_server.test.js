import test from 'node:test';
import assert from 'node:assert/strict';
import {tailnetUrl,inspectServe,validateBackend} from '../../scripts/team-server.mjs';
const status={BackendState:'Running',Self:{Online:true,DNSName:'mac.test-tail.ts.net.'},CurrentTailnet:{MagicDNSEnabled:true}};
const url='https://mac.test-tail.ts.net';
const serve={TCP:{443:{HTTPS:true}},Web:{'mac.test-tail.ts.net:443':{Handlers:{'/':{Proxy:'http://127.0.0.1:8080'}}}}};
test('only online Tailscale identities with MagicDNS produce a team URL',()=>{
 assert.equal(tailnetUrl(status),url);
 for(const variant of [{...status,BackendState:'NeedsLogin'},{...status,Self:{...status.Self,Online:false}},{...status,Self:{...status.Self,DNSName:'attacker.example'}},{...status,CurrentTailnet:{MagicDNSEnabled:false}}])assert.throws(()=>tailnetUrl(variant));
});
test('Serve checks require exact private HTTPS proxy and never replace unrelated routes',()=>{
 assert.equal(inspectServe(serve,url,8080),true);assert.equal(inspectServe({},url,8080),false);
 assert.throws(()=>inspectServe({...serve,AllowFunnel:{'mac.test-tail.ts.net:443':true}},url,8080));
 assert.throws(()=>inspectServe({...serve,Web:{'mac.test-tail.ts.net:443':{Handlers:{'/':{Proxy:'http://127.0.0.1:9000'}}}}},url,8080));
 assert.throws(()=>inspectServe({...serve,TCP:{443:{TCPForward:'127.0.0.1:22'}}},url,8080));
});
test('backend validation preserves the existing database and private external media storage',()=>{
 assert.equal(validateBackend({MEDIA_STORAGE_ROOT:'/tmp/private-test-media',HOST:'127.0.0.1'}).host,'127.0.0.1');
 assert.equal(validateBackend({MEDIA_STORAGE_ROOT:'/tmp/private-test-media',HOST:'0.0.0.0'}).host,'0.0.0.0');
 assert.throws(()=>validateBackend({PORT:'9999'}));
 assert.throws(()=>validateBackend({FIREBASE_PROJECT_ID:'another-project'}));
 assert.throws(()=>validateBackend({MEDIA_STORAGE_ROOT:process.cwd()}));
});
