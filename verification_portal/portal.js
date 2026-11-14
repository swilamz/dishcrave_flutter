'use strict';
(async()=>{
  const config=await (await fetch('firebase-config.json')).json();
  firebase.initializeApp(config);
  const auth=firebase.auth(),db=firebase.firestore(),admin=document.body.dataset.mode==='admin';
  const el=id=>document.getElementById(id);
  let locale=localStorage.getItem('dishcrave.portal.locale')==='ar'?'ar':'en',user=null,stops=[],deliveryStop=null;
  const strings={en:{heading:admin?'Business verification review':'Your business application',intro:admin?'Sign in with your authorized Dishcrave administrator account to review a request.':'Sign in with the Dishcrave account that owns your restaurant.',email:'Email',password:'Password',login:'Sign in',google:'Continue with Google',signout:'Sign out',footer:'The Dishcrave Team · Only authorized accounts can view application details.',denied:'This account does not have administrator review access.',error:'Unable to load this information. Check your connection and account access.',loading:'Loading your application…',empty:'No applications available.',name:'Restaurant',owner:'Owner',category:'Category',address:'Location',submitted:'Submitted',evidence:'Ownership information',reason:'Message for the owner',status:'Status',pending:'Pending Review',approved:'Approved',rejected:'Not Approved',changes_requested:'Changes Requested',draft:'Draft',review:'Open application',native:'Complete your review in Dishcrave → Profile → Settings → Business verification. Online decision controls require the Cloud Functions deployment.',ownerHint:'Continue managing your restaurant in the Dishcrave app → Dashboard. Your submitted request remains saved; please do not submit it again while it is pending.',historical:'Earlier request',business_verification_admin_pending:'Administrator review request',business_verification_owner_pending:'Owner submission confirmation',business_verification_approved:'Owner approval',business_verification_rejected:'Owner rejection',business_verification_changes_requested:'Owner correction request',opened:'Opened (provider reported)',clicked:'Link opened (provider reported)',delivery:'Email delivery records',accepted:'Accepted by provider (not confirmed delivered)',delivered:'Delivered (provider confirmed)',blocked:'Setup or verified address required',queued:'Queued',retry:'Waiting to retry',sending:'Sending',sent:'Sent by provider',failed:'Failed',manual_review:'Administrator reconciliation required',bounced:'Bounced',complained:'Reported as spam',superseded:'Historical or superseded request',none:'No delivery records yet.',attempts:'Attempts',verify:'Verify your registered email in the Dishcrave Dashboard to receive decision emails.'},ar:{heading:admin?'مراجعة توثيق الأنشطة التجارية':'طلب نشاطك التجاري',intro:admin?'سجّل الدخول بحساب مسؤول Dishcrave المعتمد لمراجعة الطلب.':'سجّل الدخول بحساب Dishcrave المالك للمطعم.',email:'البريد الإلكتروني',password:'كلمة المرور',login:'تسجيل الدخول',google:'المتابعة باستخدام Google',signout:'تسجيل الخروج',footer:'فريق Dishcrave · يمكن للحسابات المعتمدة فقط عرض تفاصيل الطلب.',denied:'هذا الحساب لا يملك صلاحية مراجعة طلبات التوثيق.',error:'تعذر تحميل البيانات. تحقق من اتصالك وصلاحيات حسابك.',loading:'جارٍ تحميل الطلب…',empty:'لا توجد طلبات متاحة.',name:'المطعم',owner:'صاحب النشاط',category:'الفئة',address:'الموقع',submitted:'تاريخ التقديم',evidence:'معلومات الملكية',reason:'رسالة لصاحب النشاط',status:'الحالة',pending:'قيد المراجعة',approved:'تمت الموافقة',rejected:'لم تتم الموافقة',changes_requested:'مطلوب تعديل البيانات',draft:'مسودة',review:'فتح الطلب',native:'أكمل المراجعة في تطبيق Dishcrave ← الملف الشخصي ← الإعدادات ← توثيق الأنشطة. تتطلب أدوات اتخاذ القرار على الويب نشر Cloud Functions.',ownerHint:'تابع إدارة مطعمك من لوحة النشاط في تطبيق Dishcrave. طلبك محفوظ؛ لا تعِد تقديمه أثناء المراجعة.',historical:'طلب سابق',business_verification_admin_pending:'طلب مراجعة للمسؤول',business_verification_owner_pending:'تأكيد استلام طلب المالك',business_verification_approved:'موافقة للمالك',business_verification_rejected:'رفض للمالك',business_verification_changes_requested:'طلب تعديل من المالك',opened:'فُتحت الرسالة بحسب المزود',clicked:'فُتح الرابط بحسب المزود',delivery:'سجلات إرسال البريد',accepted:'قبله مزود البريد (لم يتأكد التسليم)',delivered:'تم التسليم بتأكيد المزود',blocked:'يلزم إكمال الإعداد أو تأكيد البريد',queued:'في قائمة الإرسال',retry:'بانتظار إعادة المحاولة',sending:'جارٍ الإرسال',sent:'أرسله مزود البريد',failed:'فشل',manual_review:'يحتاج إلى مراجعة المسؤول',bounced:'تعذر التسليم',complained:'أُبلغ عنه كبريد مزعج',superseded:'طلب سابق أو مستبدل',none:'لا توجد سجلات إرسال بعد.',attempts:'المحاولات',verify:'أكّد بريد حسابك المسجل من لوحة النشاط في Dishcrave لتلقي رسائل القرار.'}};
  const t=key=>strings[locale][key]||key;
  const node=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
  const clear=()=>{if(deliveryStop){deliveryStop();deliveryStop=null;}stops.forEach(stop=>stop());stops=[];el('content').replaceChildren();};
  function labels(){document.documentElement.lang=locale;document.documentElement.dir=locale==='ar'?'rtl':'ltr';el('language').value=locale;for(const [id,key] of Object.entries({heading:'heading',intro:'intro','email-label':'email','password-label':'password','login-button':'login',google:'google',signout:'signout',footer:'footer'}))el(id).textContent=t(key);}
  function showError(){el('feedback').textContent=t('error');}
  function application(snapshot){
    if(deliveryStop){deliveryStop();deliveryStop=null;}
    const a=snapshot.data(),card=node('article');
    if(!a){card.append(node('p',t('empty')));return card;}
    card.append(node('h2',a.name),node('span',t(a.status),'status'));
    const details=node('dl');
    const rows=[['owner',a.applicant],['category',a.category],['address',[a.address,a.location].filter(Boolean).join(', ')],['submitted',a.submittedAt?.toDate().toLocaleString(locale==='ar'?'ar-EG':'en-GB')],['reason',a.publicReason || a.note],...(admin?[['evidence',a.evidence]]:[])];
    for(const [label,value] of rows)if(value)details.append(node('dt',t(label)),node('dd',value));
    card.append(details,node('p',t(admin?'native':'ownerHint'),'muted'));
    if(!admin&&!user.emailVerified)card.append(node('p',t('verify')));
    if(admin){
      const delivery=node('section');card.append(node('h3',t('delivery')),delivery);
      deliveryStop=db.collection('businessEmailOutbox').where('applicationId','==',snapshot.id).limit(30).onSnapshot(s=>{
        delivery.replaceChildren();
        if(s.empty)delivery.append(node('p',t('none')));
        for(const job of s.docs){const j=job.data();delivery.append(node('p',`${t(j.type || 'historical')} · ${t(j.status)} · ${t('attempts')}: ${j.attempts || 0}`));}
      },showError);
    }
    return card;
  }
  async function load(){
    clear();el('content').hidden=!user;el('signin').hidden=!!user;el('signout').hidden=!user;
    el('feedback').textContent=user?t('loading'):'';
    if(!user)return;
    if(admin && (await user.getIdTokenResult(true)).claims.admin!==true){el('feedback').textContent=t('denied');return;}
    const requested=new URL(location.href).searchParams.get('application');
    const id=admin?requested:user.uid;
    if(id && !/^[A-Za-z0-9_-]{1,128}$/.test(id)){showError();return;}
    if(id){stops.push(db.doc(`businessApplications/${id}`).onSnapshot(s=>{el('feedback').textContent='';el('content').replaceChildren(application(s));},showError));}
    else{stops.push(db.collection('businessApplications').where('status','==','pending').limit(30).onSnapshot(s=>{
      el('feedback').textContent='';el('content').replaceChildren();
      if(s.empty)el('content').append(node('p',t('empty')));
      for(const d of s.docs){const a=node('article'),link=node('a',t('review'));link.href=`admin.html?application=${encodeURIComponent(d.id)}`;a.append(node('h2',d.data().name),link);el('content').append(a);}
    },showError));}
  }
  el('language').addEventListener('change',()=>{locale=el('language').value;localStorage.setItem('dishcrave.portal.locale',locale);labels();load().catch(showError);});
  el('login').addEventListener('submit',async event=>{event.preventDefault();el('login-button').disabled=true;try{await auth.signInWithEmailAndPassword(el('email').value.trim(),el('password').value);el('password').value='';}catch{showError();}finally{el('login-button').disabled=false;}});
  el('google').addEventListener('click',async()=>{try{await auth.signInWithPopup(new firebase.auth.GoogleAuthProvider());}catch{showError();}});
  el('signout').addEventListener('click',()=>auth.signOut());
  labels();auth.onAuthStateChanged(value=>{user=value;load().catch(showError);});
})().catch(()=>{document.getElementById('feedback').textContent='Unable to connect to Dishcrave. Please try again.';});
