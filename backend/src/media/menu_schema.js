import { createHash } from 'node:crypto';
import { z } from 'zod';
import { MediaError } from './config.js';

const text = max => z.string().trim().max(max);
export const menuCurrency = z.enum(['EGP','USD','EUR','GBP','SAR','AED']);
const cents = z.number().int().min(0).max(100000000).nullable();
const option = z.object({name:text(120).min(1),priceCents:cents,sourceText:text(2000).optional(),appliesTo:text(200).nullable().optional()}).strict();
export const menuItemSchema = z.object({
  id:z.string().regex(/^[A-Za-z0-9_-]{1,128}$/),name:text(120).min(1),category:text(80).default(''),
  priceCents:cents,currency:menuCurrency,schemaVersion:z.literal(2).optional(),
  originalName:text(120).nullable().optional(),normalizedName:text(120).nullable().optional(),
  sourceCategory:text(80).nullable().optional(),description:text(1000).nullable().optional(),
  variants:z.array(option).max(20).optional(),modifiers:z.array(option).max(20).optional(),
  sourcePage:z.number().int().min(1).max(6).optional(),sourceMediaId:z.string().uuid().optional(),
  sourceText:text(4000).optional(),warnings:z.array(text(80)).max(20).optional(),
  reviewStatus:z.enum(['pending','approved']).optional(),
}).strict().superRefine((item,ctx)=>{
 if(item.schemaVersion!==2&&(item.priceCents===null||item.currency!=='EGP'))ctx.addIssue({code:'custom',message:'Use the structured menu schema for missing prices or additional currencies.'});
});

const rawOption=z.object({name:text(120).min(1),price:text(80).nullable(),sourceText:text(2000),appliesTo:text(200).nullable().optional()}).strict();
const rawItem=z.object({name:text(120).min(1),originalName:text(120).nullable(),normalizedName:text(120).nullable(),category:text(80),sourceCategory:text(80).nullable(),description:text(1000).nullable(),currency:menuCurrency.nullable(),price:text(80).nullable(),sourcePage:z.number().int().min(1).max(6),sourceText:text(4000).min(1),variants:z.array(rawOption).max(20),modifiers:z.array(rawOption).max(20),warnings:z.array(text(80)).max(10)}).strict();
export const extractionSchema=z.object({pages:z.array(z.object({page:z.number().int().min(1).max(6),text:text(40000)}).strict()).max(6),items:z.array(rawItem).max(100),warnings:z.array(text(80)).max(20)}).strict();

export function menuDigits(value){
 return String(value).replace(/[٠-٩۰-۹]/g,c=>String('٠١٢٣٤٥٦٧٨٩'.indexOf(c)>=0?'٠١٢٣٤٥٦٧٨٩'.indexOf(c):'۰۱۲۳۴۵۶۷۸۹'.indexOf(c))).replace(/٫/g,'.').replace(/٬/g,',').replace(/[\u200e\u200f]/g,'');
}
export function parseMenuPrice(value){
 if(value===null)return null;
 let s=menuDigits(value).trim().replace(/(?:EGP|L\.?E\.?|USD|EUR|GBP|SAR|AED|ج\.?\s?م\.?|جنيه|ريال|درهم|\$|€|£)/gi,'').trim().replace(/^\+\s*/, '');
 if(/^\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?$/.test(s))s=s.replaceAll(',','');
 else if(/^\d+,\d{1,2}$/.test(s))s=s.replace(',','.');
 if(!/^\d{1,7}(?:\.\d{1,2})?$/.test(s))return null;
 const [whole,fraction='']=s.split('.');const n=Number(whole)*100+Number(fraction.padEnd(2,'0'));
 return Number.isSafeInteger(n)&&n<=100000000?n:null;
}
const normalized=s=>menuDigits(s).normalize('NFKC').toLowerCase().replace(/\s+/g,' ').trim();
function contains(haystack,needle){return !!needle&&normalized(haystack).includes(normalized(needle));}
function priceInEvidence(price,evidence,name){
 if(price===null)return true;
 // Product identifiers such as V60, في ٦٠ and 7Up are names, not prices.
 const source=normalized(evidence).replaceAll(normalized(name),' ');
 const tokens=source.match(/(?<![\p{L}\p{N}])[+]?\d[\d,.]*(?:\s*(?:ml|oz|g|kg|%|shots?|مل|جم|جرام|شوت))?/giu)||[];
 return tokens.some(token=>!/(?:ml|oz|g|kg|%|shots?|مل|جم|جرام|شوت)/i.test(token)&&parseMenuPrice(token)===price);
}
const currencyEvidence={EGP:/(?:\bEGP\b|\bL\.?E\.?\b|ج\.?\s?م\.?|جنيه)/i,USD:/(?:\bUSD\b|\$)/i,EUR:/(?:\bEUR\b|€)/i,GBP:/(?:\bGBP\b|£)/i,SAR:/(?:\bSAR\b|ريال)/i,AED:/(?:\bAED\b|درهم)/i};

/** Evidence is a consistency check against the same vision model's transcript,
 * not an independent OCR accuracy score. Every result remains pending review. */
export function normalizeExtraction(input,mediaIds){
 const parsed=extractionSchema.safeParse(input);
 if(!parsed.success)throw new MediaError(502,'The scanner returned an invalid result. Retry or enter items manually.','menu_ai_invalid');
 const raw=parsed.data, pages=new Map();
 for(const p of raw.pages){if(p.page>mediaIds.length||pages.has(p.page))throw new MediaError(502,'The scanner returned inconsistent source pages.','menu_ai_invalid');pages.set(p.page,p.text);}
 const items=[], seen=new Map(),evidenceSeen=new Map();
 for(const row of raw.items){
  const transcript=pages.get(row.sourcePage);
  if(!transcript||!contains(transcript,row.sourceText)||!contains(row.sourceText,row.name))continue;
  const warnings=new Set(['owner_review_required']);
  let priceCents=parseMenuPrice(row.price);
  if(row.price!==null&&(priceCents===null||!priceInEvidence(priceCents,row.sourceText,row.name))){priceCents=null;warnings.add('uncertain_price');}
  if(priceCents===null)warnings.add('missing_price');
  let currency=row.currency;
  if(currency){
   const currencies=Object.keys(currencyEvidence).filter(c=>currencyEvidence[c].test(transcript));
   if(!currencyEvidence[currency].test(row.sourceText)&&(currencies.length!==1||currencies[0]!==currency)){currency=null;warnings.add('uncertain_currency');}
  }else warnings.add('uncertain_currency');
  const convertOption=o=>{
   if(!contains(transcript,o.sourceText)||!contains(o.sourceText,o.name)){warnings.add('conflicting_variants');return null;}
   let value=parseMenuPrice(o.price);
   if(o.price!==null&&(value===null||!priceInEvidence(value,o.sourceText,o.name))){value=null;warnings.add('uncertain_price');}
   const optionCurrencies=Object.keys(currencyEvidence).filter(c=>currencyEvidence[c].test(o.sourceText));
   if(optionCurrencies.some(c=>c!==currency)){value=null;warnings.add('conflicting_currency');}
   if(value===null)warnings.add('missing_price');
   return {name:o.name,priceCents:value,sourceText:o.sourceText,...(o.appliesTo&&contains(transcript,o.appliesTo)?{appliesTo:o.appliesTo}:{})};
  };
  const variants=row.variants.map(convertOption).filter(Boolean),modifiers=row.modifiers.map(convertOption).filter(Boolean);
  const signature=normalized(row.name),alias=row.originalName&&contains(row.sourceText,row.originalName)?normalized(row.originalName):null;
  const evidenceKey=`${row.sourcePage}:${normalized(row.sourceText)}:${priceCents}:${currency}`;
  const previous=seen.get(signature)??(alias?seen.get(alias):undefined)??evidenceSeen.get(evidenceKey);
  if(previous!==undefined){warnings.add('potential_duplicate');if(!items[previous].warnings.includes('potential_duplicate'))items[previous].warnings.push('potential_duplicate');}
  else {seen.set(signature,items.length);if(alias)seen.set(alias,items.length);evidenceSeen.set(evidenceKey,items.length);}
  if(!row.sourceCategory)warnings.add('unrecognized_section');
  for(const w of row.warnings)warnings.add(w);
  items.push({id:createHash('sha256').update(`${mediaIds[row.sourcePage-1]}:${signature}:${items.length}`).digest('hex').slice(0,32),schemaVersion:2,
   name:row.name,originalName:row.originalName&&contains(row.sourceText,row.originalName)?row.originalName:null,
   normalizedName:signature,category:row.category,sourceCategory:row.sourceCategory&&contains(transcript,row.sourceCategory)?row.sourceCategory:null,
   description:row.description&&contains(row.sourceText,row.description)?row.description:null,priceCents,currency,variants,modifiers,
   sourcePage:row.sourcePage,sourceMediaId:mediaIds[row.sourcePage-1],sourceText:row.sourceText,
   reviewStatus:'pending',warnings:[...warnings].slice(0,20)});
 }
 return {items,warnings:[...new Set([...raw.warnings,...(items.length<raw.items.length?['partial_extraction']:[])])]};
}
