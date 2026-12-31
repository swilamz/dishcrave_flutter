import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,chownSync,chmodSync,mkdtempSync,rmSync,symlinkSync,mkdirSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';

test('origin preflight checks upload buffer access as the worker, rejecting missing and redirected paths', t=>{
  const script=fileURLToPath(new URL('../../scripts/check-upload-buffer.sh',import.meta.url));
  const root=mkdtempSync(join(tmpdir(),'upload-access-'));
  t.after(()=>rmSync(root,{force:true,recursive:true}));
  const dir=join(root,'body');
  const asWorker=process.getuid()===0?{uid:65534,gid:65534}:{};
  const check=()=>spawnSync('sh',['-s','--',dir],{...asWorker,input:readFileSync(script),cwd:tmpdir()}).status;
  chmodSync(root,0o711);
  assert.equal(check(),1);
  symlinkSync(tmpdir(),dir);
  assert.equal(check(),1);
  rmSync(dir);
  mkdirSync(dir,{mode:0o500});
  assert.equal(check(),1);
  if(process.getuid()===0)chownSync(dir,65534,65534);
  chmodSync(dir,0o700);
  assert.equal(check(),0);
});
