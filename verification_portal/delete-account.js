'use strict';

const copy = {
  en: {
    title: 'Delete your account', intro: 'Sign in to request permanent account deletion.',
    retention: 'Your personal profile and content are removed. Verified restaurant listings and legitimate restaurant content can remain. Dishcrave retains limited records for security, moderation, and recovery.',
    signIn: 'Sign in', signOut: 'Sign out', email: 'Email', password: 'Password', google: 'Continue with Google',
    phoneSignIn: 'Sign in with a phone number', phone: 'Phone number with country code', sendCode: 'Send code',
    code: 'Verification code', verifyCode: 'Verify code',
    apple: 'If your account uses Sign in with Apple, open Dishcrave and go to Profile settings → Delete account.',
    confirmTitle: 'Confirm account deletion', business: 'Your restaurant management access ends when this account closes.',
    management: 'Management review needed', remaining: 'Other managers can continue',
    more: 'Your management access ends for any other restaurants you manage as well.',
    consent: 'I understand that closing this account is permanent.', request: 'Request deletion',
    saved: 'Deletion status', savedDetails: 'Receipts are saved in this browser. You can check the status after signing out.',
    check: 'Check status', verifying: 'Checking account eligibility…', working: 'Checking…',
    invalidPhone: 'Enter a phone number starting with + and the country code.',
    signInError: 'Could not sign in. Check your details and try again.',
    recent: 'Sign out and sign in again before submitting the request.',
    disabled: 'Web account deletion is temporarily unavailable. Check Dishcrave profile settings for the in-app option.',
    inProgress: 'A deletion request already exists. Check the status using the receipt saved with your original request.',
    failedRequest: 'Could not confirm the request. Check your saved receipt or try again.',
    storage: 'Allow browser storage before continuing so you can keep your deletion receipt.',
    missing: 'No accepted request was found for this receipt. A completed receipt may also have expired.',
    requested: 'Dishcrave received your request. Cleanup is queued.', processing: 'Your account deletion is in progress.',
    retrying: 'The worker will retry after a temporary issue.', completed: 'Dishcrave has completed your account deletion request.',
    failed: 'The account deletion request needs review. Check the status again later.',
  },
  ar: {
    title: 'حذف حسابك', intro: 'سجّل الدخول لطلب حذف حسابك نهائيًا.',
    retention: 'يُحذف ملفك الشخصي ومحتواك. وقد تبقى صفحات المطاعم الموثّقة ومحتواها المشروع. يحتفظ Dishcrave بسجلات محدودة لأغراض الأمان والإشراف والاستعادة.',
    signIn: 'تسجيل الدخول', signOut: 'تسجيل الخروج', email: 'البريد الإلكتروني', password: 'كلمة المرور', google: 'المتابعة باستخدام Google',
    phoneSignIn: 'تسجيل الدخول برقم الهاتف', phone: 'رقم الهاتف مع رمز البلد', sendCode: 'إرسال الرمز',
    code: 'رمز التحقق', verifyCode: 'التحقق من الرمز',
    apple: 'إذا كنت تستخدم تسجيل الدخول عبر Apple، فافتح Dishcrave وانتقل إلى إعدادات الملف الشخصي ← حذف الحساب.',
    confirmTitle: 'تأكيد حذف الحساب', business: 'تنتهي صلاحياتك لإدارة المطاعم عند إغلاق هذا الحساب.',
    management: 'يحتاج إلى مراجعة الإدارة', remaining: 'يمكن للمديرين الآخرين المتابعة',
    more: 'تنتهي صلاحياتك أيضًا في أي مطاعم أخرى تديرها.',
    consent: 'أفهم أن إغلاق هذا الحساب نهائي.', request: 'طلب حذف الحساب',
    saved: 'حالة الحذف', savedDetails: 'تُحفظ الإيصالات في هذا المتصفح. يمكنك متابعة الحالة بعد تسجيل الخروج.',
    check: 'التحقق من الحالة', verifying: 'جارٍ التحقق من أهلية الحساب…', working: 'جارٍ التحقق…',
    invalidPhone: 'أدخل رقم هاتف يبدأ بعلامة + ورمز البلد.', signInError: 'تعذر تسجيل الدخول. تحقق من بياناتك وحاول مرة أخرى.',
    recent: 'سجّل الخروج ثم سجّل الدخول مجددًا قبل إرسال الطلب.',
    disabled: 'حذف الحساب عبر الويب غير متاح مؤقتًا. تحقق من إعدادات ملفك الشخصي في تطبيق Dishcrave.',
    inProgress: 'يوجد طلب حذف بالفعل. تابع حالته باستخدام الإيصال المحفوظ مع الطلب الأصلي.',
    failedRequest: 'تعذر تأكيد الطلب. تحقق من الإيصال المحفوظ أو حاول مرة أخرى.',
    storage: 'فعّل التخزين في المتصفح قبل المتابعة حتى تتمكن من حفظ إيصال الحذف.',
    missing: 'لم نجد طلبًا مقبولًا مرتبطًا بهذا الإيصال. قد تكون صلاحية إيصال قديم قد انتهت.',
    requested: 'استلم Dishcrave طلبك وهو في انتظار بدء الحذف.', processing: 'جارٍ حذف حسابك.',
    retrying: 'سيُعاد تنفيذ الحذف بعد حل مشكلة مؤقتة.', completed: 'اكتمل طلب حذف حسابك في Dishcrave.',
    failed: 'يحتاج طلب حذف الحساب إلى مراجعة. تحقق من الحالة مرة أخرى لاحقًا.',
  },
};

const element = id => document.getElementById(id);
const savedKey = 'dishcrave.accountClosure.receipts';
const statuses = new Set(['requested', 'processing', 'retrying', 'completed', 'failed']);
const receiptFormat = /^[a-f0-9]{64}$/;
let language = (navigator.language || '').startsWith('ar') ? 'ar' : 'en';
let message, receiptMessage;
const label = key => copy[language][key] ?? '';

function feedback(key, target = 'feedback') {
  if (target === 'feedback') message = key;
  else receiptMessage = key;
  element(target).textContent = label(key);
}

function translate() {
  document.documentElement.lang = language;
  document.documentElement.dir = language === 'ar' ? 'rtl' : 'ltr';
  document.title = `${label('title')} · Dishcrave`;
  element('language').value = language;
  element('language').setAttribute('aria-label', language === 'ar' ? 'اللغة' : 'Language');
  for (const node of document.querySelectorAll('[data-copy]')) node.textContent = label(node.dataset.copy);
  feedback(message);
  feedback(receiptMessage, 'receipt-feedback');
}

function receipts() {
  try {
    const list = JSON.parse(localStorage.getItem(savedKey) ?? '[]');
    return Array.isArray(list) ? list.filter(item => receiptFormat.test(item?.secret) && Number.isFinite(item.created)) : [];
  } catch {
    return [];
  }
}

function newReceipt() {
  const secret = Array.from(crypto.getRandomValues(new Uint8Array(32)), value => value.toString(16).padStart(2, '0')).join('');
  const entry = { secret, created: Date.now() };
  localStorage.setItem(savedKey, JSON.stringify([entry, ...receipts()]));
  return entry;
}

function normalizedDigits(value) {
  return value.replace(/[\u0660-\u0669\u06f0-\u06f9]/g, char => String(char.charCodeAt(0) & 15));
}

async function setup() {
  translate();
  const response = await fetch('firebase-config.json');
  if (!response.ok) throw new Error('Firebase configuration is unavailable.');
  const app = firebase.initializeApp(await response.json(), 'account-closure');
  const auth = app.auth();
  await auth.setPersistence(firebase.auth.Auth.Persistence.NONE);
  const functions = app.functions('europe-west1');
  const preview = functions.httpsCallable('previewAccountClosure');
  const submit = functions.httpsCallable('requestAccountClosure');
  const status = functions.httpsCallable('accountClosureReceiptStatus');
  let current, previewData, confirmation, verifier, attempt;

  function bind(id, event, act, failed = 'signInError') {
    element(id).addEventListener(event, async trigger => {
      trigger.preventDefault();
      const button = event === 'submit' ? trigger.submitter ?? element(id).querySelector('button') : element(id);
      if (button.disabled) return;
      button.disabled = true;
      try { await act(); } catch { feedback(failed); } finally { button.disabled = false; }
    });
  }

  async function readStatus(entry) {
    try {
      const { data } = await status({ receipt: entry.secret });
      return statuses.has(data?.status) ? data.status : 'failedRequest';
    } catch (error) {
      return error.details?.reason === 'closure_receipt_missing' ? 'missing' : 'failedRequest';
    }
  }

  function renderReceipts() {
    const entries = receipts();
    element('receipts').hidden = entries.length === 0;
    element('receipt-list').replaceChildren(...entries.map(entry => {
      const row = document.createElement('li');
      const button = document.createElement('button');
      button.className = 'secondary';
      const date = new Intl.DateTimeFormat(language === 'ar' ? 'ar-EG' : 'en-GB', { dateStyle: 'medium', timeStyle: 'short' });
      button.textContent = `${label('check')} · ${date.format(entry.created)}`;
      button.addEventListener('click', async () => {
        button.disabled = true;
        feedback('working', 'receipt-feedback');
        try { feedback(await readStatus(entry), 'receipt-feedback'); } finally { button.disabled = false; }
      });
      row.append(button);
      return row;
    }));
  }

  function renderBusiness() {
    const list = element('restaurants');
    list.replaceChildren();
    const rows = previewData?.managedRestaurants ?? [];
    element('business').hidden = previewData?.accountKind !== 'business' && rows.length === 0;
    for (const restaurant of rows) {
      const row = document.createElement('li');
      row.textContent = `${restaurant.name} · ${label(restaurant.needsManagementReview ? 'management' : 'remaining')}`;
      list.append(row);
    }
    if (previewData?.moreRestaurants) {
      const row = document.createElement('li');
      row.textContent = label('more');
      list.append(row);
    }
  }

  element('language').addEventListener('change', () => {
    language = element('language').value === 'ar' ? 'ar' : 'en';
    auth.languageCode = language;
    translate();
    renderBusiness();
    renderReceipts();
  });
  bind('email-form', 'submit', async () => {
    const password = element('password');
    try { await auth.signInWithEmailAndPassword(element('email').value.trim(), password.value); }
    finally { password.value = ''; }
  });
  bind('google', 'click', () => auth.signInWithPopup(new firebase.auth.GoogleAuthProvider()));
  bind('phone-form', 'submit', async () => {
    const phone = normalizedDigits(element('phone').value).replace(/[\s()-]/g, '');
    if (!/^\+[1-9]\d{6,14}$/.test(phone)) return feedback('invalidPhone');
    verifier ??= new firebase.auth.RecaptchaVerifier('recaptcha', {}, app);
    try {
      confirmation = await auth.signInWithPhoneNumber(phone, verifier);
      element('code-form').hidden = false;
      element('code').focus();
    } catch (error) {
      verifier.clear();
      verifier = null;
      throw error;
    }
  });
  bind('code-form', 'submit', async () => {
    if (!confirmation) return feedback('signInError');
    const code = element('code');
    try { await confirmation.confirm(normalizedDigits(code.value.trim())); } finally { code.value = ''; }
  });
  bind('signout', 'click', () => auth.signOut());

  bind('delete-form', 'submit', async () => {
    if (!element('confirm').checked || !current || !previewData) return;
    try { attempt ??= newReceipt(); } catch { return feedback('storage'); }
    renderReceipts();
    const entry = attempt;
    feedback('working');
    let result;
    try {
      const { data } = await submit({ confirm: true, receipt: entry.secret });
      if (data?.receipt === entry.secret && statuses.has(data.status)) result = data.status;
    } catch (error) {
      const failure = error.details?.reason;
      if (failure === 'closure_recent_login') return feedback('recent');
      if (failure === 'closure_disabled') return feedback('disabled');
      if (failure === 'closure_in_progress') return feedback('inProgress');
      if (failure === 'closure_apple_in_app') return feedback('apple');
    }
    result ??= await readStatus(entry);
    if (!statuses.has(result)) return feedback('failedRequest');
    feedback(result, 'receipt-feedback');
    await auth.signOut();
  }, 'failedRequest');

  auth.languageCode = language;
  renderReceipts();
  auth.onAuthStateChanged(async user => {
    if (current?.uid !== user?.uid) attempt = null;
    current = user;
    previewData = null;
    element('confirm').checked = false;
    element('confirmation').hidden = true;
    element('signin').hidden = !!user;
    element('signout').hidden = !user;
    feedback(user ? 'verifying' : null);
    if (!user) return;
    try {
      const { data } = await preview({});
      if (current !== user) return;
      if (!Array.isArray(data?.managedRestaurants)) throw new Error('Invalid account preview.');
      previewData = data;
      renderBusiness();
      feedback(null);
      element('confirmation').hidden = false;
    } catch (error) {
      if (current !== user) return;
      feedback(error.details?.reason === 'closure_apple_in_app' ? 'apple' : 'disabled');
    }
  });
}

setup().catch(() => feedback('disabled'));
