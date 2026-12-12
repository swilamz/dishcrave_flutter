import { getWaitlistTarget, SITE_CONFIG } from './config.js?v=cf1';
import { BUSINESS_ROLES, EGYPT_CITIES, TRANSLATIONS } from './i18n.js?v=cf5';
import { warmTurnstile, withTurnstile } from './turnstile.js?v=cf3';

const LOCALE_KEY = 'dishcrave.website.locale';
let currentLocale = getInitialLocale();
const waitlistTarget = getWaitlistTarget();
let waitlistState = 'checking';

function getInitialLocale() {
  const params = new URLSearchParams(window.location.search);
  const urlLang = params.get('lang');
  if (urlLang === 'ar' || urlLang === 'en') return urlLang;
  if (window.location.pathname === '/ar/' || window.location.pathname === '/ar') return 'ar';
  let saved;
  try { saved = localStorage.getItem(LOCALE_KEY); } catch { /* Storage may be disabled. */ }
  if (saved === 'ar' || saved === 'en') return saved;
  return navigator.language?.toLowerCase().startsWith('ar') ? 'ar' : 'en';
}

function t(key) {
  return TRANSLATIONS[currentLocale]?.[key] ?? TRANSLATIONS.en[key] ?? key;
}

function isValidEmail(email) {
  const trimmed = String(email || '').trim().toLowerCase();
  if (!trimmed || trimmed.length > 254) return false;
  const [local, domain, extra] = trimmed.split('@');
  if (!local || !domain || extra !== undefined || local.length > 64 || local.startsWith('.') || local.endsWith('.') || local.includes('..')) return false;
  return /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+$/i.test(local) && domain.includes('.') && domain.split('.').every(label => /^(?!-)[a-z0-9-]{1,63}(?<!-)$/i.test(label));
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

async function postJson(path, body) {
  const target = getWaitlistTarget();
  if (!target) throw Object.assign(new Error('Waitlist unavailable'), { code: 'registration_unavailable' });
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), SITE_CONFIG.requestTimeoutMs);
  try {
    const res = await fetch(`${target.apiOrigin}${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: controller.signal,
      credentials: 'omit',
      redirect: 'error',
      referrerPolicy: 'no-referrer',
      cache: 'no-store',
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      const err = new Error('Waitlist request failed');
      err.status = res.status;
      err.code = data?.error;
      throw err;
    }
    const accepted = path === '/api/waitlist/consumer/profile'
      ? data?.updated === true
      : data?.accepted === true && data?.confirmationRequired === true;
    if (!accepted) throw new Error('Unrecognized waitlist response');
    return data;
  } finally {
    clearTimeout(timer);
  }
}

async function postProtected(form, action, path, body, statusEl) {
  const target = getWaitlistTarget();
  if (!target) throw Object.assign(new Error('Waitlist unavailable'), { code: 'registration_unavailable' });
  setBanner(statusEl, 'pending', 'challengeChecking');
  return withTurnstile(form, { siteKey: target.turnstileSiteKey, action, language: currentLocale }, token => {
    setBanner(statusEl, 'pending', 'submitting');
    return postJson(path, { ...body, turnstileToken: token });
  });
}

function signupError(error, invalidInputKey) {
  if (error.code === 'challenge_expired') return 'challengeExpired';
  if (error.code === 'challenge_unavailable' || error.code === 'turnstile_unavailable') return 'challengeUnavailable';
  if (['turnstile_required', 'turnstile_invalid'].includes(error.code)) return 'challengeFailed';
  if (error.status === 429) return 'errRateLimited';
  if (error.code === 'registration_unavailable') return 'waitlistUnavailable';
  if (error.status === 400) return invalidInputKey;
  if (error instanceof TypeError) return 'errNetwork';
  return error.name === 'AbortError' ? 'errTimeout' : 'errGeneric';
}

function acceptedMessage(result, defaultKey) {
  return result.emailStatus === 'delayed' ? 'confirmationDelayed' : defaultKey;
}

function setSubmissionState(form, submitBtn, resendBtn, activeBtn) {
  if (activeBtn) form.setAttribute('aria-busy', 'true');
  else form.removeAttribute('aria-busy');
  const email = form.querySelector('input[type=email]');
  if (email) email.readOnly = Boolean(activeBtn);
  for (const button of [submitBtn, resendBtn]) {
    button.disabled = Boolean(activeBtn);
    if (button === activeBtn) button.dataset.busy = 'true';
    else delete button.dataset.busy;
    button.textContent = t(button === activeBtn ? 'submitting' : button.dataset.i18n);
  }
}

function setBanner(el, type, key) {
  if (!el) return;
  el.className = type ? `status-banner is-${type}` : 'status-banner';
  el.dataset.messageKey = key || '';
  el.textContent = key ? t(key) : '';
}

function renderWaitlistAvailability() {
  const isUnavailable = waitlistState === 'closed';
  for (const form of document.querySelectorAll('[data-waitlist-form]')) {
    form.hidden = !waitlistTarget;
  }
  for (const panel of document.querySelectorAll('[data-waitlist-unavailable]')) panel.hidden = !isUnavailable;
  for (const notice of document.querySelectorAll('[data-waitlist-status]')) {
    notice.textContent = t('waitlistUnavailable');
  }
  for (const retry of document.querySelectorAll('[data-waitlist-retry]')) {
    retry.hidden = !waitlistTarget;
  }
}

let availabilityInFlight = false;
async function checkWaitlistAvailability() {
  if (availabilityInFlight) return;
  if (!waitlistTarget) {
    waitlistState = 'closed';
    renderWaitlistAvailability();
    return;
  }
  availabilityInFlight = true;
  for (const retry of document.querySelectorAll('[data-waitlist-retry]')) retry.disabled = true;
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), 5000);
  let nextState = 'closed';
  try {
    const response = await fetch(`${waitlistTarget.apiOrigin}/api/waitlist/health`, {
      cache: 'no-store',
      credentials: 'omit',
      redirect: 'error',
      referrerPolicy: 'no-referrer',
      signal: controller.signal,
    });
    if (!response.ok) return;
    const status = await response.json();
    if (status.ok === true && status.service === 'dishcrave-waitlist') nextState = 'open';
  } catch {
    // Treat an unreachable or malformed health response as a closed waitlist.
  } finally {
    clearTimeout(timer);
    waitlistState = nextState;
    availabilityInFlight = false;
    renderWaitlistAvailability();
    for (const retry of document.querySelectorAll('[data-waitlist-retry]')) retry.disabled = false;
  }
}

function populateSelectOptions(selectEl, items, placeholderKey) {
  if (!selectEl) return;
  const prev = selectEl.value;
  selectEl.replaceChildren();
  const placeholder = document.createElement('option');
  placeholder.value = '';
  placeholder.textContent = t(placeholderKey);
  selectEl.appendChild(placeholder);
  for (const item of items) {
    const opt = document.createElement('option');
    opt.value = item.value;
    opt.textContent = item[currentLocale] || item.en;
    selectEl.appendChild(opt);
  }
  if (prev) selectEl.value = prev;
}

function applyTranslations() {
  document.documentElement.lang = currentLocale;
  document.documentElement.dir = currentLocale === 'ar' ? 'rtl' : 'ltr';
  document.title = t('pageTitle');
  const metaDesc = document.querySelector('meta[name="description"]');
  if (metaDesc) metaDesc.setAttribute('content', t('metaDesc'));

  for (const el of document.querySelectorAll('[data-i18n]')) {
    if (el.dataset.busy !== 'true') el.textContent = t(el.dataset.i18n);
    else el.textContent = t('submitting');
  }
  for (const el of document.querySelectorAll('[data-message-key]')) {
    el.textContent = el.dataset.messageKey ? t(el.dataset.messageKey) : '';
  }
  for (const el of document.querySelectorAll('[data-i18n-placeholder]')) {
    el.setAttribute('placeholder', t(el.dataset.i18nPlaceholder));
  }

  for (const el of document.querySelectorAll('[data-i18n-alt]')) {
    el.setAttribute('alt', t(el.dataset.i18nAlt));
  }
  for (const el of document.querySelectorAll('[data-i18n-label]')) {
    el.setAttribute('aria-label', t(el.dataset.i18nLabel));
  }
  for (const link of document.querySelectorAll('[data-privacy-link]')) {
    link.href = `/privacy/?lang=${currentLocale}`;
  }
  const languageButton = document.getElementById('lang-toggle');
  if (languageButton) languageButton.lang = currentLocale === 'ar' ? 'en' : 'ar';

  populateSelectOptions(document.getElementById('hero-city'), EGYPT_CITIES, 'citySelectPlaceholder');
  populateSelectOptions(document.getElementById('biz-city'), EGYPT_CITIES, 'bizCityPlaceholder');
  populateSelectOptions(document.getElementById('biz-role'), BUSINESS_ROLES, 'bizRolePlaceholder');
  renderWaitlistAvailability();
}

const pendingConsumerEmails = new Set();
const acknowledgedConsumerEmails = new Map();

function prepareSignupForm(form) {
  if (waitlistTarget) form.addEventListener('focusin', warmTurnstile, { once: true });
}
let pendingProfileToken;
function setupConsumerForm({ formId, emailId, honeypotId, submitId, statusId, followupId, source }) {
  const form = document.getElementById(formId);
  if (!form) return;
  const emailInput = document.getElementById(emailId);
  const honeypotInput = document.getElementById(honeypotId);
  const submitBtn = document.getElementById(submitId);
  const resendBtn = form.querySelector('[data-waitlist-resend]');
  const statusEl = document.getElementById(statusId);
  const followupEl = followupId ? document.getElementById(followupId) : null;
  let inFlight = false;
  prepareSignupForm(form);
  setSubmissionState(form, submitBtn, resendBtn, null);
  emailInput.addEventListener('blur', () => {
    if (!inFlight && emailInput.value.trim() && !isValidEmail(emailInput.value)) {
      emailInput.setAttribute('aria-invalid', 'true');
      setBanner(statusEl, 'error', 'errInvalidEmail');
    }
  });
  emailInput.addEventListener('input', () => {
    if (emailInput.hasAttribute('aria-invalid')) setBanner(statusEl, '', '');
    emailInput.removeAttribute('aria-invalid');
  });

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (!waitlistTarget || inFlight) return;

    const resend = event.submitter === resendBtn;
    const activeBtn = resend ? resendBtn : submitBtn;
    const email = emailInput.value.trim();
    const emailKey = email.toLowerCase();
    if (!isValidEmail(email)) {
      setBanner(statusEl, 'error', email ? 'errInvalidEmail' : 'errEmptyEmail');
      emailInput.setAttribute('aria-invalid', 'true');
      emailInput.focus();
      return;
    }
    emailInput.removeAttribute('aria-invalid');
    if (pendingConsumerEmails.has(emailKey)) return;
    const acknowledgement = acknowledgedConsumerEmails.get(emailKey);
    if (!resend && acknowledgement && Date.now() - acknowledgement.at < 60000) {
      setBanner(statusEl, 'success', 'alreadyJoined');
      return;
    }
    pendingConsumerEmails.add(emailKey);
    if (followupEl && !resend) {
      followupEl.hidden = true;
      pendingProfileToken = null;
      document.getElementById('hero-followup-form')?.reset();
    }
    inFlight = true;
    setSubmissionState(form, submitBtn, resendBtn, activeBtn);

    try {
      const result = await postProtected(form, resend ? 'waitlist_resend' : 'waitlist_consumer',
        resend ? '/api/waitlist/resend' : '/api/waitlist/consumer', resend ? { email, type: 'consumer' } : {
        email,
        locale: currentLocale,
        consent: true,
        honeypot: honeypotInput?.value || '',
        source,
      }, statusEl);

      const message = result.alreadyJoined ? 'alreadyJoined'
        : acceptedMessage(result, resend ? 'resendSuccess' : 'consumerSuccess');
      if (!resend) {
        const entry = { at: Date.now() };
        acknowledgedConsumerEmails.set(emailKey, entry);
        setTimeout(() => {
          if (acknowledgedConsumerEmails.get(emailKey) === entry) acknowledgedConsumerEmails.delete(emailKey);
        }, 60000);
        if (honeypotInput) honeypotInput.value = '';
      }
      setBanner(statusEl, 'success', message);
      if (!resend && followupEl && /^[a-f0-9]{64}$/.test(result?.followUpToken || '')) {
        pendingProfileToken = result.followUpToken;
        followupEl.hidden = false;
      }
    } catch (error) {
      setBanner(statusEl, 'error', signupError(error, 'errInvalidEmail'));
    } finally {
      pendingConsumerEmails.delete(emailKey);
      inFlight = false;
      setSubmissionState(form, submitBtn, resendBtn, null);
    }
  });
}

function setupFollowupForm() {
  const container = document.getElementById('hero-followup');
  const form = document.getElementById('hero-followup-form');
  const skipBtn = document.getElementById('hero-followup-skip');
  const statusEl = document.getElementById('hero-status');
  if (!container || !form) return;

  let saving = false;
  skipBtn?.addEventListener('click', () => {
    if (saving) return;
    pendingProfileToken = null;
    container.hidden = true;
    document.getElementById('hero-submit').focus();
  });

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (saving) return;
    const token = pendingProfileToken;
    if (!token) {
      container.hidden = true;
      return;
    }
    const saveBtn = document.getElementById('hero-followup-save');
    saving = true;
    saveBtn.disabled = true;
    if (skipBtn) skipBtn.disabled = true;
    try {
      const payload = {
        followUpToken: token,
        firstName: document.getElementById('hero-first-name').value.trim(),
        city: document.getElementById('hero-city').value,
      };
      const platform = document.getElementById('hero-platform').value;
      if (platform) payload.platform = platform;
      await postJson('/api/waitlist/consumer/profile', payload);
      if (pendingProfileToken !== token) return;
      pendingProfileToken = null;
      container.hidden = true;
      setBanner(statusEl, 'success', 'consumerSuccess');
      document.getElementById('hero-submit').focus();
    } catch {
      if (pendingProfileToken === token) setBanner(statusEl, 'error', 'profileError');
    } finally {
      saving = false;
      saveBtn.disabled = false;
      if (skipBtn) skipBtn.disabled = false;
    }
  });
}

function setupBusinessForm() {
  const form = document.getElementById('business-form');
  if (!form) return;
  const submitBtn = document.getElementById('biz-submit');
  const resendBtn = form.querySelector('[data-waitlist-resend]');
  const statusEl = document.getElementById('biz-status');
  const emailInput = document.getElementById('biz-email');
  let inFlight = false;
  prepareSignupForm(form);
  setSubmissionState(form, submitBtn, resendBtn, null);
  emailInput.addEventListener('blur', () => {
    if (!inFlight && emailInput.value.trim() && !isValidEmail(emailInput.value)) {
      emailInput.setAttribute('aria-invalid', 'true');
      setBanner(statusEl, 'error', 'errInvalidEmail');
    }
  });
  emailInput.addEventListener('input', () => {
    if (emailInput.hasAttribute('aria-invalid')) setBanner(statusEl, '', '');
    emailInput.removeAttribute('aria-invalid');
  });

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (!waitlistTarget || inFlight) return;

    const resend = event.submitter === resendBtn;
    const activeBtn = resend ? resendBtn : submitBtn;
    const restaurantName = document.getElementById('biz-name').value.trim();
    const contactName = document.getElementById('biz-contact').value.trim();
    const email = emailInput.value.trim();
    const phone = document.getElementById('biz-phone').value.trim();
    const city = document.getElementById('biz-city').value;
    const role = document.getElementById('biz-role').value;
    const branchRaw = document.getElementById('biz-branches').value.trim();
    const websiteOrSocial = document.getElementById('biz-website').value.trim();
    const honeypot = document.getElementById('biz-hp').value;

    if (!isValidEmail(email)) {
      setBanner(statusEl, 'error', email ? 'errInvalidEmail' : 'errEmptyEmail');
      emailInput.setAttribute('aria-invalid', 'true');
      emailInput.focus();
      return;
    }
    emailInput.removeAttribute('aria-invalid');
    const missingField = !resend && [
      [restaurantName, 'biz-name'], [contactName, 'biz-contact'], [city, 'biz-city'], [role, 'biz-role'],
    ].find(([value]) => !value);
    if (missingField) {
      setBanner(statusEl, 'error', 'errRequiredFields');
      document.getElementById(missingField[1]).focus();
      return;
    }
    if (!resend && branchRaw && (!/^\d+$/.test(branchRaw) || Number(branchRaw) < 1 || Number(branchRaw) > 500)) {
      setBanner(statusEl, 'error', 'errRequiredFields');
      document.getElementById('biz-branches').focus();
      return;
    }
    if (!resend && !isValidEgyptianPhone(phone)) {
      setBanner(statusEl, 'error', 'errInvalidPhone');
      document.getElementById('biz-phone').focus();
      return;
    }

    inFlight = true;
    setSubmissionState(form, submitBtn, resendBtn, activeBtn);

    try {
      const payload = {
        restaurantName,
        contactName,
        email,
        phone,
        city,
        role,
        websiteOrSocial,
        locale: currentLocale,
        consent: true,
        honeypot,
        source: 'website_business',
      };
      if (branchRaw) payload.branchCount = Number(branchRaw);

      const result = await postProtected(form, resend ? 'waitlist_resend' : 'waitlist_business',
        resend ? '/api/waitlist/resend' : '/api/waitlist/business',
        resend ? { email, type: 'business' } : payload, statusEl);
      if (result.alreadyJoined) {
        setBanner(statusEl, 'success', 'alreadyJoined');
        return;
      }
      if (!resend && emailInput.value.trim() === email) form.reset();
      setBanner(statusEl, 'success', acceptedMessage(result, resend ? 'resendSuccess' : 'businessSuccess'));
    } catch (error) {
      setBanner(statusEl, 'error', signupError(error, resend ? 'errInvalidEmail' : 'errRequiredFields'));
    } finally {
      inFlight = false;
      setSubmissionState(form, submitBtn, resendBtn, null);
    }
  });
}

function setupPageMotion() {
  const preference = window.matchMedia('(prefers-reduced-motion: no-preference)');
  if (!preference.matches || !('IntersectionObserver' in window)) return;

  const frame = document.querySelector('.phone-frame');
  const sections = document.querySelectorAll('[data-scroll-reveal]');
  const threshold = 0.15;
  let phoneVisible = false;
  let previewReady = false;

  function updateFloat() {
    frame?.classList.toggle('is-floating-visible', phoneVisible && !document.hidden);
  }

  function startPhoneMotion() {
    if (previewReady && phoneVisible && preference.matches) frame.classList.add('is-entering');
  }

  function finishPhoneMotion(event) {
    if (event.animationName !== 'phone-float') return;
    observer.unobserve(frame);
    frame.classList.remove('is-entering', 'is-floating-visible');
    frame.removeEventListener('animationend', finishPhoneMotion);
    document.removeEventListener('visibilitychange', updateFloat);
  }

  const observer = new IntersectionObserver(entries => {
    for (const { target, intersectionRatio } of entries) {
      const visible = intersectionRatio >= threshold;
      if (target === frame) {
        phoneVisible = visible;
        updateFloat();
        startPhoneMotion();
      } else if (visible) {
        observer.unobserve(target);
        target.classList.add('is-revealing');
        target.addEventListener('animationend', () => target.classList.remove('is-revealing'), { once: true });
      }
    }
  }, { threshold });

  sections.forEach(section => observer.observe(section));
  if (frame) {
    const screenshot = frame.querySelector('.phone-screen img');
    screenshot?.decode().then(() => {
      previewReady = true;
      startPhoneMotion();
    }).catch(() => { /* The preview stays static if the image is unavailable. */ });
    observer.observe(frame);
    frame.addEventListener('animationend', finishPhoneMotion);
    document.addEventListener('visibilitychange', updateFloat);
  }
  preference.addEventListener('change', () => {
    observer.disconnect();
    phoneVisible = false;
    frame?.classList.remove('is-entering', 'is-floating-visible');
    frame?.removeEventListener('animationend', finishPhoneMotion);
    document.removeEventListener('visibilitychange', updateFloat);
    sections.forEach(section => section.classList.remove('is-revealing'));
  }, { once: true });
}

document.addEventListener('DOMContentLoaded', () => {
  try { localStorage.setItem(LOCALE_KEY, currentLocale); } catch { /* Optional. */ }
  applyTranslations();

  document.getElementById('lang-toggle')?.addEventListener('click', () => {
    currentLocale = currentLocale === 'en' ? 'ar' : 'en';
    try { localStorage.setItem(LOCALE_KEY, currentLocale); } catch { /* Keep the session language. */ }
    const url = new URL(window.location.href);
    url.searchParams.set('lang', currentLocale);
    url.pathname = currentLocale === 'ar' ? '/ar/' : '/';
    history.replaceState(null, '', url);
    applyTranslations();
  });

  setupConsumerForm({
    formId: 'hero-waitlist-form',
    emailId: 'hero-email',
    honeypotId: 'hero-hp',
    submitId: 'hero-submit',
    statusId: 'hero-status',
    followupId: 'hero-followup',
    source: 'website_hero',
  });

  setupConsumerForm({
    formId: 'closing-waitlist-form',
    emailId: 'closing-email',
    honeypotId: 'closing-hp',
    submitId: 'closing-submit',
    statusId: 'closing-status',
    followupId: null,
    source: 'website_closing',
  });

  setupFollowupForm();
  setupBusinessForm();
  setupPageMotion();
  for (const retry of document.querySelectorAll('[data-waitlist-retry]')) {
    retry.addEventListener('click', () => void checkWaitlistAvailability());
  }
  void checkWaitlistAvailability();
});
