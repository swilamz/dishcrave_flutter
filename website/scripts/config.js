import { REMOTE_WAITLIST_TARGETS } from './waitlist-targets.js?v=6';

const loopback = new Set(['127.0.0.1', 'localhost', '[::1]']);
// Public widget identifier, visible on the existing website. Rotate in lockstep with Hosting.
export function validWidget(mode, siteKey) {
  const production = '0x4AAAAAAGdRsKlDYmZklON7';
  return mode === 'production' ? siteKey === production :
    mode === 'staging' && /^0x4[A-Za-z0-9_-]{21}$/.test(siteKey) && siteKey !== production;
}

export function remoteOrigin(origin) {
  if (['https://dishcrave.online', 'https://dishcrave-online.web.app',
      'https://dishcrave-online.firebaseapp.com'].includes(origin)) {
    return 'https://dishcrave-waitlist.abdoswilam79.workers.dev';
  }
  if (/^https:\/\/dishcrave-online--[a-z0-9-]+\.web\.app$/.test(origin)) {
    return 'https://dishcrave-waitlist-staging.abdoswilam79.workers.dev';
  }
  return null;
}

// The loopback override is only used by the local preview and browser tests.
// Remote builds may connect only to the Worker configured for that site origin.
export function resolveWaitlistTarget(location, localTarget) {
  if (!location) return null;
  const local = loopback.has(location.hostname);
  const target = local ? localTarget : REMOTE_WAITLIST_TARGETS[location.origin];
  if (typeof target?.apiOrigin !== 'string' ||
      !/^[A-Za-z0-9_-]{20,128}$/.test(target.turnstileSiteKey ?? '')) return null;
  let api;
  try { api = new URL(target.apiOrigin); } catch { return null; }
  if (api.username || api.password || api.pathname !== '/' || api.search || api.hash) return null;
  if (local) {
    if (!loopback.has(api.hostname) || !['http:', 'https:'].includes(api.protocol)) return null;
  } else if (location.protocol !== 'https:' || api.protocol !== 'https:' || api.port ||
    api.origin !== remoteOrigin(location.origin) ||
    !validWidget(location.hostname.includes('--') ? 'staging' : 'production', target.turnstileSiteKey)) return null;
  return { apiOrigin: api.origin, turnstileSiteKey: target.turnstileSiteKey };
}

export function getWaitlistTarget() {
  if (typeof window === 'undefined') return null;
  return resolveWaitlistTarget(window.location, window.DISHCRAVE_WAITLIST_PREVIEW);
}

export const SITE_CONFIG = Object.freeze({ requestTimeoutMs: 15000 });
