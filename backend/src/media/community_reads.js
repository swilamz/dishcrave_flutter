import { FieldPath, Timestamp } from 'firebase-admin/firestore';
import { z } from 'zod';
import { eligibleNotificationRecipients } from './blocks.js';
import { assertAccountActive } from './account_closure.js';
import { canManageRestaurant } from './business_identity.js';
import { MediaError } from './config.js';

const id = z.string().regex(/^[a-zA-Z0-9_-]{1,128}$/);
const ids = z.array(id).min(1).max(30);
const filter = z.enum(['authorUid','authorRestaurantId','businessRestaurantId']);
const stamp = z.tuple([z.number().int(),z.number().int().min(0).max(999999999),id]);
const page = {limit:z.number().int().min(1).max(100).default(24)};
const schema = z.discriminatedUnion('kind',[
  z.strictObject({kind:z.literal('posts'),...page, field:filter.optional(), values:ids.optional(),
    ids:ids.optional(), cursor:stamp.optional(), newer:z.boolean().optional(), newest:z.boolean().optional()}),
  z.strictObject({kind:z.literal('comments'),...page,parent:id,descending:z.boolean().optional()}),
  z.strictObject({kind:z.literal('reviews'),...page,parent:id}),
  z.strictObject({kind:z.literal('menuItemReviews'),...page,parent:id,item:id}),
  z.strictObject({kind:z.literal('commentCount'),parent:id}),
  z.strictObject({kind:z.literal('personalCount'),parent:id}),
  z.strictObject({kind:z.literal('taggedCount'),parent:id,from:z.number().int(),to:z.number().int()}),
]);
function source(db, p) {
  if (p.kind === 'comments') return db.collection('posts/'+p.parent+'/comments')
    .orderBy('createdAt',p.descending?'desc':'asc');
  if (p.kind !== 'posts') {
    let q = db.collection('restaurants/'+p.parent+'/'+p.kind);
    if (p.item) q=q.where('itemId','==',p.item);
    return q.orderBy('createdAt','desc');
  }
  let q=db.collection('posts');
  if (p.ids) return q.where(FieldPath.documentId(),'in',p.ids);
  if (!!p.field !== !!p.values) throw new MediaError(400,'Invalid feed filter.');
  if (p.field) q=q.where(p.field,'in',p.values);
  const dir=p.newer?'asc':'desc';
  q=q.orderBy('createdAt',dir).orderBy(FieldPath.documentId(),dir);
  if (p.cursor) {
    const [seconds,nanos,key]=p.cursor;
    const time=new Timestamp(seconds,nanos);
    q=p.newest?q.endBefore(time,key):q.startAfter(time,key);
  }
  return q;
}

const author = (row,kind) => row.get('authorRestaurantId') ? null :
  row.get(kind==='posts'?'authorUid':'uid') || (kind==='reviews'?row.id:undefined);

async function accessible(db,uid,docs,kind) {
  const peers=docs.map(d=>author(d,kind)).filter(Boolean);
  const allowed=new Set([uid,...await eligibleNotificationRecipients(db,db,uid,peers)]);
  return docs.filter(row=>{
    const actor=author(row,kind);
    return actor===null || allowed.has(actor);
  });
}

export function communityReads(db) {
  async function read(uid,input, watchThrough) {
    const p=schema.parse(input);
    await assertAccountActive(db,uid);
    if (p.kind==='personalCount') {
      if(uid!==p.parent && !(await eligibleNotificationRecipients(db,db,uid,[p.parent])).length) return {count:0};
      const q=db.collection('posts').where('authorUid','==',p.parent);
      const [all,brands]=await Promise.all([q.count().get(),q.where('authorRestaurantId','>','').count().get()]);
      return {count:Math.max(0,all.data().count-brands.data().count)};
    }
    if (p.kind==='taggedCount') {
      const r=await db.doc('restaurants/'+p.parent).get();
      if(!canManageRestaurant(r.data(),uid)) throw new MediaError(403,'Manager access required.');
      return (await db.collection('posts').where('businessRestaurantId','==',p.parent)
        .where('createdAt','>=',new Date(p.from)).where('createdAt','<',new Date(p.to)).count().get()).data();
    }
    if(p.kind==='comments'||p.kind==='commentCount') {
      const post=await db.doc('posts/'+p.parent).get();
      if(!post.exists || !(await accessible(db,uid,[post],'posts')).length) return p.kind==='commentCount'?{count:0}:{docs:[]};
      if(p.kind==='commentCount') return (await post.ref.collection('comments').count().get()).data();
    }
    const q=source(db,p);
    const docs=[];
    let next=q, scanned=0;
    // Refill holes before returning a page. Never expose skipped IDs or cursors.
    for(let round=0; round<10; round++) {
      const size=round===0?p.limit:Math.max(20,p.limit-docs.length);
      const snap=await next.limit(size).get();
      const visible=new Set(await accessible(db,uid,snap.docs,p.kind));
      for(const row of snap.docs){
        scanned++;
        if(!visible.has(row)) continue;
        const data=row.data();
        for(const k of ['createdAt','updatedAt','editedAt']){
          if(data[k] instanceof Timestamp) data[k]=[data[k].seconds,data[k].nanoseconds];
        }
        docs.push({id:row.id,data});
        if(docs.length===p.limit) {
          watchThrough?.(scanned);
          return {docs};
        }
      }
      if(snap.size<size || p.ids) {
        watchThrough?.(scanned+p.limit-docs.length);
        return {docs};
      }
      next=q.startAfter(snap.docs.at(-1));
    }
    throw new MediaError(503,'Too many hidden records. Retry later.');
  }

  // Keep shared queries live without granting clients unfiltered list access.
  // Recheck both block edges on each change and reauthorize on reconnect.
  function watch(uid,input,res) {
    const p=schema.parse(input);
    if (!p.limit) throw new MediaError(400,'Counts cannot be streamed.');
    const query=source(db,p);
    let width=0, unsubscribe;
    // Include hidden rows ahead of the visible page in the invalidation
    // window, or edits to replacement rows would be missed.
    function watchThrough(size){
      if(closed || size<=width) return;
      width=size;
      unsubscribe?.();
      unsubscribe=query.limit(width).onSnapshot(changed,close);
    }
    const stop=[];
    let closed=false, busy=false, version=0, visibility;
    function close(){
      if(closed) return;
      closed=true;
      unsubscribe?.();
      for(const cancel of stop) cancel();
      res.end();
    }
    async function changed(){
      version++;
      if(busy || closed) return;
      busy=true;
      try {
        while(!closed){
          const ticket=version;
          const result=await read(uid,p,watchThrough);
          if(ticket!==version) continue;
          if(!closed) res.write(JSON.stringify({...result,visibility})+'\n');
          break;
        }
      }catch{ close(); }
      finally{ busy=false; }
    }
    res.set({'Content-Type':'application/x-ndjson','Cache-Control':'private, no-store'});
    res.on('close',close);
    const timer=setTimeout(close,240000);
    const heartbeat=setInterval(()=>{if(!closed)res.write('\n');},20000);
    stop.push(()=>clearTimeout(timer),()=>clearInterval(heartbeat));
    try{
      watchThrough(p.limit);
      for(const ref of [db.doc('users/'+uid+'/safetyState/visibility'),
        ...(p.kind==='comments'?[db.doc('posts/'+p.parent)]:[])]){
        stop.push(ref.onSnapshot(snapshot=>{
          if(ref.id==='visibility' && ref.parent.id==='safetyState') visibility=snapshot.updateTime?.toMillis();
          changed();
        },close));
      }
    } catch(error){close();throw error;}
  }
  return {read,watch};
}
