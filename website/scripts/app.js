import { getWaitlistTarget, SITE_CONFIG } from './config.js?v=6';
import { EGYPT_CITIES, TRANSLATIONS, localizeSelect } from './i18n.js?v=6';
import { warmTurnstile, withTurnstile } from './turnstile.js?v=6';

// A blocked analytics module must never disable the registration form.
let campaign = 'direct';
let track = () => {};
function startGrowth() {
  import('./growth.js?v=6').then(growth => {
    campaign = growth.campaign;
    track = growth.track;
    track('landing');
  }).catch(() => {});
}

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
      const seconds = Number(res.headers.get('Retry-After'));
      if (Number.isFinite(seconds) && seconds > 0) err.retryAfter = Math.min(seconds, 86400);
      err.code = data?.error;
      throw err;
    }
    const accepted = data?.accepted === true && data?.confirmationRequired === true;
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
  if (error.code === 'daily_capacity') return 'errCapacity';
  if (error.status === 429) return 'errRateLimited';
  if (error.code === 'registration_unavailable') return 'waitlistUnavailable';
  if (error.status === 400) return invalidInputKey;
  if (error instanceof TypeError) return 'errNetwork';
  return error.name === 'AbortError' ? 'errTimeout' : 'errGeneric';
}

function setSubmissionState(form, submitBtn, resendBtn, activeBtn) {
  if (activeBtn) form.setAttribute('aria-busy', 'true');
  else form.removeAttribute('aria-busy');
  for (const input of form.querySelectorAll('input')) input.readOnly = Boolean(activeBtn);
  for (const select of form.querySelectorAll('select')) select.disabled = Boolean(activeBtn);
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

function applyTranslations() {
  document.documentElement.lang = currentLocale;
  document.documentElement.dir = currentLocale === 'ar' ? 'rtl' : 'ltr';
  document.title = t('pageTitle');
  const metaDesc = document.querySelector('meta[name="description"]');
  if (metaDesc) metaDesc.setAttribute('content', t('metaDesc'));

  for (const el of document.querySelectorAll('[data-i18n]')) {
    const label = t(el.dataset.busy === 'true' ? 'submitting' : el.dataset.i18n);
    if (el.textContent !== label) el.textContent = label;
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

  localizeSelect(document.getElementById('biz-city'), EGYPT_CITIES, 'bizCityPlaceholder', currentLocale);
  renderWaitlistAvailability();
}

// The two consumer forms share one in-flight guard, scoped to this page only.
const inFlight = new Map();
const lastAccepted = new Map();
const cooldowns = new Map();

function errorCategory(message) {
  if (message.startsWith('challenge')) return 'error_security';
  if (['errNetwork', 'errTimeout'].includes(message)) return 'error_network';
  if (['errRateLimited', 'errCapacity'].includes(message)) return 'error_limit';
  if (['errInvalidEmail', 'errRequiredFields'].includes(message)) return 'error_validation';
  return 'error_service';
}

function setupSignup(formId, prefix, type, source) {
  const form = document.getElementById(formId);
  const emailInput = document.getElementById(prefix + '-email');
  const submitBtn = document.getElementById(prefix + '-submit');
  const resendBtn = form.querySelector('[data-waitlist-resend]');
  const status = document.getElementById(prefix + '-status');
  const restaurant = document.getElementById('biz-name');
  const city = document.getElementById('biz-city');
  if (waitlistTarget) form.addEventListener('focusin', warmTurnstile, { once: true });
  form.addEventListener('input', () => track(type + '_start'), { once: true });
  form.addEventListener('input', () => {
    if (form.hasAttribute('aria-busy')) return;
    for (const control of form.querySelectorAll('[aria-invalid]')) control.removeAttribute('aria-invalid');
    setBanner(status, '', '');
  });
  setSubmissionState(form, submitBtn, resendBtn, null);

  function invalid(control, key) {
    setBanner(status, 'error', key);
    control.setAttribute('aria-invalid', 'true');
    control.focus();
    track('error_validation');
  }

  form.addEventListener('submit', async event => {
    event.preventDefault();
    if (!waitlistTarget || form.hasAttribute('aria-busy')) return;
    const resend = event.submitter === resendBtn;
    if (!resend) track('cta');
    const email = emailInput.value.trim();
    const business = !resend && type === 'business';
    if (business && restaurant.value.trim().length < 2) return invalid(restaurant, 'errName');
    if (!isValidEmail(email)) return invalid(emailInput, email ? 'errInvalidEmail' : 'errEmptyEmail');
    if (business && !city.value) return invalid(city, 'errCity');

    const route = resend ? 'resend' : type;
    const key = type + ':' + email.toLowerCase();
    if (inFlight.has(key)) {
      inFlight.get(key).add(status);
      return setBanner(status, 'pending', 'submitting');
    }
    const cooldown = cooldowns.get(route);
    if (cooldown?.until > Date.now()) return setBanner(status, 'error', cooldown.message);
    if (!resend && lastAccepted.get(key) > Date.now()) return setBanner(status, 'success', 'accepted');
    inFlight.set(key, new Set());
    setSubmissionState(form, submitBtn, resendBtn, resend ? resendBtn : submitBtn);
    try {
      const payload = resend ? { email, type } : {
        email, locale: currentLocale, consent: true, source, campaign,
        honeypot: document.getElementById(prefix + '-hp').value,
        ...(business ? {restaurantName: restaurant.value.trim(), city: city.value} : {}),
      };
      await postProtected(form, 'waitlist_' + route, '/api/waitlist/' + route, payload, status);
      if (!resend) {
        lastAccepted.set(key, Date.now() + 60000);
        setTimeout(() => lastAccepted.delete(key), 60000);
      }
      setBanner(status, 'success', resend ? 'resendSuccess' : 'accepted');
    } catch (error) {
      const message = signupError(error, business ? 'errRequiredFields' : 'errInvalidEmail');
      if (error.retryAfter) cooldowns.set(route, { until: Date.now() + error.retryAfter * 1000, message });
      setBanner(status, 'error', message);
      track(errorCategory(message));
    } finally {
      for (const waiting of inFlight.get(key)) {
        if (waiting.dataset.messageKey === 'submitting' && waiting.closest('form')
          .querySelector('input[type=email]').value.trim().toLowerCase() === email.toLowerCase()) {
          setBanner(waiting, status.classList.contains('is-error') ? 'error' : 'success', status.dataset.messageKey);
        }
      }
      inFlight.delete(key);
      setSubmissionState(form, submitBtn, resendBtn, null);
    }
  });
}

function setupPreview() {
  const labels = {explore:'previewAlt', places:'placesAlt', story:'storyAlt'};
  const controls = document.querySelectorAll('[data-preview]');
  const image = document.querySelector('.phone-screen img');
  const announcement = document.querySelector('.preview-announcement [role="status"]');
  const errorMessage = document.getElementById('preview-error');
  let sequence = 0;
  let fade;

  function announce(key) {
    announcement.dataset.messageKey = key;
    announcement.textContent = t(key);
  }

  for (const control of controls) control.addEventListener('click', async () => {
    const id = ++sequence;
    const key = control.dataset.preview;
    const asset = '/assets/' + key + '-v5.webp';
    if (!errorMessage.hidden) {
      errorMessage.hidden = true;
      announce(image.dataset.i18nAlt);
    }
    if (image.getAttribute('src') === asset && image.naturalWidth) return;
    track('preview');
    const next = new Image();
    next.src = asset;
    try {
      await next.decode();
      if (id !== sequence) return;
      image.src = asset;
      image.dataset.i18nAlt = labels[key];
      image.alt = t(labels[key]);
      announce(labels[key]);
      for (const button of controls) button.setAttribute('aria-pressed', String(button === control));
      fade?.cancel();
      const {top, bottom} = image.getBoundingClientRect();
      if (!document.hidden && bottom > 0 && top < innerHeight &&
          matchMedia('(prefers-reduced-motion: no-preference)').matches) {
        fade = image.animate?.([{opacity:.78}, {opacity:1}], {duration:200, easing:'ease-out'});
      }
    } catch {
      if (id !== sequence) return;
      errorMessage.hidden = false;
      announce('previewFailed');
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

  function updateVisibility() {
    document.documentElement.classList.toggle('motion-paused', document.hidden);
  }

  function startPhoneMotion() {
    if (previewReady && phoneVisible && preference.matches) frame.classList.add('is-entering');
  }

  function finishPhoneMotion(event) {
    if (event.animationName !== 'phone-arrive') return;
    observer.unobserve(frame);
    frame.classList.remove('is-entering', 'motion-paused');
    frame.removeEventListener('animationend', finishPhoneMotion);
  }

  const observer = new IntersectionObserver(entries => {
    for (const { target, intersectionRatio } of entries) {
      const visible = intersectionRatio >= threshold;
      if (target === frame) {
        phoneVisible = visible;
        frame.classList.toggle('motion-paused', !visible);
        startPhoneMotion();
      } else if (visible) {
        target.classList.remove('motion-paused');
        if (target.classList.contains('is-revealing')) continue;
        target.classList.add('is-revealing');
        target.addEventListener('animationend', () => {
          observer.unobserve(target);
          target.classList.remove('is-revealing', 'motion-paused');
        }, { once: true });
      } else if (target.classList.contains('is-revealing')) {
        target.classList.add('motion-paused');
      }
    }
  }, { threshold });

  sections.forEach(section => observer.observe(section));
  if (frame) {
    const screenshot = frame.querySelector('.phone-screen img');
    screenshot?.decode?.().then(() => {
      previewReady = true;
      startPhoneMotion();
    }).catch(() => { /* The preview stays static if the image is unavailable. */ });
    observer.observe(frame);
    frame.addEventListener('animationend', finishPhoneMotion);
    document.addEventListener('visibilitychange', updateVisibility);
    updateVisibility();
  }
  preference.addEventListener?.('change', () => {
    observer.disconnect();
    phoneVisible = false;
    frame?.classList.remove('is-entering', 'motion-paused');
    frame?.removeEventListener('animationend', finishPhoneMotion);

    document.removeEventListener('visibilitychange', updateVisibility);
    document.documentElement.classList.remove('motion-paused');
    sections.forEach(section => section.classList.remove('is-revealing', 'motion-paused'));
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
    try { history.replaceState(null, '', url); } catch { /* Keep typed data in restricted browsers. */ }
    applyTranslations();
    track('language');
  });

  startGrowth();
  document.querySelectorAll('a[href="#signup"]').forEach(link => {
    link.addEventListener('click', () => track('cta'));
  });
  setupSignup('hero-waitlist-form', 'hero', 'consumer', 'website_hero');
  setupSignup('closing-waitlist-form', 'closing', 'consumer', 'website_closing');
  setupSignup('business-form', 'biz', 'business', 'website_business');
  setupPreview();
  setupPageMotion();
  for (const retry of document.querySelectorAll('[data-waitlist-retry]')) {
    retry.addEventListener('click', () => void checkWaitlistAvailability());
  }
  void checkWaitlistAvailability();
});
