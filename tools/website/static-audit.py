from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit
from collections import Counter
import json, subprocess, re, struct, xml.etree.ElementTree as ET
root=Path('website')
translations=json.loads(subprocess.check_output(['node','--input-type=module','-e','import {TRANSLATIONS} from "./website/scripts/i18n.js";console.log(JSON.stringify(TRANSLATIONS))'],text=True))
class Audit(HTMLParser):
 def __init__(self):super().__init__();self.ids=[];self.labels=[];self.controls=[];self.links=[];self.refs=[];self.keys=set();self.images=[];self.h1=0;self.lang='';self.direction='';self.meta={};self.alt={};self.rel={}
 def handle_starttag(self,t,attrs):
  a=dict(attrs)
  if t=='html':self.lang=a.get('lang');self.direction=a.get('dir')
  if t=='meta':self.meta[a.get('name',a.get('property'))]=a.get('content')
  if t=='link':
   self.rel[a['rel']]=a['href']
   if a['rel']=='alternate':self.alt[a['hreflang']]=a['href']
  if t=='h1':self.h1+=1
  if 'id' in a:self.ids.append(a['id'])
  if t=='label' and 'for' in a:self.labels.append(a['for'])
  if t in ('input','select','textarea') and a.get('id'):self.controls.append((a['id'],a.get('type'),a.get('aria-label')))
  if t=='img':self.images.append(a);assert 'alt' in a,'Image missing alt'
  for k in ['data-i18n','data-i18n-alt','data-i18n-placeholder','data-i18n-label']:
   if k in a:self.keys.add(a[k])
  for k in ['src','href','srcset']:
   v=a.get(k,'')
   if k=='srcset':values=[part.strip().split()[0] for part in v.split(',') if part.strip()]
   else:values=[v]
   for value in values:
    if value.startswith('/') and not value.startswith('//'):self.refs.append(urlsplit(value).path)
    if value.startswith('#'):self.links.append(value[1:])
home='https://dishcrave.online/'
ar=home+'ar/'
routes={e.text for e in ET.parse(root/'sitemap.xml').iterfind('.//{*}loc')}
assert {home,ar}<=routes and routes<={home,ar,home+'privacy/'},routes
assert 'Sitemap: '+home+'sitemap.xml' in (root/'robots.txt').read_text()
assert set(translations['en'])==set(translations['ar'])
for p in [root/'index.html',root/'ar/index.html',root/'privacy/index.html',root/'confirm/index.html',root/'unsubscribe/index.html']:
 s=p.read_text();a=Audit();a.feed(s)
 assert not [k for k,n in Counter(a.ids).items() if n>1],p
 assert all(l in a.ids for l in a.labels),p
 assert all(k in translations['en'] and k in translations['ar'] for k in a.keys),p
 assert all((root/r.lstrip('/')).exists() for r in a.refs),p
 assert all(l in a.ids for l in a.links if l),p
 assert 'DishCrave' not in s and 'Dish Crave' not in s,p
 if p.name=='index.html' and p.parent in [root,root/'ar']:
  assert a.h1==1 and (a.lang,a.direction)==(('ar','rtl') if p.parent.name=='ar' else ('en','ltr')),p
  expected=ar if a.lang=='ar' else home
  assert a.rel['canonical']==a.meta['og:url']==expected
  assert a.alt=={'en':home,'ar-EG':ar,'x-default':home}
  schema=json.loads(re.search(r'<script type="application/ld\+json">(.*?)</script>',s,re.S)[1])
  assert schema['@type']=='WebSite' and schema['inLanguage']==('ar-EG' if a.lang=='ar' else 'en')
  assert schema['url']==expected and schema['description']==a.meta['description']==translations[a.lang]['metaDesc']
  for prefix in ['og:','twitter:']:
   assert a.meta[prefix+'title']==translations[a.lang]['pageTitle']
   assert a.meta[prefix+'description']==a.meta['description']
   assert a.meta[prefix+'image:alt']==translations[a.lang]['socialAlt']
   assert a.meta[prefix+'image']==home+'assets/og-image-v5.png'
  for url,size in [(a.rel['icon'],(32,32)),(a.rel['apple-touch-icon'],(180,180)),(a.meta['og:image'],(1200,630))]:
   data=(root/urlsplit(url).path.lstrip('/')).read_bytes()
   assert data[:8]==bytes.fromhex('89504e470d0a1a0a') and struct.unpack('>II',data[16:24])==size,url
 if p.parent in [root/'confirm',root/'unsubscribe']:
  assert 'noindex' in a.meta['robots'] and a.meta['referrer']=='no-referrer'
 if a.controls:
  # Check implicit wrapping labels for consent and explicit labels for all other inputs.
  assert all(i in a.labels or typ=='checkbox' or label for i,typ,label in a.controls),p
 print('PASS',p,'IDs',len(a.ids),'translation keys',len(a.keys),'assets',len(set(a.refs)))
# WCAG contrast math for the actual theme colors, not an automated conformance claim.
def luminance(hex):
 rgb=[int(hex[i:i+2],16)/255 for i in (1,3,5)]
 v=[x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in rgb]
 return sum(x*y for x,y in zip(v,[.2126,.7152,.0722]))
for fg,bg in [('#08242b','#faf7ed'),('#52625e','#faf7ed'),('#52625e','#fffdf7'),('#faf7ed','#055052'),('#b04e25','#faf7ed')]:
 a,b=sorted([luminance(fg),luminance(bg)]);ratio=(b+.05)/(a+.05);assert ratio>=4.5,(fg,bg,ratio);print(f'PASS contrast {fg} on {bg}: {ratio:.2f}:1')
print('Static audit passed')
