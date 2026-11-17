import {z} from 'zod';
import {createHash} from 'node:crypto';
import {menuItemSchema} from './menu_schema.js';
const url=z.url().refine(v=>v.startsWith('https://'),'Use HTTPS source links.');
const record=z.object({
 id:z.string().regex(/^alex-[a-z0-9-]{3,100}$/),name:z.string().min(2).max(120),nameAr:z.string().max(120),sourceBusinessName:z.string().max(120),
 branch:z.string().min(1).max(120),category:z.string().max(80),cuisine:z.string().max(100),address:z.string().min(10).max(300),city:z.literal('Alexandria'),country:z.literal('EG'),
 latitude:z.number().min(-90).max(90).nullable(),longitude:z.number().min(-180).max(180).nullable(),description:z.string().max(1000),
 officialWebsite:url.nullable(),contactUrl:url.nullable(),sources:z.array(z.object({url,purpose:z.string().min(1).max(200),checkedAt:z.iso.date()}).strict()).min(2).max(10),
 researchedAt:z.iso.date(),operatingEvidence:z.string().max(500),popularityEvidence:z.string().max(500),menuSourceUrl:url,menuScope:z.string().max(200),
 menuSourceDate:z.string().max(10).nullable(),menuVerifiedAt:z.iso.date(),menuFreshness:z.string().max(600),menuCoverage:z.literal('partial'),
 menuItems:z.array(menuItemSchema).min(1).max(100),assetRights:z.object({logo:z.string(),cover:z.string(),redistributed:z.literal(false)}).strict(),
}).strict().superRefine((r,c)=>{
 if((r.latitude===null)!==(r.longitude===null))c.addIssue({code:'custom',message:'Coordinates must be paired.'});
 if(new Set(r.menuItems.map(i=>i.id)).size!==r.menuItems.length)c.addIssue({code:'custom',message:'Duplicate menu IDs.'});
 if(r.sources.some(s=>s.checkedAt!==r.researchedAt))c.addIssue({code:'custom',message:'Research dates must match.'});
});
export function validateRestaurantManifest(value){
 const manifest=z.object({schemaVersion:z.literal(1),project:z.literal('dishcrave-app'),researchedAt:z.iso.date(),restaurants:z.array(record).min(1).max(30)}).strict().parse(value);
 if(new Set(manifest.restaurants.map(r=>r.id)).size!==manifest.restaurants.length)throw new Error('Duplicate restaurant IDs.');
 const identities=manifest.restaurants.map(r=>normalize(r.sourceBusinessName)+':'+normalize(r.branch));
 if(new Set(identities).size!==identities.length)throw new Error('Duplicate branch identities.');
 return manifest;
}
const normalize=v=>String(v||'').normalize('NFKD').replace(/\p{M}/gu,'').toLowerCase().replace(/[^\p{L}\p{N}]/gu,'');
export function importPlan(manifest,existing){
 return manifest.restaurants.map(row=>{
  const duplicate=existing.find(d=>d.id===row.id ||
    normalize(d.name)===normalize(row.name) ||
    (normalize(d.name)===normalize(row.sourceBusinessName) && normalize(d.address)===normalize(row.address)) ||
    (d.research?.sources||[]).some(s=>row.sources.some(t=>s.url===t.url)&&normalize(d.branch)===normalize(row.branch)));
  return {id:row.id,name:row.name,action:duplicate?'preserve':'create',existingId:duplicate?.id||null,items:row.menuItems.length};
 });
}
export const manifestHash=manifest=>createHash('sha256').update(JSON.stringify(manifest)).digest('hex');
export function restaurantImportData(row,hash){
 const {menuItems,...research}=row;
 return {name:row.name,nameAr:row.nameAr,branch:row.branch,category:row.category,cuisine:row.cuisine,description:row.description,address:row.address,location:row.address,
 city:row.city,country:row.country,latitude:row.latitude,longitude:row.longitude,officialWebsite:row.officialWebsite,
 listingKind:'unclaimed',verificationStatus:'unclaimed',managerUids:[],followerCount:0,
 logoId:'',coverId:'',photoIds:[],menuIds:[],menuItems,menuVersion:1,menuSourceUrl:row.menuSourceUrl,menuVerifiedAt:row.menuVerifiedAt,
 menuCoverage:'partial',menuScope:row.menuScope,menuFreshness:row.menuFreshness,research,importHash:hash,importProvider:'alexandria-research-v1'};
}
