import fs from 'node:fs';
import { TRANSLATIONS } from '../../website/scripts/i18n.js';
const root = new URL('../../website/', import.meta.url);
const source = fs.readFileSync(new URL('index.html', root), 'utf8');
const ar = TRANSLATIONS.ar;
const escape = s => String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
let localized = source.replace('<html lang="en" dir="ltr">','<html lang="ar" dir="rtl">')
  .replace(/<title>[^<]*<\/title>/,`<title>${escape(ar.pageTitle)}</title>`)
  .replace(/<meta name="description" content="[^"]*">/,`<meta name="description" content="${escape(ar.metaDesc)}">`)
  .replace('rel="canonical" href="https://dishcrave.online/"','rel="canonical" href="https://dishcrave.online/ar/"')
  .replace('property="og:url" content="https://dishcrave.online/"','property="og:url" content="https://dishcrave.online/ar/"')
  .replace('property="og:locale" content="en_US"','property="og:locale" content="ar_EG"')
  .replace('property="og:locale:alternate" content="ar_EG"','property="og:locale:alternate" content="en_US"')
  .replace('href="/assets/fonts/plus-jakarta-sans-latin-v12.woff2" as="font"', 'href="/assets/fonts/cairo-arabic-v31.woff2" as="font"')
  .replaceAll('href="/privacy/?lang=en"', 'href="/privacy/?lang=ar"')
  .replace(/(property="og:title"|name="twitter:title") content="[^"]*"/g,(_,key)=>`${key} content="${escape(ar.pageTitle)}"`)
  .replace(/(property="og:description"|name="twitter:description") content="[^"]*"/g,(_,key)=>`${key} content="${escape(ar.metaDesc)}"`)
  .replace(/(property="og:image:alt"|name="twitter:image:alt") content="[^"]*"/g,(_,key)=>`${key} content="${escape(ar.socialAlt)}"`)
  .replace(/(<script type="application\/ld\+json">)([\s\S]*?)(<\/script>)/g,(_,start,raw,end)=>{
    const schema = JSON.parse(raw);
    if(schema['@type'] !== 'WebSite') throw Error('Review structured data localization');
    return start + JSON.stringify({...schema,url:'https://dishcrave.online/ar/',inLanguage:'ar-EG',description:ar.metaDesc}).replaceAll('<','\\u003c') + end;
  })
  .replace('id="lang-toggle" class="lang-btn" type="button" lang="ar"','id="lang-toggle" class="lang-btn" type="button" lang="en"');
localized = localized.replace(/(<([a-z][\w-]*)\b[^>]*\bdata-i18n="([\w]+)"[^>]*>)([^<]*)(<\/\2>)/g,(whole,open,tag,key,body,close)=>{
  if(!(key in ar)) throw Error('Missing Arabic '+key);return open+escape(ar[key])+close;
});
localized = localized.replace(/(<[^>]+\bdata-i18n-(placeholder|alt|label)="([\w]+)"[^>]*>)/g,(whole,tag,attribute,key)=>{
  if(!(key in ar))throw Error('Missing Arabic '+key);
  const name = attribute === 'label' ? 'aria-label' : attribute;
  return whole.replace(new RegExp(`(\\s)${name}="[^"]*"`), (_, space) => `${space}${name}="${escape(ar[key])}"`);
});
localized=localized.replace('aria-label="Dishcrave Home"','aria-label="الصفحة الرئيسية لـ Dishcrave"').replace('aria-label="Primary navigation"','aria-label="التنقل الرئيسي"').replace('aria-label="Food categories"','aria-label="تصنيفات الطعام"');
fs.mkdirSync(new URL('ar/',root),{recursive:true});
const target=new URL('ar/index.html',root);
if(process.argv.includes('--check')){if(fs.readFileSync(target,'utf8')!==localized)throw Error('Arabic HTML is stale: node tools/website/build-locales.mjs');console.log('Arabic static HTML current');}
else {fs.writeFileSync(target,localized);console.log('Generated pre-localized Arabic HTML');}
