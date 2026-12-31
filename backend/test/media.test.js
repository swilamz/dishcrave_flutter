import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, rm, readFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import sharp from 'sharp';
import { config as loadConfig, MediaError } from '../src/media/config.js';
import { openStorage } from '../src/media/storage.js';
import { createMediaApp } from '../src/media/app.js';

test('upload, authorization, idempotency, publication, range, restart and cleanup', async t => {
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-test-'));
 const config={...loadConfig({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1'}),imageBytes:2000,videoBytes:5000};
 const posts=new Map();
 let blocked=false;
 const services={verify:async token=>{if(!['alice','bob'].includes(token))throw new MediaError(401,'Invalid');return {uid:token};},getPost:async (id,viewer)=>blocked && viewer==='bob'?null:posts.get(id),publish:async(id,p)=>{const old=posts.get(id);if(old&&old.publishKey!==p.publishKey)throw new MediaError(409,'Conflict');posts.set(id,p);},deletePost:async(id,uid)=>{if(posts.has(id)&&posts.get(id).authorUid!==uid)throw new MediaError(403,'Forbidden');posts.delete(id);}};
 let storage=await openStorage(config),server;
 const start=async()=>{server=createMediaApp({config,storage,services}).listen(0,'127.0.0.1');await new Promise(r=>server.once('listening',r));return `http://127.0.0.1:${server.address().port}`;};
 let base=await start();
 const stop=async()=>{await new Promise(r=>server.close(r));await storage.close();};
 t.after(async()=>{await stop();await rm(root,{recursive:true,force:true});});
 const req=(url,options={},user='alice')=>fetch(base+url,{...options,headers:{Authorization:`Bearer ${user}`,...options.headers}});
 const photo=await sharp({create:{width:10,height:10,channels:3,background:'#055052'}}).png().toBuffer();
 const upload=(body=photo,slot=0,post='post-testing')=>req(`/v1/media/upload?postId=${post}&slot=${slot}`,{method:'POST',headers:{'Content-Type':'application/octet-stream'},body});
 assert.equal((await fetch(base+'/health')).status,200);
 assert.equal((await fetch(base+'/v1/media/upload',{method:'POST'})).status,401);
 assert.equal((await req('/v1/media/nope',{},'invalid')).status,401);
 assert.equal((await upload(Buffer.from('executable content'))).status,415);
 assert.equal((await upload(Buffer.alloc(5001))).status,413);
 assert.equal((await upload(photo,6)).status,400);
 assert.equal((await upload(photo,0,'../outside')).status,400);
 const first=await upload();assert.equal(first.status,201);const item=await first.json();
 assert.deepEqual([item.width,item.height],[10,10]);
 const duplicate=await upload();assert.equal(duplicate.status,200);const retry=await duplicate.json();assert.equal(retry.mediaId,item.mediaId);assert.deepEqual([retry.width,retry.height],[10,10]);
 assert.equal((await req(`/v1/media/${item.mediaId}`,{},'bob')).status,404);
 assert.equal((await req(`/v1/media/${item.mediaId}`,{method:'DELETE'},'bob')).status,403);
 const body={caption:'Fresh pasta',category:'Pasta',mediaIds:[item.mediaId]};
 const publish=(data=body)=>req('/v1/posts/post-testing/publish',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(data)});
 assert.equal((await publish()).status,200);assert.equal((await publish({...body,authorRestaurantId:null})).status,200);assert.equal(posts.size,1);
 const published=posts.get('post-testing').media[0];
 assert.deepEqual([published.width,published.height],[10,10]);
 blocked=true;
 for(const suffix of ['', '/thumbnail']) {
   assert.equal((await req(`/v1/media/${item.mediaId}${suffix}`,{headers:{Range:'bytes=0-9'}},'bob')).status,404);
 }
 blocked=false;
 const read=await req(`/v1/media/${item.mediaId}`,{},'bob');assert.equal(read.status,200);assert.equal(read.headers.get('content-type'),'image/jpeg');
 assert.equal((await req(`/v1/media/${item.mediaId}`,{headers:{Range:'bytes=0-9'}})).status,206);
 assert.equal((await req(`/v1/media/${item.mediaId}/thumbnail`)).status,200);
 assert.equal((await req(`/v1/media/${item.mediaId}`,{method:'DELETE'})).status,409);
 await storage.cleanup(Date.now()+config.retention+1000);assert.ok(storage.get(item.mediaId));
 await stop();storage=await openStorage(config);base=await start();
 assert.ok((await readFile(storage.file(item.mediaId))).length);assert.equal((await req(`/v1/media/${item.mediaId}`)).status,200);
 const draft=await(await upload(photo,0,'post-abandoned')).json();await storage.cleanup(Date.now()+config.retention+1000);assert.equal(storage.get(draft.mediaId),undefined);assert.ok(storage.get(item.mediaId));
 assert.equal((await req('/v1/posts/post-testing',{method:'DELETE'},'bob')).status,403);
 assert.equal((await req('/v1/posts/post-testing',{method:'DELETE'})).status,204);
 assert.equal((await req(`/v1/media/${item.mediaId}`)).status,404);
});

test('draft cleanup cannot delete media pinned for publication after the scan', async t => {
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-cleanup-race-'));
 const config=loadConfig({MEDIA_STORAGE_ROOT:root});
 const storage=await openStorage(config);
 t.after(async()=>{await storage.close();await rm(root,{recursive:true,force:true});});
 const insert=storage.db.prepare('INSERT INTO media(id,uid,post,slot,state,created) VALUES(?,?,?,?,?,?)');
 insert.run('expired-first','alice','first-draft',0,'ready',0);
 insert.run('expired-second','alice','second-draft',0,'ready',0);
 const pending=storage.cleanup();
 assert.equal(storage.get('expired-first').state,'expiring');
 storage.db.prepare("UPDATE media SET state='publishing' WHERE id=?").run('expired-second');
 await pending;
 assert.equal(storage.get('expired-first'),undefined);
 assert.equal(storage.get('expired-second').state,'publishing');
});

test('real video validation/preview and low capacity reject safely', async t => {
 const {execFile}=await import('node:child_process'); const {promisify}=await import('node:util');const exec=promisify(execFile);
 const {processMedia,videoAvailable}=await import('../src/media/processing.js');
 if(!await videoAvailable())return t.skip('Install FFmpeg for video integration checks');
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-video-'));t.after(()=>rm(root,{recursive:true,force:true}));
 const config=loadConfig({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1048576'});
 const source=path.join(root,'source.mp4');
 await exec('ffmpeg',['-nostdin','-v','error','-f','lavfi','-i','color=c=teal:s=160x120:d=1','-c:v','libx264','-pix_fmt','yuv420p',source]);
 const result=await processMedia(source,path.join(root,'out.media'),path.join(root,'thumb.jpg'),config);
 assert.equal(result.type,'video'); assert.ok((await readFile(path.join(root,'thumb.jpg'))).length>0);
 const storage=await openStorage(config);
 await assert.rejects(storage.capacity(),e=>e.status===507);
 storage.db.prepare('INSERT INTO media(id,uid,post,slot,state,created) VALUES(?,?,?,?,?,?)').run('incomplete','alice','post-testing',0,'uploading',Date.now());
 storage.db.prepare('INSERT INTO media(id,uid,post,slot,state,created) VALUES(?,?,?,?,?,?)').run('expired-interrupted','alice','post-expired',0,'expiring',Date.now());
 await storage.close();const reopened=await openStorage(config);
 assert.equal(reopened.get('incomplete'),undefined);assert.equal(reopened.get('expired-interrupted'),undefined);await reopened.close();

});

test('avatars validate ownership, persist across restart, synchronize stable references and protect deletion', async t => {
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-avatar-'));
 const config={...loadConfig({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1'}),imageBytes:2000,videoBytes:5000};
 const avatars=new Map();
 const services={verify:async token=>{if(!['alice','bob'].includes(token))throw new MediaError(401,'Invalid');return {uid:token};}, getPost:async()=>null, getAvatar:async uid=>avatars.get(uid), setAvatar:async(uid,id)=>avatars.set(uid,id), deletePost:async()=>{}};
 let storage=await openStorage(config), server;
 const start=async()=>{server=createMediaApp({config,storage,services}).listen(0,'127.0.0.1'); await new Promise(r=>server.once('listening',r)); return `http://127.0.0.1:${server.address().port}`;};
 let base=await start();
 const stop=async()=>{await new Promise(r=>server.close(r)); await storage.close();};
 t.after(async()=>{await stop();await rm(root,{recursive:true,force:true});});
 const req=(url,options={},user='alice')=>fetch(base+url,{...options,headers:{Authorization:`Bearer ${user}`,...options.headers}});
 const photo=await sharp({create:{width:16,height:16,channels:3,background:'#055052'}}).png().toBuffer();
 const upload=async post=>(await req(`/v1/media/upload?postId=${post}&slot=0`,{method:'POST',headers:{'Content-Type':'application/octet-stream'},body:photo})).json();
 const set=(id,user='alice')=>req('/v1/profile/avatar',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({mediaId:id})},user);
 const image=await upload('avatar-first');
 assert.equal((await set(image.mediaId,'bob')).status,403);
 assert.equal((await set(image.mediaId)).status,200);
 assert.equal((await set(image.mediaId)).status,200);
 assert.equal(avatars.get('alice'),image.mediaId);
 assert.ok(storage.file(image.mediaId).includes('/avatars/'));
 assert.equal((await req(`/v1/media/${image.mediaId}`,{},'bob')).status,200);
 assert.equal((await req(`/v1/media/${image.mediaId}`,{method:'DELETE'},'bob')).status,403);
 assert.equal((await req(`/v1/media/${image.mediaId}`,{method:'DELETE'})).status,409);
 assert.equal((await req('/v1/posts/avatar-first',{method:'DELETE'})).status,409);
 const ordinary=await upload('post-not-avatar');
 assert.equal((await set(ordinary.mediaId)).status,403);
 await storage.cleanup(Date.now()+config.retention+1000);
 assert.ok(storage.get(image.mediaId));
 await stop(); storage=await openStorage(config); base=await start();
 assert.equal((await req(`/v1/media/${image.mediaId}`,{},'bob')).status,200);
 const replacement=await upload('avatar-replacement');
 assert.equal((await set(replacement.mediaId)).status,200);
 assert.equal((await req(`/v1/media/${image.mediaId}`,{},'bob')).status,404);
 assert.equal((await req(`/v1/media/${replacement.mediaId}`,{},'bob')).status,200);
 assert.equal((await req(`/v1/media/${image.mediaId}`,{method:'DELETE'})).status,204);
});
test('restaurant branding persists across restart and rejects foreign uploads',async t=>{
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-business-')),config={...loadConfig({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1'})};
 let restaurant,avatarId;
 const services={verify:async token=>({uid:token}),getPost:async()=>null,getAvatar:async()=>avatarId,setAvatar:async(uid,id)=>{avatarId=id;},social:{application:async(uid,data)=>{restaurant=data;return {id:uid,status:'pending'};},db:{doc:()=>({get:async()=>({data:()=>restaurant})})}}};
 let storage=await openStorage(config),server;
 const start=async()=>{server=createMediaApp({config,storage,services}).listen(0,'127.0.0.1');await new Promise(r=>server.once('listening',r));return `http://127.0.0.1:${server.address().port}`;};
 let base=await start();const stop=async()=>{await new Promise(r=>server.close(r));await storage.close();};
 t.after(async()=>{await stop();await rm(root,{recursive:true,force:true});});
 const req=(url,options={},user='alice')=>fetch(base+url,{...options,headers:{Authorization:`Bearer ${user}`,...options.headers}});
 const photo=await sharp({create:{width:16,height:16,channels:3,background:'#055052'}}).png().toBuffer();
 const upload=async post=>(await req(`/v1/media/upload?postId=${post}&slot=0`,{method:'POST',headers:{'Content-Type':'application/octet-stream'},body:photo})).json();
 const logo=await upload('avatar-business-logo'),cover=await upload('business-cover');
 assert.equal((await req('/v1/profile/avatar',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({mediaId:logo.mediaId})})).status,200);
 const data={name:'QA Cafe',category:'Cafe',description:'Cafe test description',email:'qa@example.com',phone:'123456789',applicant:'QA Owner',address:'123 QA Street',location:'Cairo',evidence:'Registration reference for verification',logoId:logo.mediaId,coverId:cover.mediaId,menuIds:[],hours:''};
 const apply=user=>req('/v1/business/application',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({submit:true,data})},user);
 assert.equal((await apply('bob')).status,403);assert.equal((await apply('alice')).status,200);
 avatarId='another-avatar-reference';
 assert.equal((await req(`/v1/media/${logo.mediaId}`,{},'bob')).status,200);
 assert.equal((await req(`/v1/media/${logo.mediaId}`,{method:'DELETE'})).status,409);
 await storage.cleanup(Date.now()+config.retention+1000);assert.ok(storage.get(logo.mediaId));
 await stop();storage=await openStorage(config);base=await start();
 assert.equal((await req(`/v1/media/${logo.mediaId}`,{},'bob')).status,200);
 assert.equal((await req(`/v1/media/${logo.mediaId}`,{method:'DELETE'},'bob')).status,403);
 assert.equal((await req(`/v1/media/${logo.mediaId}`,{method:'DELETE'})).status,409);
});

test('restaurant menu endpoint uses verified identity and requires authentication',async t=>{
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-menu-http-'));
 const config=loadConfig({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1'}),storage=await openStorage(config);
 let actor;
 const services={verify:async token=>{if(!['alice','bob'].includes(token))throw new MediaError(401,'Invalid');return {uid:token};},
  social:{restaurantMenu:async(uid,rid,body)=>{actor=uid;if(uid!=='bob')throw new MediaError(403,'Not a manager');assert.equal(rid,'cafe');return {saved:true,revision:1};}}};
 const server=createMediaApp({config,storage,services}).listen(0,'127.0.0.1');await new Promise(r=>server.once('listening',r));
 t.after(async()=>{await new Promise(r=>server.close(r));await storage.close();await rm(root,{recursive:true,force:true});});const url=`http://127.0.0.1:${server.address().port}/v1/business/restaurants/cafe/menu`;
 const send=token=>fetch(url,{method:'PUT',headers:{'Content-Type':'application/json',...(token?{Authorization:`Bearer ${token}`}:{})},body:JSON.stringify({items:[],expectedRevision:0,requestId:'save'})});
 assert.equal((await send()).status,401);assert.equal((await send('invalid')).status,401);
 assert.equal((await send('alice')).status,403);assert.equal(actor,'alice');
 const result=await send('bob');assert.equal(result.status,200);assert.equal(actor,'bob');assert.deepEqual(await result.json(),{saved:true,revision:1});
});

test('item-review routes derive authorship from verified tokens and block unauthenticated calls',async t=>{
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-item-route-'));
 const config={...loadConfig({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1'})},storage=await openStorage(config),calls=[];
 const services={verify:async token=>{if(token!=='alice')throw new MediaError(401,'Invalid');return{uid:'alice'};},itemReview:async(...args)=>{calls.push(args);return{saved:true};}};
 const server=createMediaApp({config,storage,services}).listen(0,'127.0.0.1');await new Promise(r=>server.once('listening',r));
 t.after(async()=>{await new Promise(r=>server.close(r));await storage.close();await rm(root,{recursive:true,force:true});});
 const url=`http://127.0.0.1:${server.address().port}/v1/business/restaurants/cafe/items/coffee/review`,body={rating:4,text:'Nice',expectedRevision:0,requestId:'route-test'};
 assert.equal((await fetch(url,{method:'PUT',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)})).status,401);
 for(const method of ['PUT','DELETE'])assert.equal((await fetch(url,{method,headers:{'Content-Type':'application/json',Authorization:'Bearer alice'},body:JSON.stringify(body)})).status,200);
 assert.equal(calls.length,2);assert.deepEqual(calls[0],['alice','cafe','coffee',body]);assert.equal(calls[1][4],true);
});

test('branding for a claimed restaurant stays public across management transfer while personal avatars stay private', async t => {
  const root = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-claimed-media-'));
  const config = loadConfig({MEDIA_STORAGE_ROOT: root, MIN_FREE_MB: '1'});
  const storage = await openStorage(config);
  const records = new Map([
    ['businessApplications/alice', {status: 'pending', claimRestaurantId: 'directory-cafe'}],
    ['restaurants/directory-cafe', {name: 'Directory Cafe'}],
  ]);
  let personalAvatar;
  const services = {
    verify: async uid => ({uid}),
    getPost: async () => null,
    getAvatar: async () => personalAvatar,
    getPublicAvatar: async () => null,
    setAvatar: async (_uid, mediaId) => {personalAvatar=mediaId;},
    social: {
      db: {
        doc: key => ({get: async () => ({data: () => records.get(key)})}),
        collection: () => ({
          where: (field,op,value) => ({
            get: async () => ({
              docs: [...records.entries()]
                .filter(([key,data])=>key.startsWith('restaurants/')&&(op==='array-contains'?data[field]?.includes(value):data[field]===value))
                .map(([,data])=>({data:()=>data})),
            }),
          }),
        }),
      },
      claimRestaurant: async uid => {
        assert.equal(uid, 'alice');
        return {id: uid, status: 'pending'};
      },
      restaurantMedia: async (uid, rid, media, prepare) => {
        assert.equal(rid, 'directory-cafe');
        const listing=records.get('restaurants/directory-cafe');
        if(!listing.managerUids.includes(uid))throw new MediaError(403,'Forbidden.');
        await prepare(listing);
        records.set('restaurants/directory-cafe', {...listing,...media});
      },
    },
  };
  const server = createMediaApp({config, storage, services}).listen(0, '127.0.0.1');
  await new Promise(resolve => server.once('listening', resolve));
  t.after(async () => {
    await new Promise(resolve => server.close(resolve));
    await storage.close();
    await rm(root, {recursive: true, force: true});
  });
  const base = `http://127.0.0.1:${server.address().port}`;
  const request = (url, options = {}, uid = 'alice') => fetch(base+url, {
    ...options, headers: {Authorization: `Bearer ${uid}`, ...options.headers},
  });
  const claim = await request('/v1/business/claim', {
    method: 'POST', headers: {'Content-Type': 'application/json'},
    body: JSON.stringify({restaurantId: 'directory-cafe', applicant: 'Alice', evidence: 'Business registration number'}),
  });
  assert.equal(claim.status, 200);
  assert.deepEqual(await claim.json(), {id: 'alice', status: 'pending'});
  const image = await sharp({create: {width: 16, height: 16, channels: 3, background: '#055052'}}).png().toBuffer();
  const upload = await request('/v1/media/upload?postId=avatar-legacy-logo&slot=0', {
    method: 'POST', headers: {'Content-Type': 'application/octet-stream'}, body: image,
  });
  const {mediaId} = await upload.json();
  const imageContent = {'Content-Type': 'application/json'};
  const setAvatar = await request('/v1/profile/avatar', {
    method: 'POST', headers: imageContent, body: JSON.stringify({mediaId}),
  });
  assert.equal(setAvatar.status,200);
  const mediaPath = `/v1/media/${mediaId}`;
  assert.equal((await request(mediaPath, {}, 'bob')).status, 404);
  assert.equal((await request(mediaPath)).status,200);
  records.set('businessApplications/alice', {status: 'approved', claimRestaurantId: 'directory-cafe'});
  const listingKey='restaurants/directory-cafe';
  records.set(listingKey,{name:'Directory Cafe',managerUids:['alice'],verificationStatus:'approved'});
  const updateBranding = (body,uid='alice') => request('/v1/business/restaurants/directory-cafe/media', {
    method: 'PUT', headers: imageContent, body: JSON.stringify(body),
  },uid);
  const branding = await updateBranding({logoId:mediaId});
  assert.equal(branding.status, 200);
  assert.equal((await request(mediaPath, {}, 'bob')).status, 200);

  // A successor can keep the same image after the uploader loses access.
  records.delete('businessApplications/alice');
  records.get(listingKey).managerUids=['bob'];
  assert.equal((await updateBranding({logoId:mediaId},'bob')).status,200);
  assert.equal((await updateBranding({logoId:null})).status,403);
  assert.equal((await request(mediaPath, {}, 'bob')).status,200);
  personalAvatar='replacement';
  assert.equal((await request(mediaPath, {method: 'DELETE'})).status, 409);
  records.get(listingKey).suspended=true;
  assert.equal((await request(mediaPath, {}, 'bob')).status,404);
});

test('malformed JSON gets a safe 400 while oversized and backend failures keep their status', async t => {
 const root = await mkdtemp(path.join(os.tmpdir(),'dishcrave-json-'));
 const config = loadConfig({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1'});
 const storage = await openStorage(config);
 const services = {
   verify:async()=>({uid:'alice'}),
   dishPick:{save:async()=>{throw new Error('private server error');}},
 };
 const server = createMediaApp({config,storage,services}).listen(0,'127.0.0.1');
 await new Promise(resolve=>server.once('listening',resolve));
 t.after(async()=>{
   await new Promise(resolve=>server.close(resolve));
   await storage.close();
   await rm(root,{recursive:true,force:true});
 });
 const send=body=>fetch(`http://127.0.0.1:${server.address().port}/v1/dish-pick/saved`,{
   method:'PUT',headers:{Authorization:'Bearer test','Content-Type':'application/json'},body,
 });
 const malformed=await send('{"secretValue":');
 assert.equal(malformed.status,400);
 const message=await malformed.json();
 assert.match(message.error,/JSON/);
 assert.doesNotMatch(JSON.stringify(message),/secretValue/);
 assert.equal((await send(JSON.stringify({text:'a'.repeat(40000)}))).status,413);
 const internal=await send('{}');
 assert.equal(internal.status,503);
 assert.doesNotMatch(await internal.text(),/private server error/);
});

test('pre-route authorization diagnostics distinguish range reads without identifying the viewer or media', async t=>{
  const root=await mkdtemp(path.join(os.tmpdir(),'media-diagnostics-'));
  const config=loadConfig({MEDIA_STORAGE_ROOT:root});
  const storage=await openStorage(config);
  const services={verify:async()=>{throw new MediaError(401,'Invalid','auth/id-token-expired');}};
  const server=createMediaApp({config,storage,services}).listen(0,'127.0.0.1');
  t.after(async()=>{
    await new Promise(resolve=>server.close(resolve));
    await storage.close();
    await rm(root,{recursive:true,force:true});
  });
  await new Promise(resolve=>server.once('listening',resolve));
  const logs=[];
  t.mock.method(console,'warn',(_message,fields)=>logs.push(fields));
  for(const suffix of ['', '/thumbnail']){
    const result=await fetch('http://127.0.0.1:'+server.address().port+'/v1/media/private-item'+suffix+'?private-query=1',
      {headers:{Authorization:'Bearer private-token',Range:'bytes=200-300'}});
    assert.equal(result.status,401);
    await result.text();
  }
  assert.deepEqual(logs.map(row=>row.transfer),['range','thumbnail']);
  assert.ok(logs.every(row=>row.route==='/v1/media/:mediaId'&&row.code==='auth/id-token-expired'));
  assert.doesNotMatch(JSON.stringify(logs),/private-|200-300/);
});
