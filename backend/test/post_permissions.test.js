import test from 'node:test';
import assert from 'node:assert/strict';
import {DatabaseSync} from 'node:sqlite';
import {assertEditable} from '../src/media/post_permissions.js';
test('edit deadline uses server time, ownership and original publication timestamp',()=>{
 const post={authorUid:'alice',createdAt:{toMillis:()=>1000000}};
 assert.doesNotThrow(()=>assertEditable(post,'alice',1599999));
 assert.throws(()=>assertEditable(post,'alice',1600000),e=>e.status===403);
 assert.throws(()=>assertEditable(post,'bob',1000001),e=>e.status===403);
 assert.throws(()=>assertEditable({...post,editedAt:{toMillis:()=>1600000}},'alice',1600001),e=>e.status===403);
 assert.throws(()=>assertEditable(null,'alice'),e=>e.status===403);
});

test('authenticated edit endpoint rejects foreign authors, expired edits and stale revisions',async t=>{
 const {createMediaApp}=await import('../src/media/app.js');
 const {MediaError}=await import('../src/media/config.js');
 let post={authorUid:'alice',createdAt:{toMillis:()=>Date.now()-1000},revision:0};
 const services={verify:async token=>({uid:token}),editPost:async(id,uid,data)=>{
  assertEditable(post,uid);
  if(data.expectedRevision!==post.revision)throw new MediaError(409,'Changed');
  post={...post,caption:data.caption,revision:post.revision+1};
 }};
 const storage={db:new DatabaseSync(':memory:')};
 const server=createMediaApp({config:{},storage,services}).listen(0,'127.0.0.1');
 await new Promise(r=>server.once('listening',r));
 t.after(async()=>{await new Promise(r=>server.close(r));storage.db.close();});
 const patch=(uid,revision)=>fetch(`http://127.0.0.1:${server.address().port}/v1/posts/post-edit-test`,{method:'PATCH',headers:{Authorization:`Bearer ${uid}`,'Content-Type':'application/json'},body:JSON.stringify({caption:'Updated',category:'Pasta',expectedRevision:revision})});
 assert.equal((await patch('bob',0)).status,403);
 assert.equal((await patch('alice',0)).status,200);
 assert.equal((await patch('alice',0)).status,409);
 post.createdAt={toMillis:()=>Date.now()-600001};
 assert.equal((await patch('alice',1)).status,403);
});
