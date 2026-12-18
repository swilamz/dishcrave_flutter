import { getWaitlistTarget } from './config.js?v=6';

const sources = new Set(['whatsapp', 'instagram', 'facebook', 'restaurant_community', 'startup_community', 'other', 'direct']);
const actions = new Set(['landing', 'cta', 'consumer_start', 'business_start', 'language', 'preview',
  'share_whatsapp', 'share_copy', 'share_native', 'error_validation', 'error_network', 'error_limit',
  'error_security', 'error_service']);
const home = 'https://dishcrave.online/';

export function campaignFrom(search) {
  const params = new URLSearchParams(search);
  const value = params.get('utm_source') ?? params.get('campaign');
  return sources.has(value) ? value : 'direct';
}

function optedOut() {
  return globalThis.navigator?.globalPrivacyControl || globalThis.navigator?.doNotTrack === '1';
}

export const campaign = optedOut() ? 'direct' : campaignFrom(globalThis.location?.search);
const observed = new Set();

// Optional first-party counters. Never forward location, form values or link credentials.
export function track(event) {
  try {
    if (!actions.has(event) || optedOut() || observed.has(event)) return;
    const target = getWaitlistTarget();
    if (!target) return;
    observed.add(event);
    const locale = document.documentElement.lang === 'ar' ? 'ar' : 'en';
    void fetch(target.apiOrigin + '/api/waitlist/events', {
      method: 'POST', headers: {'Content-Type':'application/json'},
      credentials: 'omit', referrerPolicy: 'no-referrer', redirect: 'error',
      keepalive: true, body: JSON.stringify({event, locale, campaign}),
    }).catch(() => {});
  } catch { /* Registration works even if measurement is disabled. */ }
}

export function initSharing({message, copied, failed}) {
  const status = document.querySelector('[data-share-status]');
  status.textContent = '';
  for (const button of document.querySelectorAll('[data-share]')) {
    const action = button.dataset.share;
    if (action === 'native') button.hidden = typeof navigator.share !== 'function';
    button.onclick = async () => {
      status.textContent = '';
      track('share_' + action);
      try {
        if (action === 'copy') {
          await navigator.clipboard.writeText(home);
          status.textContent = copied;
        } else if (action === 'native') {
          await navigator.share({text: message, url: home});
        } else if (action === 'whatsapp') {
          const url = new URL('https://wa.me/');
          url.searchParams.set('text', message + ' ' + home + '?utm_source=whatsapp');
          window.open(url.href, '_blank', 'noopener,noreferrer');
        }
      } catch (error) {
        if (error?.name !== 'AbortError') status.textContent = failed + ' ' + home;
      }
    };
  }
}
