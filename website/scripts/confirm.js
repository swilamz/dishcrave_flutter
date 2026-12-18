import { setupTokenPage } from './token-page.js?v=6';
import { TRANSLATIONS, EGYPT_CITIES, BUSINESS_ROLES, localizeSelect } from './i18n.js?v=6';
import { getWaitlistTarget, SITE_CONFIG } from './config.js?v=6';

const copy = {
  "en": {
    "lang": "العربية",
    "readyTitle": "Confirm your email",
    "readyMsg": "Confirm your email to join the Dishcrave waitlist.",
    "businessMsg": "Confirm your place on the restaurant waitlist. This does not verify ownership.",
    "consent": "Send occasional launch updates for this waitlist (optional).",
    "action": "Confirm email",
    "loadingTitle": "Confirming your email…",
    "loadingMsg": "This should only take a moment.",
    "okTitle": "You're on the list!",
    "okMsg": "Your email is confirmed. We’ll let you know when early access is available.",
    "usedTitle": "Email already confirmed",
    "usedMsg": "You’ve already confirmed your place on the waitlist.",
    "inactiveTitle": "You’re unsubscribed",
    "inactiveMsg": "Join the waitlist again to receive a fresh confirmation email.",
    "inactiveHome": "Join the waitlist again",
    "badTitle": "This link isn’t working",
    "badMsg": "Open the link from your email again or request a new one.",
    "expiredTitle": "This link has expired",
    "expiredMsg": "Request a new email to finish joining the waitlist.",
    "requestLink": "Request a new link",
    "errorTitle": "Couldn’t confirm your email",
    "errorMsg": "Check your connection and try again.",
    "retry": "Try again",
    "home": "Return to Dishcrave"
  },
  "ar": {
    "lang": "English",
    "readyTitle": "أكّد بريدك الإلكتروني",
    "readyMsg": "أكّد بريدك عشان تنضم لقائمة انتظار Dishcrave.",
    "businessMsg": "أكّد اشتراكك في قائمة المطاعم. إثبات الملكية له خطوة منفصلة.",
    "consent": "حابب توصلني أخبار الإطلاق للقائمة دي من وقت للتاني (اختياري).",
    "action": "تأكيد البريد الإلكتروني",
    "loadingTitle": "بنأكّد بريدك…",
    "loadingMsg": "الموضوع هياخد لحظات.",
    "okTitle": "أنت على القائمة!",
    "okMsg": "بريدك اتأكّد. هنتواصل معاك لما يتاح الوصول المبكر.",
    "usedTitle": "بريدك متأكّد بالفعل",
    "usedMsg": "أنت أكّدت مكانك على قائمة الانتظار قبل كده.",
    "inactiveTitle": "تم إلغاء اشتراكك في قائمة الانتظار",
    "inactiveMsg": "انضم إلى قائمة الانتظار مجددًا لتلقي رسالة تأكيد جديدة.",
    "inactiveHome": "انضم إلى قائمة الانتظار مجددًا",
    "badTitle": "الرابط مش شغّال",
    "badMsg": "افتح الرابط من الرسالة تاني أو اطلب رابط جديد.",
    "expiredTitle": "صلاحية الرابط انتهت",
    "expiredMsg": "اطلب رسالة جديدة عشان تكمّل التسجيل.",
    "requestLink": "اطلب رابط جديد",
    "errorTitle": "ما قدرناش نأكّد بريدك",
    "errorMsg": "اتأكّد من اتصالك وجرّب تاني.",
    "retry": "جرّب تاني",
    "home": "العودة إلى Dishcrave"
  }
};

const target = getWaitlistTarget();
if (target) {
  const connection = document.createElement('link');
  connection.rel = 'preconnect';
  connection.href = target.apiOrigin;
  connection.crossOrigin = 'anonymous';
  document.head.append(connection);
}

function isValidEgyptianPhone(phone) {
  const raw = String(phone || '').trim();
  if (!raw) return true;
  const cleaned = raw.replace(/[\s\-().]/g, '');
  let national = cleaned;
  if (national.startsWith('+20')) national = national.slice(3);
  else if (national.startsWith('0020')) national = national.slice(4);
  else if (national.startsWith('20') && national.length >= 11) national = national.slice(2);
  else if (national.startsWith('0')) national = national.slice(1);
  else return false;
  return /^1[0125]\d{8}$/.test(national) || /^(?:[23]\d{7,8}|[45689]\d{7})$/.test(national);
}

const byId = id => document.getElementById(id);
const panel = byId('post-confirm');
const preferences = byId('hero-followup');
const form = byId('hero-followup-form');
const feedback = byId('profile-status');
const save = byId('hero-followup-save');
const skip = byId('hero-followup-skip');
let session;
let labels;
let saving;

function setFeedback(key, success = false) {
  feedback.dataset.key = key;
  feedback.textContent = key ? labels[key] : '';
  feedback.className = key ? 'status-banner ' + (success ? 'is-success' : 'is-error') : 'status-banner';
}

function setSaving(active) {
  save.disabled = skip.disabled = active;
  save.textContent = active ? labels.submitting : labels.profileSave;
  for (const control of form.querySelectorAll('input,select')) control.disabled = active;
}

function closeProfile() {
  saving?.abort();
  saving = undefined;
  if (session) session.followUpToken = undefined;
  preferences.hidden = true;
  preferences.open = false;
  form.reset();
  setSaving(false);
}

function afterConfirmation(result, locale) {
  labels = TRANSLATIONS[locale];
  panel.hidden = !result;
  if (!result) {
    closeProfile();
    session = undefined;
    setFeedback('');
    return;
  }
  if (result !== session) {
    session = result;
    session.expires = Date.now() + 15 * 60 * 1000;
    preferences.hidden = !['consumer','business'].includes(result.type) ||
      !/^[a-f0-9]{64}$/.test(result.followUpToken ?? '');
    byId('consumer-fields').hidden = result.type !== 'consumer';
    byId('business-fields').hidden = result.type !== 'business';
    if (result.type === 'business') {
      byId('biz-name').value = result.restaurantName || '';
      byId('biz-city').value = result.city || '';
    }
  }
  for (const element of panel.querySelectorAll('[data-i18n]')) element.textContent = labels[element.dataset.i18n];
  for (const element of panel.querySelectorAll('[data-i18n-placeholder]')) element.placeholder = labels[element.dataset.i18nPlaceholder];
  if (feedback.dataset.key) feedback.textContent = labels[feedback.dataset.key];
  if (saving) save.textContent = labels.submitting;
  localizeSelect(byId('hero-city'), EGYPT_CITIES, 'citySelectPlaceholder', locale);
  localizeSelect(byId('biz-role'), BUSINESS_ROLES, 'bizRolePlaceholder', locale);
  // Sharing is optional. Failure to load it leaves the confirmation and profile intact.
  import('./growth.js?v=6').then(({initSharing}) => {
    if (session !== result || labels !== TRANSLATIONS[locale]) return;
    initSharing({message: labels.shareMessage, copied: labels.shareCopied, failed: labels.shareFailed});
    byId('share-options').hidden = false;
  }).catch(() => {});
}

function validWebsite(value) {
  try {
    const url = new URL(/^[a-z]+:/i.test(value) ? value : 'https://' + value);
    return ['http:', 'https:'].includes(url.protocol) && url.hostname.includes('.') && !url.username && !url.password;
  } catch { return false; }
}

function optionalFields(type) {
  const value = id => byId(id).value.trim();
  const number = id => value(id).replace(/[٠-٩]/g, digit => String(digit.charCodeAt(0) - 1632));
  function invalid(id, message) {
    setFeedback(message);
    const field = byId(id);
    field.setAttribute('aria-invalid', 'true');
    field.setAttribute('aria-describedby', 'profile-status');
    field.focus();
  }
  if (type === 'consumer') {
    return { firstName: value('hero-first-name'), city: value('hero-city'), platform: value('hero-platform') };
  }
  const restaurantName = value('biz-name');
  const city = value('biz-city');
  if (restaurantName && restaurantName.length < 2) return invalid('biz-name', 'errName');
  if (city && city.length < 2) return invalid('biz-city', 'errCity');
  const contactName = value('biz-contact');
  const phone = number('biz-phone');
  const branches = number('biz-branches');
  const websiteOrSocial = value('biz-website');
  if (contactName && contactName.length < 2) return invalid('biz-contact', 'errContact');
  if (phone && !isValidEgyptianPhone(phone)) return invalid('biz-phone', 'errInvalidPhone');
  if (branches && (!/^\d+$/.test(branches) || +branches < 1 || +branches > 500)) return invalid('biz-branches', 'errBranch');
  if (websiteOrSocial && !validWebsite(websiteOrSocial)) return invalid('biz-website', 'errWebsite');
  return { restaurantName, city, contactName, phone, role: value('biz-role'), branchCount: branches && Number(branches), websiteOrSocial };
}

skip.addEventListener('click', () => {
  closeProfile();
  setFeedback('');
  byId('home-link').focus();
});
form.addEventListener('input', event => {
  event.target.removeAttribute('aria-invalid');
  setFeedback('');
});
form.addEventListener('submit', async event => {
  event.preventDefault();
  if (saving || !target || preferences.hidden || !session?.followUpToken) return;
  if (Date.now() >= session.expires) {
    closeProfile();
    setFeedback('profileExpired');
    feedback.focus();
    return;
  }
  const values = optionalFields(session.type);
  if (!values) return;
  const fields = Object.fromEntries(Object.entries(values).filter(([, value]) => value !== ''));
  if (!Object.keys(fields).length) return setFeedback('profileEmpty');
  const controller = new AbortController();
  saving = controller;
  setFeedback('');
  setSaving(true);
  const timer = setTimeout(() => controller.abort(), SITE_CONFIG.requestTimeoutMs);
  try {
    const response = await fetch(target.apiOrigin + '/api/waitlist/' + session.type + '/profile', {
      method: 'POST', headers: {'Content-Type': 'application/json'},
      credentials: 'omit', redirect: 'error', referrerPolicy: 'no-referrer', cache: 'no-store',
      signal: controller.signal, body: JSON.stringify({...fields, followUpToken: session.followUpToken}),
    });
    const data = await response.json();
    if (saving !== controller) return;
    if (response.ok && data?.updated === true) {
      closeProfile();
      setFeedback('profileSaved', true);
      feedback.focus();
    } else if (response.status === 410 && data?.error === 'profile_expired') {
      closeProfile();
      setFeedback('profileExpired');
      feedback.focus();
    } else setFeedback(response.status === 400 ? 'errRequiredFields' : 'profileError');
  } catch {
    if (saving === controller) setFeedback('profileError');
  } finally {
    clearTimeout(timer);
    if (saving === controller) {
      saving = undefined;
      setSaving(false);
    }
  }
});

setupTokenPage({ endpoint: '/api/waitlist/confirm', successKey: 'confirmed', copy, afterConfirmation });
