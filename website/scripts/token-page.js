import { getWaitlistTarget, SITE_CONFIG } from './config.js?v=6';

const localeKey = 'dishcrave.website.locale';

export function readLinkToken(url) {
  const fragment = new URLSearchParams(url.hash.slice(1));
  const token = fragment.get('token') ?? url.searchParams.get('token') ?? '';
  const containsToken = fragment.has('token') || url.searchParams.has('token');
  if (containsToken) {
    fragment.delete('token');
    url.hash = fragment.toString();
    url.searchParams.delete('token');
  }
  return { token: /^[a-f0-9]{64}$/.test(token) ? token : null, containsToken };
}

function readAndScrubToken(url) {
  const { token, containsToken } = readLinkToken(url);
  if (containsToken) {
    // Removing the token affects address history only. Consent is changed by
    // an explicit POST after the visitor takes action.
    try { history.replaceState(null, '', url); } catch { /* Keep the link usable in restricted browsers. */ }
  }
  return { token, containsToken };
}

export function setupTokenPage({ endpoint, successKey, copy, afterConfirmation }) {
  const url = new URL(window.location.href);
  const requestedLocale = url.searchParams.get('lang');
  let { token } = readAndScrubToken(url);
  let storedLocale;
  try { storedLocale = localStorage.getItem(localeKey); } catch { /* Storage may be disabled. */ }
  let locale = ['ar', 'en'].includes(requestedLocale)
    ? requestedLocale
    : ['ar', 'en'].includes(storedLocale)
      ? storedLocale
      : navigator.language?.startsWith('ar') ? 'ar' : 'en';
  let state = token ? 'ready' : 'bad';
  let activeRequest;
  let confirmation;
  // The optional URL hint only selects recovery navigation. It never authorizes profile changes.
  const businessLink = url.searchParams.get('type') === 'business';
  const action = document.getElementById('token-action');
  const consent = document.getElementById('token-consent');
  const language = document.getElementById('lang-btn');
  const home = document.getElementById('home-link');
  const feedback = document.getElementById('token-feedback');

  function render() {
    const text = copy[locale];
    document.documentElement.lang = locale;
    document.documentElement.dir = locale === 'ar' ? 'rtl' : 'ltr';
    language.textContent = text.lang;
    language.lang = locale === 'ar' ? 'en' : 'ar';
    const canRequestAnother = successKey === 'confirmed' && ['bad', 'expired', 'inactive'].includes(state);
    home.textContent = canRequestAnother ? state === 'inactive' ? text.inactiveHome : text.requestLink : text.home;
    const homeUrl = locale === 'ar' ? '/ar/?lang=ar' : '/?lang=en';
    home.href = canRequestAnother ? homeUrl + (businessLink ? '#business' : '#signup') : homeUrl;
    home.classList.toggle('btn-primary', canRequestAnother);
    home.classList.toggle('btn-secondary', !canRequestAnother);
    document.title = text[state + 'Title'] + ' | Dishcrave';
    document.getElementById('title').textContent = text[state + 'Title'];
    document.getElementById('message').textContent = text[state + 'Msg'];
    if (state === 'ready' && businessLink && text.businessMsg) {
      document.getElementById('message').textContent = text.businessMsg;
    }
    feedback?.setAttribute('data-state', state);
    action.hidden = !['ready', 'error', 'loading'].includes(state);
    action.disabled = state === 'loading';
    action.textContent = state === 'error' ? text.retry : text.action;
    action.setAttribute('aria-busy', String(state === 'loading'));
    if (consent) {
      consent.parentElement.hidden = action.hidden;
      consent.disabled = action.disabled;
      document.getElementById('token-consent-copy').textContent = text.consent;
    }
    afterConfirmation?.(confirmation, locale);
  }

  language.addEventListener('click', () => {
    locale = locale === 'en' ? 'ar' : 'en';
    try { localStorage.setItem(localeKey, locale); } catch { /* Keep the session choice. */ }
    render();
  });

  window.addEventListener('hashchange', () => {
    const next = readAndScrubToken(new URL(window.location.href));
    if (!next.containsToken) return;
    activeRequest?.abort();
    activeRequest = null;
    confirmation = undefined;
    token = next.token;
    if (consent) consent.checked = false;
    state = token ? 'ready' : 'bad';
    render();
  });

  action.addEventListener('click', async () => {
    if (!token || !['ready', 'error'].includes(state)) return;
    const target = getWaitlistTarget();
    if (!target) {
      state = 'error';
      render();
      return;
    }
    state = 'loading';
    render();
    const controller = new AbortController();
    activeRequest = controller;
    const timer = setTimeout(() => controller.abort(), SITE_CONFIG.requestTimeoutMs);
    try {
      const response = await fetch(`${target.apiOrigin}${endpoint}`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(consent ? { token, marketingConsent: consent.checked } : { token }),
        signal: controller.signal,
        credentials: 'omit',
        redirect: 'error',
        referrerPolicy: 'no-referrer',
        cache: 'no-store',
      });
      const data = await response.json().catch(() => null);
      if (activeRequest !== controller) return;
      if (response.ok && data?.[successKey] === true) {
        state = 'ok';
        token = null;
        if (successKey === 'confirmed') confirmation = data;
      }
      else if (response.status === 409 && data?.error === 'token_used') state = 'used';
      else if (response.status === 409 && data?.error === 'token_unsubscribed' && successKey === 'confirmed') state = 'inactive';
      else if (response.status === 410 && data?.error === 'token_expired' && successKey === 'confirmed') state = 'expired';
      else if ([400, 404, 410].includes(response.status) &&
          ['token_invalid', 'token_expired', 'invalid_input'].includes(data?.error)) state = 'bad';
      else state = 'error';
    } catch {
      if (activeRequest === controller) state = 'error';
    } finally {
      clearTimeout(timer);
      if (activeRequest === controller) {
        activeRequest = null;
        render();
      }
    }
  });
  render();
}
