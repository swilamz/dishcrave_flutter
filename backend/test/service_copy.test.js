import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,readdirSync,existsSync} from 'node:fs';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';

test('publishing instructions and service configuration use hosted media in both languages',()=>{
  const root=fileURLToPath(new URL('../../',import.meta.url));
  const read=name=>readFileSync(join(root,name),'utf8');
  const stale=new RegExp(['mac'+'book','tail'+'scale','ts'+'\\.net','bod'+'das','same '+'wi-?fi','team'+'-server','local development '+'media server'].join('|'),'i');
  const files=['README.md','backend/.env.example','backend/.env.media.example','ios/Runner/Info-Debug.plist','ios/Runner/Info-Profile.plist'];
  for(const folder of ['docs','lib','backend/scripts','backend/src']){
    for(const name of readdirSync(join(root,folder),{recursive:true})){
      if(/\.(md|dart|arb|js|mjs)$/.test(name))files.push(join(folder,name));
    }
  }
  for(const name of files)assert.equal(stale.test(read(name)),false,name);
  for(const name of ['backend/scripts/com.dishcrave.'+'media.plist.example','docs/LOCAL_'+'MEDIA_SERVER.md']){
    assert.equal(existsSync(join(root,name)),false);
  }
  for(const lang of ['en','ar']){
    const messages=JSON.parse(read('lib/l10n/app_'+lang+'.arb'));
    for(const key of ['mediaNetwork','completion49','uploadInterrupted']){
      assert.match(messages[key],lang==='ar'?/الإنترنت|اتصالك/:/internet|connection/);
    }
  }
});
