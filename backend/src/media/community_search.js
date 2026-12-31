import {createHash} from 'node:crypto';
import {z} from 'zod';
import {eligibleNotificationRecipients} from './blocks.js';
import {assertAccountActive} from './account_closure.js';
import {communityReads} from './community_reads.js';
import {deletedContentMarker, moderationArchive} from './moderation_state.js';

export function normalizeSearch(value) {
  return value.toLowerCase().replace(/[\p{M}\p{Cf}ـ]/gu,'')
    .replace(/[أإآٱ]/g,'ا').replace(/[ىیئ]/g,'ي').replace(/ؤ/g,'و').replace(/ک/g,'ك').replace(/ة/g,'ه')
    .replace(/[٠-٩۰-۹]/g,c=>String(c.charCodeAt(0)%16))
    .replace(/['’‘ʼ]/g,'').replace(/[éèêë]/g,'e').replace(/[áàâä]/g,'a')
    .replace(/[íìîï]/g,'i').replace(/[óòôö]/g,'o').replace(/[úùûü]/g,'u')
    .replace(/ç/g,'c').replace(/ñ/g,'n').replace(/[^\p{L}\p{N}]+/gu,' ').trim();
}

const schema=z.strictObject({
  kind:z.enum(['posts','people']), query:z.string().trim().min(1).max(160),
  category:z.string().max(50).optional(), personal:z.boolean().optional(),
  after:z.string().regex(/^[a-f0-9]{64}$/).optional(), limit:z.number().int().min(1).max(24).default(12),
});

// Search needs only the feed projection. Keep publication keys, manager
// identities and arbitrary future Firestore fields out of the response.
function searchPost({id,data}) {
  const fields=['revision','createdAt','caption','category','location','restaurantId',
    'authorRestaurantId','businessRestaurantId','businessMenuItemId','businessRestaurantName'];
  if(!data.authorRestaurantId) fields.push('authorUid','authorName','authorHandle');
  const pick=(source,keys)=>Object.fromEntries(keys.filter(k=>Object.hasOwn(source,k)).map(k=>[k,source[k]]));
  return {id,data:{...pick(data,fields),media:data.media.map(item=>
    pick(item,['mediaId','mediaType','width','height','durationMs','displayOrder']))}};
}

function entry(kind,id,d) {
  if (!/^[a-zA-Z0-9_-]{1,128}$/.test(id)) return;
  const people=kind==='people';
  if (people && (!d.profileComplete || d.accountKind==='business')) return;
  if (!people && (!Array.isArray(d.media) || !d.media.length ||
      !d.media.every(item=>typeof item?.mediaId==='string'))) return;
  const fields=people ? [d.displayName,d.handle] :
    [d.caption,d.category,d.location,d.businessRestaurantName,
      ...(!d.authorRestaurantId?[d.authorName,d.authorHandle]:[])];
  return {id,text:normalizeSearch(fields.filter(x=>typeof x==='string').join(' ')),
    category:d.category, business:!!d.authorRestaurantId};
}

// Keys are independent of the viewer. Only return records authorized again at
// read time. A cursor never contains a filtered user's UID or a hidden post ID.
export function communitySearch(db,auth) {
  const sources=new Map();
  const community=communityReads(db);
  function index(kind) {
    if(sources.has(kind)) return sources.get(kind).ready;
    const rows=new Map();
    const collection=kind==='posts' ? db.collection('posts') :
      db.collection('users').where('profileComplete','==',true);
    const source={};
    source.ready=new Promise((resolve,reject)=>{
      source.stop=collection.onSnapshot(snapshot=>{
        for(const change of snapshot.docChanges()){
          const id=change.doc.id;
          const key=createHash('sha256').update(id).digest('hex');
          const row=change.type==='removed'?null:entry(kind,id,change.doc.data());
          if(row) rows.set(key,row); else rows.delete(key);
        }
        resolve(rows);
      },error=>{sources.delete(kind);reject(error);});
    });
    sources.set(kind,source);
    return source.ready;
  }

  async function visible(kind,ids,uid) {
    const refs=ids.map(id=>db.collection(kind==='people'?'users':'posts').doc(id));
    const markers=await db.getAll(...refs.flatMap(ref=>[moderationArchive(db,ref),deletedContentMarker(db,ref)]));
    const candidates=ids.filter((_,i)=>!markers[2*i].exists && !markers[2*i+1].exists);
    if (!candidates.length) return [];
    if(kind==='posts') return (await community.read(uid,{kind,ids:candidates,limit:candidates.length})).docs;
    const peers=new Set([uid,...await eligibleNotificationRecipients(db,db,uid,candidates)]);
    const allowed=candidates.filter(id=>peers.has(id));
    if(!allowed.length) return [];
    const accounts=await auth.getUsers(allowed.map(uid=>({uid})));
    const active=new Set(accounts.users.filter(u=>!u.disabled).map(u=>u.uid));
    const docs=await db.getAll(...allowed.map(id=>db.doc('users/'+id)),
      {fieldMask:['displayName','handle','profileComplete','accountKind']});
    return docs.filter(d=>active.has(d.id)&&d.exists&&entry(kind,d.id,d.data()))
      .map(d=>({id:d.id,data:{displayName:d.get('displayName')??'',handle:d.get('handle')??'',profileComplete:true}}));
  }

  return {
    close(){for(const source of sources.values())source.stop();sources.clear();},
    async read(uid,input) {
      const p=schema.parse(input);
      await assertAccountActive(db,uid);
      const text=normalizeSearch(p.query);
      if(!text) return {docs:[],after:null};
      const terms=text.split(' ');
      const matches=r=>r && (!p.personal || !r.business) && (!p.category || r.category===p.category) &&
        terms.every(term=>r.text.includes(term));
      const rows=await index(p.kind);
      const keys=[];
      for(const [key,row] of rows) if(key>(p.after??'') && matches(row))keys.push(key);
      keys.sort();
      const docs=[];
      let n=0;
      // Bound even an all-hidden page. Its cursor still advances.
      while(n<keys.length && docs.length<p.limit && n<72){
        const batch=keys.slice(n,Math.min(72,n+p.limit-docs.length));
        n+=batch.length;
        const ids=batch.map(key=>rows.get(key)?.id).filter(Boolean);
        if(!ids.length)continue;
        const results=await visible(p.kind,ids,uid);
        for(const id of ids){
          const hit=results.find(d=>d.id===id);
          if(hit && matches(entry(p.kind,id,hit.data)))docs.push(p.kind==='posts'?searchPost(hit):hit);
        }
      }
      return {docs,after:n<keys.length?keys[n-1]:null};
    },
  };
}
