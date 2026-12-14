import { createHash } from 'node:crypto';
import { isDeepStrictEqual } from 'node:util';
import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { isAvailableRestaurant } from './business_identity.js';
import { menuItemSchema } from './menu_schema.js';
import { publicSchedule } from './public_discovery.js';
import { planRestaurantLocations } from './restaurant_location_evidence.js';

const url = z.url().refine(value => {
  const parsed = URL.parse(value);
  return value.startsWith('https://') && parsed && !parsed.username && !parsed.password;
}, 'Use a public HTTPS source link.');
const day = z.iso.date().refine(value => value <= new Date().toISOString().slice(0,10), 'Future research date.');
const sources = z.array(z.strictObject({ url, purpose:z.string().trim().min(1).max(200), checkedAt:day })).min(2).max(10);
const id = z.string().regex(/^alex-[a-z0-9-]{3,100}$/);
const branch = z.string().trim().min(1).max(120);
const address = z.string().trim().min(10).max(300);
const latitude = z.number().min(-90).max(90);
const longitude = z.number().min(-180).max(180);

// Keep v1 field order stable for the audit hash of the original import.
const legacy = z.strictObject({
  id, name:z.string().min(2).max(120), nameAr:z.string().max(120), sourceBusinessName:z.string().max(120),
  branch, category:z.string().max(80), cuisine:z.string().max(100), address, city:z.literal('Alexandria'), country:z.literal('EG'),
  latitude:latitude.nullable(), longitude:longitude.nullable(), description:z.string().max(1000),
  officialWebsite:url.nullable(), contactUrl:url.nullable(), sources,
  researchedAt:day, operatingEvidence:z.string().max(500), popularityEvidence:z.string().max(500), menuSourceUrl:url,
  menuScope:z.string().max(200), menuSourceDate:z.string().max(10).nullable(), menuVerifiedAt:day,
  menuFreshness:z.string().max(600), menuCoverage:z.literal('partial'),
  menuItems:z.array(menuItemSchema).min(1).max(100),
  assetRights:z.strictObject({logo:z.string(),cover:z.string(),redistributed:z.literal(false)}),
});
const evidence = { address, sourceUrl:url, checkedAt:day };
const hours = z.string().trim().min(1).max(400);
const windows = z.array(z.strictObject({start:z.string(),end:z.string()})).max(8);
const extras = {
  publicPhone:z.string().trim().regex(/^\+?[0-9(). -]{6,31}$/).refine(v=>v.replace(/\D/g,'').length>=6).optional(),
  hours:hours.optional(),
  hoursEvidence:z.strictObject({...evidence,hours}).optional(),
  openingSchedule:z.strictObject({
    ...evidence, timezone:z.literal('Africa/Cairo'), week:z.record(z.string(),windows),
    exceptions:z.record(z.iso.date(),windows).optional(),
  }).optional(),
  // Use the same strict evidence parser as the independent branch correction planner.
  locationEvidence:z.record(z.string(),z.unknown()).optional(),
};
const menu = {
  menuItems:z.array(menuItemSchema.refine(item=>item.schemaVersion===2 &&
    item.reviewStatus==='approved' && item.currency==='EGP' && !item.sourceMediaId,
  'Use approved, structured EGP menu entries without private media.')).min(1).max(100),
  menuScope:z.enum(['branch','brand']), menuSourceUrl:url, menuVerifiedAt:day,
  menuFreshness:z.string().trim().min(1).max(600),
};
const expanded = legacy.extend({...extras,...menu, menuCoverage:z.enum(['partial','complete']),
  itemSources:z.array(z.strictObject({id:z.string().min(1).max(120),url})).min(1).max(100).optional(),
});
const enrich = z.strictObject({
  id, branch, address, sources:z.array(sources.element).min(1).max(10),
  gaps:z.array(z.string().max(300)).max(30).optional(),
  changes:z.strictObject({
    ...extras,...menu,latitude,longitude,officialWebsite:url,contactUrl:url,
    nameAr:z.string().trim().min(1).max(120),description:z.string().trim().min(2).max(1000),
  }).partial(),
});
const header = { project:z.literal('dishcrave-app'), researchedAt:day };
const normalize = value => String(value||'').normalize('NFKD').replace(/\p{M}/gu,'').toLowerCase().replace(/[^\p{L}\p{N}]/gu,'');
const ensureUnique = (values, label) => {
  if(new Set(values).size !== values.length) throw new Error('Duplicate '+label+'.');
};
const names = r => [r.name,r.sourceBusinessName,r.brand,r.nameAr,r.research?.sourceBusinessName]
  .filter(value => typeof value==='string').map(value=>normalize(value.split('·')[0])).filter(Boolean);

function sameBranch(a,b) {
  if(a.id===b.id || (normalize(a.name) && normalize(a.name)===normalize(b.name))) return true;
  const branchMatches = normalize(a.branch)===normalize(b.branch);
  if((branchMatches || normalize(a.address)===normalize(b.address)) && names(a).some(n=>names(b).includes(n))) return true;
  // Exact co-location with different identities is ambiguous. Require manual review.
  if (a.latitude!=null && a.longitude!=null && a.latitude===b.latitude && a.longitude===b.longitude) return true;
  const prior = a.research?.sources;
  return branchMatches && Array.isArray(prior) && prior.some(s=>b.sources.some(t=>s?.url===t.url));
}

function verifyResearch(row, date, change) {
  const fail = reason => { throw new Error(row.id+': '+reason); };
  if(row.sources.some(source=>source.checkedAt!==date)) fail('Research dates must match.');
  const urls = row.sources.map(source=>source.url);
  ensureUnique(urls, 'source links for '+row.id);
  for(const key of ['hoursEvidence','openingSchedule','locationEvidence']) {
    const proof=change[key];
    if(proof && (proof.address!==row.address || proof.checkedAt!==date || !urls.includes(proof.sourceUrl))) {
      fail('Missing or inconsistent '+key+' provenance.');
    }
  }
  if((change.hours!=null || change.hoursEvidence!=null) &&
      (!change.hours || change.hoursEvidence?.hours!==change.hours)) fail('Hours evidence mismatch.');
  if(change.openingSchedule && !publicSchedule({...change,address:row.address})) fail('Invalid opening schedule.');
  if(change.latitude!=null || change.longitude!=null || change.locationEvidence) {
    if(!change.locationEvidence || Object.hasOwn(change.locationEvidence,'restaurantId')) fail('Expected branch-specific location evidence.');
    const [verified]=planRestaurantLocations([{id:row.id,address:row.address,city:'Alexandria'}],
      [{...change.locationEvidence,restaurantId:row.id}]);
    if(change.latitude!==verified.after.latitude || change.longitude!==verified.after.longitude) fail('Coordinates mismatch.');
  }
  if(Object.keys(menu).some(key=>Object.hasOwn(change,key))) {
    if(!change.menuItems || !change.menuScope || !change.menuFreshness || change.menuVerifiedAt!==date ||
        !urls.includes(change.menuSourceUrl)) fail('Menu provenance mismatch.');
    ensureUnique(change.menuItems.map(item=>item.id),'menu IDs');
    ensureUnique(change.menuItems.map(item=>normalize(item.name)),'menu names');
  }
}

export function validateRestaurantManifest(value) {
  const schema = value?.schemaVersion===2 ? expanded : legacy;
  const manifest=z.strictObject({schemaVersion:z.union([z.literal(1),z.literal(2)]),...header,
    restaurants:z.array(schema).min(1).max(30)}).parse(value);
  const rows=manifest.restaurants;
  ensureUnique(rows.map(r=>r.id),'restaurant IDs');
  for(const [index,row] of rows.entries()) {
    if(rows.slice(0,index).some(previous=>sameBranch(previous,row))) throw new Error('Duplicate branch identities.');
    if(row.researchedAt!==manifest.researchedAt || row.sources.some(s=>s.checkedAt!==row.researchedAt)) {
      throw new Error('Research dates must match.');
    }
    ensureUnique(row.menuItems.map(i=>i.id),'menu IDs');
    if (row.itemSources) {
      ensureUnique(row.itemSources.map(item=>item.id),'item source IDs');
      for (const entry of row.itemSources) {
        if (!row.menuItems.some(item=>item.id===entry.id) || !row.sources.some(source=>source.url===entry.url)) {
          throw new Error('Unknown dish or unreviewed item source.');
        }
      }
    }
    if(manifest.schemaVersion===2) verifyResearch(row,manifest.researchedAt,row);
    else if(row.latitude!==null || row.longitude!==null) throw new Error('Coordinates require v2 location evidence.');
  }
  return manifest;
}

export function validateEnrichmentManifest(value) {
  const manifest=z.strictObject({schemaVersion:z.literal(2),...header,enrichments:z.array(enrich).min(1).max(100)}).parse(value);
  ensureUnique(manifest.enrichments.map(r=>r.id),'restaurant IDs');
  for (const row of manifest.enrichments) verifyResearch(row,manifest.researchedAt,row.changes);
  return manifest;
}

export function importPlan(manifest,existing) {
  return manifest.restaurants.map(row=>{
    const duplicate=existing.find(d=>sameBranch(d,row));
    return {id:row.id,name:row.name,action:duplicate?'preserve':'create',existingId:duplicate?.id||null,items:row.menuItems.length};
  });
}
export const manifestHash=manifest=>createHash('sha256').update(JSON.stringify(manifest)).digest('hex');

export function restaurantImportData(row,hash,version=1) {
  const {menuItems,...research}=row;
  return {name:row.name,nameAr:row.nameAr,branch:row.branch,category:row.category,cuisine:row.cuisine,
    description:row.description,address:row.address,location:row.address,city:row.city,country:row.country,
    latitude:row.latitude,longitude:row.longitude,officialWebsite:row.officialWebsite,
    ...Object.fromEntries(Object.keys(extras).filter(k=>row[k]!==undefined).map(k=>[k,row[k]])),
    listingKind:'unclaimed',verificationStatus:'unclaimed',managerUids:[],followerCount:0,
    customerRating:{count:0,average:null,distribution:[0,0,0,0,0]},
    logoId:'',coverId:'',photoIds:[],menuIds:[],menuItems,menuVersion:1,menuSourceUrl:row.menuSourceUrl,menuVerifiedAt:row.menuVerifiedAt,
    ...(row.itemSources ? {menuItemEvidence:row.itemSources.map(({id,url})=>({
      id,menuSourceUrl:url,menuVerifiedAt:row.menuVerifiedAt,menuScope:row.menuScope,
    }))} : {}),
    menuCoverage:row.menuCoverage,menuScope:row.menuScope,menuFreshness:row.menuFreshness,research,importHash:hash,
    importProvider:'alexandria-research-v'+version};
}

// Partial menu evidence covers only the supplied entries. Do not refresh the
// whole menu date or relabel an old brand-level excerpt as branch-specific.
function mergeMenu(current, changes, conflicts) {
  if (current.menuUpdatedBy || current.lastMenuRequest || current.menuCoverage==='complete' ||
      !Array.isArray(current.menuItems) || !Number.isSafeInteger(current.menuVersion)) {
    conflicts.push('menu:managed-or-unknown');
    return null;
  }
  const items=[...current.menuItems];
  const added=[], priced=[];
  for(const item of changes.menuItems) {
    const index=items.findIndex(previous=>previous.id===item.id);
    if(index===-1) {
      if(items.some(previous=>normalize(previous.name)===normalize(item.name))) {
        conflicts.push('duplicate-item:'+item.id);
      } else {
        items.push(item);
        added.push(item.id);
      }
      continue;
    }
    const previous=items[index];
    // A price correction must not replace a dish, its options or its identity.
    if(previous.name!==item.name || previous.currency!==item.currency || previous.reviewStatus!=='approved' ||
        previous.category!==item.category ||
        !isDeepStrictEqual(previous.variants??[],item.variants??[]) ||
        !isDeepStrictEqual(previous.modifiers??[],item.modifiers??[]) ||
        (item.description!=null && item.description!==previous.description)) {
      conflicts.push('item-identity:'+item.id);
    } else if(previous.priceCents==null && item.priceCents!=null) {
      items[index]={...previous,priceCents:item.priceCents};
      priced.push(item.id);
    } else if(item.priceCents!=null && item.priceCents!==previous.priceCents) {
      conflicts.push('price:'+item.id);
    }
  }
  if(items.length>100 || new Set(items.map(item=>item.id)).size!==items.length) conflicts.push('menu:capacity-or-duplicate');
  if(!added.length && !priced.length) return null;
  if(current.menuScope==='branch' && changes.menuScope!=='branch') conflicts.push('menu:scope');
  return {items,added,priced};
}

export function planEnrichment(manifest, existing) {
  const catalog=new Map(existing.map(record=>[record.id,record]));
  if(catalog.size!==existing.length) throw new Error('Duplicate canonical IDs.');
  return manifest.enrichments.map(({id,branch,address,changes})=>{
    const current=catalog.get(id);
    const review=(...conflicts)=>({id,action:'review',conflicts});
    if(!current) return review('missing');
    if(current.address!==address || current.branch!==branch || current.city!=='Alexandria' ||
        current.country!=='EG') return review('branch');
    if(!isAvailableRestaurant(current) || current.verificationStatus!=='unclaimed' ||
        current.listingKind!=='unclaimed' || current.ownerUid!=null || !Array.isArray(current.managerUids) ||
        current.managerUids.length!==0 || current.managementReviewRequired ||
        !['alexandria-research-v1','alexandria-research-v2'].includes(current.importProvider)) {
      return review('management-or-origin');
    }
    const patch={}, conflicts=[];
    for(const [field,value] of Object.entries(changes)) {
      if(Object.hasOwn(menu,field) || isDeepStrictEqual(current[field],value)) continue;
      if(current[field]!=null && current[field]!=='') conflicts.push(field);
      else patch[field]=value;
    }
    if(changes.openingSchedule && current.hours && !changes.hours && !current.openingSchedule) {
      conflicts.push('confirm-existing-hours');
    }
    if(changes.locationEvidence && existing.some(other=>other.id!==id &&
        other.latitude===changes.latitude && other.longitude===changes.longitude)) conflicts.push('pin-already-used');
    const edit=changes.menuItems && mergeMenu(current, changes, conflicts);
    if(conflicts.length) return review(...conflicts);
    if(edit) {
      const ids=new Set([...edit.added,...edit.priced]);
      const {menuSourceUrl,menuVerifiedAt,menuScope}=changes;
      patch.menuItemEvidence=[
        ...(current.menuItemEvidence??[]).filter(record=>!ids.has(record.id)),
        ...Array.from(ids,id=>({id,menuSourceUrl,menuVerifiedAt,menuScope})),
      ];
      patch.menuItems=edit.items;
      patch.menuVersion=current.menuVersion+1;
    }
    if(!Object.keys(patch).length) return {id,action:'preserve'};
    return {id,action:'enrich',patch,...(edit?{added:edit.added,priced:edit.priced}:{})};
  });
}

export function reviewImport(manifest, existing) {
  const hash=manifestHash(manifest);
  const entries=manifest.enrichments?planEnrichment(manifest,existing):importPlan(manifest,existing);
  // Keep existing restaurant data out of plan output, including hidden menu fields.
  const plan=entries.map(({patch,...item})=>patch?{...item,fields:Object.keys(patch)}:item);
  const ids=new Set(entries.filter(item=>item.action==='enrich').map(item=>item.id));
  const versions=existing.filter(row=>ids.has(row.id)).map(row=>[row.id,row.version]).sort();
  const planHash=manifestHash({hash,plan,versions});
  return { hash, plan, planHash, entries };
}

export function canonicalRows(snapshot) {
  return snapshot.docs.map(doc=>({...doc.data(),id:doc.id,
    version:doc.updateTime.seconds+':'+doc.updateTime.nanoseconds}));
}

// Called only after the live CLI has verified project, admin, backup and plan.
// Tests supply an isolated transaction fixture with no Admin connection.
export async function applyImport(db,manifest,approvedPlanHash,operatorUid) {
  const hash=manifestHash(manifest);
  return db.runTransaction(async tx=>{
    const audit=db.doc('restaurantImportAudit/'+hash);
    if((await tx.get(audit)).exists) return {alreadyApplied:true,created:0,enriched:0};
    const snapshot=await tx.get(db.collection('restaurants'));
    const {entries,plan,planHash}=reviewImport(manifest,canonicalRows(snapshot));
    if(!operatorUid || approvedPlanHash!==planHash) throw new Error('Stale or missing approval. Review a fresh live dry run.');
    const now=FieldValue.serverTimestamp();
    let created=0,enriched=0;
    for(const entry of entries) {
      const ref=db.doc('restaurants/'+entry.id);
      if(entry.action==='create') {
        const row=manifest.restaurants.find(r=>r.id===entry.id);
        tx.create(ref,{...restaurantImportData(row,hash,manifest.schemaVersion),createdAt:now,updatedAt:now});
        created++;
      }
      if(entry.action==='enrich') {
        const proposal=manifest.enrichments.find(r=>r.id===entry.id);
        // Preserve provenance of the original research and each individual
        // new price/source without attaching private notes to public documents.
        tx.create(audit.collection('evidence').doc(entry.id),proposal);
        tx.update(ref,{...entry.patch,updatedAt:now});
        enriched++;
      }
    }
    const preserved=plan.length-created-enriched;
    if(created+enriched>0) tx.create(audit,{hash,planHash,operatorUid,created,enriched,preserved,plan,createdAt:now});
    return {created,enriched,preserved};
  });
}
