const encoder = new TextEncoder();
const minute = 60_000;
const day = 24 * 60 * minute;
const maxBody = 16 * 1024;
const dummyToken = 'XXXX.DUMMY.TOKEN.XXXX';
const isTestSecret = value => /^[123]x0{20,}AA$/.test(value ?? '');
const isLoopback = hostname => hostname === '127.0.0.1' || hostname === 'localhost';
const isPrivateSecret = value => typeof value === 'string' && value.length >= 32;

export class ApiError extends Error {
  constructor(status, code, retryAfter) {
    super(code);
    this.status = status;
    this.retryAfter = retryAfter;
  }
}

export function allowedOrigin(request, env) {
  const origin = request.headers.get('Origin');
  if (!origin) return null;
  if (env.WAITLIST_ALLOWED_ORIGINS?.split(',').map(item => item.trim()).includes(origin) !== true) return null;
  try {
    const url = new URL(origin);
    if (url.origin !== origin) return null;
    return url.protocol === 'https:' || isLocal(request, env, origin) ? origin : null;
  } catch {
    return null;
  }
}

function isLocal(request, env, origin) {
  if (env.WAITLIST_MODE !== 'local') return false;
  const worker = new URL(request.url);
  const site = new URL(origin);
  return worker.protocol === 'http:' && isLoopback(worker.hostname) &&
    site.protocol === 'http:' && isLoopback(site.hostname);
}

export function safeSiteUrl(env) {
  const site = new URL(env.WAITLIST_SITE_URL);
  if (site.href !== `${site.origin}/` || site.username || site.password ||
      (site.protocol !== 'https:' && !(env.WAITLIST_MODE === 'local' &&
        site.protocol === 'http:' && isLoopback(site.hostname)))) {
    throw new ApiError(503, 'registration_unavailable');
  }
  return site;
}

function admissionCap(env) {
  const value = env.WAITLIST_ADMISSION_LIMIT ?? (env.WAITLIST_MODE === 'local' ? '500' : '');
  if (!/^\d+$/.test(String(value))) return null;
  const cap = Number(value);
  return Number.isInteger(cap) && cap >= 1 && cap <= 500 ? cap : null;
}

export function admissionsEnabled(request, env, origin) {
  if (env.WAITLIST_ADMISSIONS_ENABLED !== 'true' || !env.DB ||
      admissionCap(env) === null ||
      !isPrivateSecret(env.TOKEN_SIGNING_SECRET) ||
      !isPrivateSecret(env.RATE_LIMIT_SECRET) ||
      env.TOKEN_SIGNING_SECRET === env.RATE_LIMIT_SECRET ||
      !env.TURNSTILE_SECRET_KEY ||
      typeof env.WAITLIST_CONSENT_VERSION !== 'string' ||
      !/^[a-zA-Z0-9._-]{1,64}$/.test(env.WAITLIST_CONSENT_VERSION)) return false;
  const requestUrl = new URL(request.url);
  if (isTestSecret(env.TURNSTILE_SECRET_KEY) &&
      !(env.WAITLIST_MODE === 'local' && requestUrl.protocol === 'http:' &&
        isLoopback(requestUrl.hostname) && (!origin || isLocal(request, env, origin)))) return false;
  if (!/^(?:local|production|staging)$/.test(env.WAITLIST_MODE ?? '')) return false;
  try {
    safeSiteUrl(env);
    return true;
  } catch {
    return false;
  }
}

export async function readJson(request) {
  if (request.headers.get('Content-Type')?.split(';', 1)[0]?.trim().toLowerCase() !== 'application/json') {
    throw new ApiError(415, 'unsupported_media_type');
  }
  const length = request.headers.get('Content-Length');
  if (length !== null && (!/^\d+$/.test(length) || Number(length) > maxBody)) {
    throw new ApiError(413, 'payload_too_large');
  }
  if (!request.body) throw new ApiError(400, 'malformed_json');

  const input = new Uint8Array(maxBody);
  const reader = request.body.getReader();
  let used = 0;
  try {
    while (true) {
      const {done, value} = await reader.read();
      if (done) break;
      if (used + value.length > maxBody) {
        await reader.cancel();
        throw new ApiError(413, 'payload_too_large');
      }
      input.set(value, used);
      used += value.length;
    }
    const body = JSON.parse(new TextDecoder('utf-8', {fatal: true}).decode(input.subarray(0, used)));
    if (body === null || typeof body !== 'object' || Array.isArray(body)) throw new Error();
    return body;
  } catch (error) {
    if (error instanceof ApiError) throw error;
    throw new ApiError(400, 'malformed_json');
  } finally {
    reader.releaseLock();
  }
}

export function randomToken() {
  return bytesToHex(crypto.getRandomValues(new Uint8Array(32)));
}

function bytesToHex(bytes) {
  return Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
}

export async function tokenDigest(token) {
  return bytesToHex(new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(token))));
}

async function rateDigest(secret, text) {
  const key = await crypto.subtle.importKey('raw', encoder.encode(secret),
    {name: 'HMAC', hash: 'SHA-256'}, false, ['sign']);
  return bytesToHex(new Uint8Array(await crypto.subtle.sign('HMAC', key, encoder.encode(text))));
}

export function clientIp(request, env) {
  const ip = request.headers.get('CF-Connecting-IP');
  if (ip && /^[\da-f.:]{3,45}$/i.test(ip)) return ip;
  const url = new URL(request.url);
  if (env.WAITLIST_MODE === 'local' && url.protocol === 'http:' && isLoopback(url.hostname)) {
    return '127.0.0.1';
  }
  throw new ApiError(503, 'service_unavailable');
}

export async function edgeLimit(env, ip, now, scope) {
  // Protect all database-backed routes, including token actions and health.
  // A missing or broken deployment binding must not silently remove protection.
  if (typeof env.REQUEST_LIMITER?.limit !== 'function') throw new ApiError(503, 'service_unavailable');
  if (!isPrivateSecret(env.RATE_LIMIT_SECRET)) throw new ApiError(503, 'service_unavailable');
  const bucket = await rateDigest(env.RATE_LIMIT_SECRET, `edge:${scope}:${Math.floor(now / day)}:${ip}`);
  const result = await env.REQUEST_LIMITER.limit({key: bucket});
  if (typeof result?.success !== 'boolean') throw new ApiError(503, 'service_unavailable');
  if (!result?.success) throw new ApiError(429, 'rate_limited', 60);
}

export async function verifyTurnstile(request, env, origin, token, action, ip, now) {
  if (typeof token !== 'string' || !token || token.length > 2048) {
    throw new ApiError(400, 'turnstile_required');
  }
  let result;
  try {
    const response = await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify', {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({secret: env.TURNSTILE_SECRET_KEY, response: token, remoteip: ip}),
      redirect: 'manual',
      signal: AbortSignal.timeout(5000),
    });
    if (!response.ok) throw new Error();
    result = await response.json();
  } catch {
    throw new ApiError(503, 'turnstile_unavailable');
  }
  if (result?.['error-codes']?.some?.(value =>
    ['missing-input-secret', 'invalid-input-secret', 'internal-error'].includes(value))) {
    throw new ApiError(503, 'turnstile_unavailable');
  }
  if (result?.success !== true) throw new ApiError(400, 'turnstile_invalid');

  // Cloudflare's published dummy credentials return example.com and omit action.
  // Dummy credentials can only pass the loopback development worker above.
  if (isTestSecret(env.TURNSTILE_SECRET_KEY) && isLocal(request, env, origin) &&
      token === dummyToken && result.hostname === 'example.com' && result.action === undefined) return;

  const age = now - Date.parse(result.challenge_ts);
  if (result.hostname !== new URL(origin).hostname || result.action !== action ||
      !Number.isFinite(age) || age < -30_000 || age > 5 * minute) {
    throw new ApiError(400, 'turnstile_invalid');
  }
}

async function countBelow(db, scope, bucket, start, duration, cap) {
  const row = await db.prepare(`
    INSERT INTO waitlist_rate_limits (scope, bucket, starts_at, expires_at, hits)
    VALUES (?, ?, ?, ?, 1)
    ON CONFLICT (scope, bucket, starts_at) DO UPDATE SET hits = hits + 1 WHERE hits < ?
    RETURNING hits
  `).bind(scope, bucket, start, start + duration, cap).first();
  return row !== null;
}

export async function enforceAdmissionLimit(env, ip, now) {
  const global = admissionCap(env);
  if (global === null) throw new ApiError(503, 'registration_unavailable');
  const bucket = await rateDigest(env.RATE_LIMIT_SECRET, `admission:${Math.floor(now / day)}:${ip}`);
  // Count bot-verified requests conservatively, including duplicates and resends.
  // The independently configured provider attempt budgets still apply.
  const minuteStart = now - (now % minute);
  const dailyStart = now - (now % day);
  if (!await countBelow(env.DB, 'admission_ip', bucket, minuteStart, minute, 8)) {
    throw new ApiError(429, 'rate_limited', Math.ceil((minuteStart + minute - now) / 1000));
  }
  if (!await countBelow(env.DB, 'admission_global', 'all', dailyStart, day, global)) {
    throw new ApiError(429, 'quota_exhausted', Math.ceil((dailyStart + day - now) / 1000));
  }
}

export async function cleanTemporaryRecords(db, now) {
  await db.batch([
    db.prepare(`
      DELETE FROM waitlist_tokens WHERE hash IN (
        SELECT hash FROM waitlist_tokens WHERE expires_at < ? ORDER BY expires_at LIMIT 100
      )
    `).bind(now - 7 * day),
    db.prepare(`
      DELETE FROM waitlist_rate_limits WHERE (scope, bucket, starts_at) IN (
        SELECT scope, bucket, starts_at FROM waitlist_rate_limits WHERE expires_at < ? ORDER BY expires_at LIMIT 100
      )
    `).bind(now - day),
  ]);
}
