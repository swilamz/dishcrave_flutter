import { REMOTE_WAITLIST_TARGETS } from './waitlist-targets.js?v=cf1';

const loopback = new Set(['127.0.0.1', 'localhost', '[::1]']);
const workerHost = /^[a-z0-9-]+\.[a-z0-9-]+\.workers\.dev$/;
const testSiteKey = /^[123]x0{20}[A-Z]{2}$/;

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
    !workerHost.test(api.hostname) || testSiteKey.test(target.turnstileSiteKey)) return null;
  return { apiOrigin: api.origin, turnstileSiteKey: target.turnstileSiteKey };
}

export function getWaitlistTarget() {
  if (typeof window === 'undefined') return null;
  return resolveWaitlistTarget(window.location, window.DISHCRAVE_WAITLIST_PREVIEW);
}

export const SITE_CONFIG = Object.freeze({ requestTimeoutMs: 15000 });
