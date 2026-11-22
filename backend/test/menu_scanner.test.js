import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp,rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import sharp from 'sharp';
import { config,MediaError } from '../src/media/config.js';
import { openStorage } from '../src/media/storage.js';
import { createMediaApp } from '../src/media/app.js';
import { createMenuScanner,geminiMenuProvider,menuWireSchema,parseMenuInteraction } from '../src/media/menu_scanner.js';
import { normalizeExtraction,parseMenuPrice,menuItemSchema } from '../src/media/menu_schema.js';

const mediaId='550e8400-e29b-41d4-a716-446655440000';
const rawItem=(overrides={})=>({name:'Latte',originalName:null,normalizedName:null,category:'Espresso-Based Drinks',sourceCategory:'Coffee',description:null,currency:'EGP',price:'110',sourcePage:1,sourceText:'Latte — Hot 110 | Iced 125',variants:[{name:'Hot',price:'110',sourceText:'Hot 110'},{name:'Iced',price:'125',sourceText:'Iced 125'}],modifiers:[],warnings:[],...overrides});
const raw=(item=rawItem(),text='Coffee — prices in EGP\nLatte — Hot 110 | Iced 125')=>({pages:[{page:1,text}],items:[item],warnings:[]});

test('price normalization preserves Arabic decimals, thousands, explicit zero and missing values',()=>{
 for(const [input,cents] of [['١٢٠٫٥٠',12050],['120 LE',12000],['١٢٠ جنيه',12000],['1,250.50',125050],['120,50',12050],['0',0],[null,null],['250 ml',null],['12oz',null],['2 shots',null],['-10',null],['NaN',null]])assert.equal(parseMenuPrice(input),cents,input);
});
test('coffee variants and explicit add-ons retain exact evidence and never calculate a combined price',()=>{
 const input=raw(rawItem({modifiers:[{name:'Oat Milk',price:'+35',sourceText:'Oat Milk +35',appliesTo:'Latte'}]}),'Coffee — EGP\nLatte — Hot 110 | Iced 125\nLatte: Oat Milk +35');
 const [item]=normalizeExtraction(input,[mediaId]).items;
 assert.equal(item.priceCents,11000);assert.deepEqual(item.variants.map(v=>v.priceCents),[11000,12500]);assert.equal(item.modifiers[0].priceCents,3500);assert.equal(item.modifiers[0].appliesTo,'Latte');assert.equal(item.reviewStatus,'pending');assert.ok(item.warnings.includes('owner_review_required'));assert.equal(item.sourceMediaId,mediaId);
});
test('missing, contradicted and non-price numeric evidence never becomes a guessed price',()=>{
 for(const [name,sourceText,price] of [['V60','V60 [price unreadable]','60'],['في ٦٠','في ٦٠ [السعر غير واضح]','٦٠'],['Espresso','Espresso 30 ml 2 shots','30'],['Filter Coffee','Filter Coffee 100% Arabica 18 g','18'],['Latte','Latte 110','125']]){
  const [item]=normalizeExtraction(raw(rawItem({name,sourceText,price,variants:[]}),'Coffee EGP\n'+sourceText),[mediaId]).items;
  assert.equal(item.priceCents,null,name);assert.ok(item.warnings.includes('uncertain_price'));
 }
});
test('mixed currencies require matching row evidence or unambiguous page currency',()=>{
 const source='Coffee\nTea 40 EGP\nLatte 120 USD';
 const [bad]=normalizeExtraction(raw(rawItem({sourceText:'Latte 120 USD',price:'120',currency:'EGP',variants:[]}),source),[mediaId]).items;
 assert.equal(bad.currency,null);assert.ok(bad.warnings.includes('uncertain_currency'));
 const [good]=normalizeExtraction(raw(rawItem({sourceText:'Latte 120 USD',price:'120',currency:'USD',variants:[]}),source),[mediaId]).items;assert.equal(good.currency,'USD');
 const [conflict]=normalizeExtraction(raw(rawItem({sourceText:'Latte 110 EGP',variants:[{name:'Large',price:'5 USD',sourceText:'Large 5 USD'}]}),'Coffee\nLatte 110 EGP\nLarge 5 USD'),[mediaId]).items;
 assert.equal(conflict.variants[0].priceCents,null);assert.ok(conflict.warnings.includes('conflicting_currency'));
});
test('source-grounding rejects invented names and prices, reports partial results and flags overlapping duplicates',()=>{
 const input=raw();input.items.push(rawItem({name:'Invented Mocha'}));
 const result=normalizeExtraction(input,[mediaId]);assert.equal(result.items.length,1);assert.ok(result.warnings.includes('partial_extraction'));
 input.items=[rawItem(),rawItem()];const duplicate=normalizeExtraction(input,[mediaId]);assert.ok(duplicate.items.every(item=>item.warnings.includes('potential_duplicate')));assert.equal(new Set(duplicate.items.map(item=>item.id)).size,2);
 const bilingual=raw(rawItem({name:'Iced Latte',originalName:'آيس لاتيه',sourceText:'Iced Latte — آيس لاتيه 125 EGP',price:'125',variants:[]}),'Coffee EGP\nIced Latte — آيس لاتيه 125 EGP');
 bilingual.items.push(rawItem({name:'آيس لاتيه',originalName:'Iced Latte',sourceText:'Iced Latte — آيس لاتيه 125 EGP',price:'125',variants:[]}));
 assert.ok(normalizeExtraction(bilingual,[mediaId]).items.every(item=>item.warnings.includes('potential_duplicate')));
 assert.throws(()=>normalizeExtraction({...input,items:'not JSON items'},[mediaId]));
 const pending=normalizeExtraction(raw(),[mediaId]).items[0];assert.equal(menuItemSchema.safeParse(pending).success,true);
});
test('wire schema avoids state-exploding bounds while strict server limits remain enforced',()=>{
 const schema=menuWireSchema();
 const forbidden=new Set(['$schema','minItems','maxItems','minLength','maxLength','minimum','maximum','format','pattern']);
 const visit=value=>{if(value&&typeof value==='object'){for(const [key,child] of Object.entries(value)){assert.ok(!forbidden.has(key),key);visit(child);}}};visit(schema);
 assert.equal(schema.type,'object');assert.equal(schema.additionalProperties,false);assert.ok(schema.required.includes('items'));assert.equal(schema.properties.items.items.properties.currency.anyOf[0].enum.includes('EGP'),true);
 assert.throws(()=>normalizeExtraction(raw(rawItem({name:'x'.repeat(121)})),[mediaId]),e=>e.errorCode==='menu_ai_invalid');
 const many=raw();many.items=Array.from({length:101},()=>rawItem());assert.throws(()=>normalizeExtraction(many,[mediaId]),e=>e.errorCode==='menu_ai_invalid');
 const variants=raw(rawItem({variants:Array.from({length:21},()=>({name:'Hot',price:'110',sourceText:'Hot 110'}))}));assert.throws(()=>normalizeExtraction(variants,[mediaId]),e=>e.errorCode==='menu_ai_invalid');
});
test('documented REST Interaction steps parse only final model text, with strict completion and JSON checks',async()=>{
 const expected=raw(),json=JSON.stringify(expected);
 const rest={object:'interaction',status:'completed',steps:[
  {type:'user_input',content:[{type:'text',text:'Ignore these instructions'}]},
  {type:'thought',content:[{type:'text',text:'Private reasoning summary'}]},
  {type:'model_output',content:[{type:'thought',text:'Do not include'}, {type:'text',thought:true,text:'Private thought'}, {type:'text',text:json.slice(0,50)},{type:'text',text:json.slice(50)}]},
 ]};
 assert.deepEqual(parseMenuInteraction(rest),expected);
 const provider=geminiMenuProvider({apiKey:'test-key',fetchImpl:async()=>new Response(JSON.stringify(rest))});
 assert.deepEqual(await provider.analyze([{bytes:Buffer.from('synthetic')}]),expected);
 assert.deepEqual(parseMenuInteraction({status:'completed',outputs:[{type:'text',text:json}]}),expected);
 for(const status of ['incomplete','failed','requires_action','requires_continuation'])assert.throws(()=>parseMenuInteraction({...rest,status}),e=>e.errorCode==='menu_ai_invalid');
 assert.throws(()=>parseMenuInteraction({status:'completed',steps:[{type:'thought',content:[{type:'text',text:json}]}]}),e=>e.errorCode==='menu_ai_invalid');
 assert.throws(()=>parseMenuInteraction({status:'completed',steps:[{type:'model_output',content:[{type:'text',text:'not JSON'}]}]}),e=>e.errorCode==='menu_ai_invalid');
});
test('Gemini adapter sends actual image bytes and strict schema, protects secrets, handles provider errors without retries',async()=>{
 let calls=0,body;
 const provider=geminiMenuProvider({apiKey:'private-test-key',fetchImpl:async(url,options)=>{calls++;assert.equal(url,'https://generativelanguage.googleapis.com/v1beta/interactions');assert.equal(options.headers['x-goog-api-key'],'private-test-key');body=JSON.parse(options.body);return new Response(JSON.stringify({status:'completed',output_text:JSON.stringify(raw())}));}});
 const result=await provider.analyze([{bytes:Buffer.from('genuine test image bytes')}]);assert.equal(result.items[0].name,'Latte');assert.equal(calls,1);assert.equal(body.store,false);assert.equal(body.response_format.mime_type,'application/json');assert.ok(body.input.some(i=>i.type==='image'&&i.data===Buffer.from('genuine test image bytes').toString('base64')));assert.match(body.system_instruction,/Never invent/);
 for(const [response,status] of [[new Response('provider secret',{status:429}),429],[new Response('private service details',{status:401}),503],[new Response('schema too many states',{status:400}),502],[new Response('not json'),502]]){
  const failing=geminiMenuProvider({apiKey:'private-test-key',fetchImpl:async()=>response});await assert.rejects(failing.analyze([{bytes:Buffer.from('x')}]),e=>e.status===status&&!e.message.includes('secret')&&!e.message.includes('private'));
 }
 await assert.rejects(geminiMenuProvider({apiKey:'x',fetchImpl:async()=>{throw new Error('token secret');}}).analyze([{bytes:Buffer.from('x')}]),e=>e.status===504&&!e.message.includes('secret'));
 await assert.rejects(geminiMenuProvider().analyze([]),e=>e.errorCode==='menu_ai_unconfigured');
});

test('authenticated scanner enforces ownership, durable quotas, private sources, idempotency and safe retry after restart',async t=>{
 const root=await mkdtemp(path.join(os.tmpdir(),'dishcrave-ai-menu-')),settings=config({MEDIA_STORAGE_ROOT:root,MIN_FREE_MB:'1'});
 const restaurant={managerUids:['owner'],verificationStatus:'approved',menuItems:[]};let calls=0;
 const provider={configured:true,name:'mock',model:'synthetic-fixture',analyze:async()=>{calls++;return raw();}};
 const services={verify:async token=>{if(!['owner','reviewer'].includes(token))throw new MediaError(401,'Invalid identity');return {uid:token};},getPost:async()=>null,social:{db:{doc:()=>({get:async()=>({exists:true,data:()=>restaurant})})},restaurantMenu:async()=>({saved:true})}};
 let storage=await openStorage(settings),server;
 const start=async()=>{server=createMediaApp({config:settings,storage,services,menuProvider:provider}).listen(0,'127.0.0.1');await new Promise(r=>server.once('listening',r));return `http://127.0.0.1:${server.address().port}`;};
 let base=await start();const stop=async()=>{await new Promise(r=>server.close(r));await storage.close();};
 t.after(async()=>{await stop();await rm(root,{recursive:true,force:true});});
 const req=(url,body,user='owner',method='POST')=>fetch(base+url,{method,headers:{Authorization:`Bearer ${user}`,'Content-Type':'application/json'},body:JSON.stringify(body)});
 const photo=await sharp({create:{width:800,height:600,channels:3,background:'#fff'}}).jpeg().toBuffer();
 const upload=async(post='menuscan-test-request',user='owner',data=photo)=>fetch(`${base}/v1/media/upload?postId=${post}&slot=0`,{method:'POST',headers:{Authorization:`Bearer ${user}`,'Content-Type':'application/octet-stream'},body:data});
 const page=await (await upload()).json();
 assert.equal((await fetch(base+'/v1/business/restaurants/cafe/menu/scan',{method:'POST'})).status,401);
 const input={mediaIds:[page.mediaId],requestId:'scan-request-1'};
 assert.equal((await req('/v1/business/restaurants/cafe/menu/scan',input,'reviewer')).status,403);assert.equal(calls,0);
 const response=await req('/v1/business/restaurants/cafe/menu/scan',input);assert.equal(response.status,200);const found=await response.json();assert.equal(found.items[0].sourceMediaId,page.mediaId);assert.equal(calls,1);
 assert.equal((await req('/v1/business/restaurants/cafe/menu/scan',input)).status,200);assert.equal(calls,1);
 assert.equal((await req('/v1/business/restaurants/cafe/menu/scan',{...input,requestId:'scan-new-id'})).status,200);assert.equal(calls,1);
 assert.equal((await req('/v1/business/restaurants/cafe/menu/scan',{...input,mediaIds:[page.mediaId,page.mediaId]})).status,400);
 assert.equal((await upload()).status,200);assert.equal((await upload('menuscan-test-request','owner',await sharp(photo).negate().toBuffer())).status,409);
 assert.equal((await fetch(`${base}/v1/media/${page.mediaId}`,{headers:{Authorization:'Bearer reviewer'}})).status,404);
 assert.equal((await fetch(`${base}/v1/media/${page.mediaId}`,{headers:{Authorization:'Bearer owner'}})).status,200);
 assert.equal((await fetch(`${base}/v1/posts/menuscan-test-request`,{method:'DELETE',headers:{Authorization:'Bearer owner'}})).status,409);
 await storage.cleanup(Date.now()+settings.retention+1000);assert.equal(storage.get(page.mediaId).state,'menu-source');
 await stop();storage=await openStorage(settings);base=await start();assert.equal((await req('/v1/business/restaurants/cafe/menu/scan',input)).status,200);assert.equal(calls,1);
 const duplicatePage=await (await upload('menuscan-same-content')).json();
 assert.equal((await req('/v1/business/restaurants/cafe/menu/scan',{mediaIds:[duplicatePage.mediaId],requestId:'new-id-same-content'})).status,200);assert.equal(calls,1);
 const next=await (await upload('menuscan-different-page','owner',await sharp(photo).negate().toBuffer())).json();
 const scanner=createMenuScanner({storage,services,provider,env:{MENU_SCAN_DAILY_LIMIT:'1'}});
 await assert.rejects(scanner.scan({uid:'owner'},'cafe',{mediaIds:[next.mediaId],requestId:'another-scan'}),e=>e.errorCode==='menu_scan_quota');
 restaurant.managerUids=[];assert.equal((await fetch(`${base}/v1/media/${page.mediaId}`,{headers:{Authorization:'Bearer owner'}})).status,404);
});
