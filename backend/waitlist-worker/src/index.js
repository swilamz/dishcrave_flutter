import { drainOutbox, emailConfigurationReady } from './email.js';
import { drainOwnerAlerts, ownerAlertsEnabled } from './owner-alerts.js';
import { handleTelegramCommand, registerTelegramWebhook, telegramWebhookPath } from './telegram-commands.js';
import {
  admissionsEnabled, allowedEnvironment, allowedOrigin, ApiError, cleanTemporaryRecords, clientIp, edgeLimit,
  enforceAdmissionLimit, readJson, recordEvent, safeSiteUrl, verifyTurnstile,
} from './security.js';
import { confirm, signup, unsubscribe, updateProfile } from './store.js';
import {
  businessFields, businessProfileFields, confirmationFields, consumerFields, eventFields, hexToken, profileFields, resendFields, tokenFields,
} from './validation.js';

const prefix = '/api/waitlist/';
const routes = new Map([
  ['/health', {name: 'health', methods: ['GET']}],
  [`${prefix}health`, {name: 'health', methods: ['GET']}],
  [`${prefix}consumer`, {name: 'consumer', methods: ['POST'], schema: consumerFields, action: 'waitlist_consumer'}],
  [`${prefix}business`, {name: 'business', methods: ['POST'], schema: businessFields, action: 'waitlist_business'}],
  [`${prefix}consumer/profile`, {name: 'profile', methods: ['POST'], schema: profileFields}],
  [`${prefix}business/profile`, {name: 'businessProfile', methods: ['POST'], schema: businessProfileFields}],
  [`${prefix}events`, {name: 'events', methods: ['POST'], schema: eventFields}],
  [`${prefix}confirm`, {name: 'confirm', methods: ['GET', 'POST'], schema: confirmationFields}],
  [`${prefix}unsubscribe`, {name: 'unsubscribe', methods: ['POST'], schema: tokenFields}],
  [`${prefix}resend`, {name: 'resend', methods: ['POST'], schema: resendFields, action: 'waitlist_resend'}],
]);

function renderHeaders(origin, requestId) {
  const headers = new Headers({
    'Cache-Control': 'private, no-store',
    'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'; base-uri 'none'",
    'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
    'Referrer-Policy': 'no-referrer',
    'X-Content-Type-Options': 'nosniff',
    'X-Request-Id': requestId,
    'Vary': 'Origin',
  });
  if (origin) {
    headers.set('Access-Control-Allow-Origin', origin);
    headers.set('Access-Control-Expose-Headers', 'Retry-After, X-Request-Id');
  }
  return headers;
}

function parseBody(route, input) {
  if (route.action && (typeof input.turnstileToken !== 'string' || input.turnstileToken.length === 0)) {
    throw new ApiError(400, 'turnstile_required');
  }
  if (route.action && route.name !== 'resend' && input.consent !== true) {
    throw new ApiError(400, 'consent_required');
  }
  const result = route.schema.safeParse(input);
  if (!result.success) throw new ApiError(400, 'invalid_input');
  return result.data;
}

function classify(error) {
  if (error instanceof ApiError) return error;
  // Surface free-tier limits without returning D1 or provider error text.
  if (/quota|exceeded.*(read|write|storage)|too many.*(read|write)/i.test(error?.message ?? '')) {
    return new ApiError(503, 'quota_exhausted');
  }
  return new ApiError(503, 'service_unavailable');
}

function ready(request, env, origin) {
  return admissionsEnabled(request,env,origin) &&
    (env.WAITLIST_MODE === 'local' || emailConfigurationReady(env));
}

async function health(env, request, origin, headers) {
  if (!ready(request, env, origin)) {
    return Response.json({ok: false, service: 'dishcrave-waitlist'}, {status: 503, headers});
  }
  try {
    await edgeLimit(env, clientIp(request, env), Date.now(), 'health');
  } catch (error) {
    if (error instanceof ApiError && error.status === 429) throw error;
    return Response.json({ok: false, service: 'dishcrave-waitlist'}, {status: 503, headers});
  }
  await env.DB.prepare(`
    SELECT EXISTS (SELECT 1 FROM waitlist_subscribers LIMIT 1),
      EXISTS (SELECT template_version FROM waitlist_email_outbox LIMIT 1),
      EXISTS (SELECT preferences_hash FROM waitlist_tokens LIMIT 1),
      EXISTS (SELECT 1 FROM waitlist_consent_history LIMIT 1)
  `).first();
  return Response.json({ok: true, service: 'dishcrave-waitlist', contractVersion: 2}, {headers});
}

function confirmationPage(url, env, headers) {
  const token = url.searchParams.get('token') ?? '';
  if (token && !hexToken.test(token)) throw new ApiError(400, 'invalid_input');
  const location = new URL('/confirm/', safeSiteUrl(env));
  const lang = url.searchParams.get('lang');
  if (lang === 'ar' || lang === 'en') location.searchParams.set('lang', lang);
  if (token) location.hash = new URLSearchParams({token}).toString();
  headers.set('Location', location.toString());
  return new Response(null, {status: 303, headers});
}

async function handle(request, env, context) {
  const url = new URL(request.url);
  const route = routes.get(url.pathname);
  const requestId = crypto.randomUUID();
  const origin = allowedOrigin(request, env);
  const headers = renderHeaders(origin, requestId);

  try {
    if (url.pathname === telegramWebhookPath && allowedEnvironment(request,env)) {
      return await handleTelegramCommand(request,env);
    }
    if (route?.name !== 'health' && !allowedEnvironment(request,env)) throw new ApiError(403,'origin_not_allowed');
    if (!route) throw new ApiError(404, 'not_found');
    if (request.headers.has('Origin') && !origin) throw new ApiError(403, 'origin_not_allowed');
    if (request.method === 'OPTIONS') {
      const method = request.headers.get('Access-Control-Request-Method');
      const requested = (request.headers.get('Access-Control-Request-Headers') ?? '')
        .split(',').map(value => value.trim().toLowerCase()).filter(Boolean);
      if (!origin || !route.methods.includes(method) || requested.some(value => value !== 'content-type')) {
        throw new ApiError(403, 'origin_not_allowed');
      }
      headers.set('Access-Control-Allow-Methods', route.methods.join(', '));
      headers.set('Access-Control-Allow-Headers', 'Content-Type');
      headers.set('Access-Control-Max-Age', '600');
      return new Response(null, {status: 204, headers});
    }
    if (!route.methods.includes(request.method)) {
      headers.set('Allow', [...route.methods, 'OPTIONS'].join(', '));
      throw new ApiError(405, 'method_not_allowed');
    }

    if (route.name === 'health') return await health(env, request, origin, headers);
    if (route.name === 'confirm' && request.method === 'GET') return confirmationPage(url, env, headers);

    if (!origin) throw new ApiError(403, 'origin_not_allowed');
    if (!env.DB) throw new ApiError(503, 'service_unavailable');
    const now = Date.now();
    const ip = clientIp(request, env);
    await edgeLimit(env, ip, now, route.name);
    if (route.action && !ready(request, env, origin)) {
      throw new ApiError(503, 'registration_unavailable');
    }

    const data = parseBody(route, await readJson(request));
    if (route.name === 'events') {
      await recordEvent(env,data,now);
      return new Response(null,{status:204,headers});
    }
    if (route.action) {
      if (env.WAITLIST_MODE === 'staging' &&
          !env.WAITLIST_STAGING_RECIPIENTS?.split(',').includes(data.email)) {
        throw new ApiError(403, 'staging_recipient_required');
      }
      await verifyTurnstile(request, env, origin, data.turnstileToken, route.action, ip, now);

      const resend = route.name === 'resend';
      const type = resend ? data.type : route.name;
      // Keep the same statements and a short response floor for every
      // address. Never wait for provider delivery on an admission response.
      const until = Date.now() + 100 + crypto.getRandomValues(new Uint8Array(1))[0] % 40;
      await enforceAdmissionLimit(env,ip,now,data.email,type,resend);
      const {queuedJobId} = await signup(env.DB,env,type,data,{now,resend});
      const remaining = until - Date.now();
      if (remaining > 0) await new Promise(resolve => setTimeout(resolve,remaining));
      if (queuedJobId) context.waitUntil(runEmailDelivery(env, queuedJobId));
      return Response.json({accepted:true, confirmationRequired:true}, {headers});
    }

    let result;
    if (route.name === 'confirm') {
      const {ownerAlertId, ...confirmed} = await confirm(
        env.DB, data.token, now, data.marketingConsent, ownerAlertsEnabled(env),
      );
      result = confirmed;
      if (ownerAlertId) context.waitUntil(runOwnerAlerts(env, ownerAlertId));
    }
    if (route.name === 'unsubscribe') result = await unsubscribe(env.DB, data.token, now);
    if (route.name === 'profile') result = await updateProfile(env.DB,data,now,'consumer');
    if (route.name === 'businessProfile') result = await updateProfile(env.DB,data,now,'business');
    if (route.name !== 'profile') console.info({event: 'waitlist_updated', requestId, route: route.name});
    return Response.json(result, {headers});
  } catch (reason) {
    const error = classify(reason);
    if (error.retryAfter) headers.set('Retry-After', String(error.retryAfter));
    if (error.status >= 500 || error.status === 429 || error.message.startsWith('turnstile_')) {
      console.warn({event: 'waitlist_rejected', requestId, route: route?.name, status: error.status, code: error.message});
    }
    return Response.json({error: error.message}, {status: error.status, headers});
  }
}

async function runEmailDelivery(env, jobId = null) {
  const trigger = jobId === null ? 'scheduled' : 'signup';
  try {
    const result = await drainOutbox(env, {jobId});
    const metrics = Object.fromEntries(Object.entries(result)
      .filter(([, value]) => typeof value === 'number' || typeof value === 'boolean'));
    console.info({event: 'waitlist_email_run', trigger, ...metrics});
  } catch {
    console.warn({event: 'waitlist_email_run_failed', trigger});
  }
}

async function runOwnerAlerts(env, subscriberId = null) {
  try {
    await drainOwnerAlerts(env, {subscriberId});
  } catch {
    console.warn({event:'waitlist_owner_alert_dispatch_failed'});
  }
}

async function scheduled(controller, env, context) {
  context.waitUntil((async () => {
    await Promise.all([
      runEmailDelivery(env),
      runOwnerAlerts(env),
      registerTelegramWebhook(env).catch(() => {
        console.warn({event:'waitlist_telegram_webhook_registration_failed'});
      }),
    ]);
    // Recover mail every minute while retaining the original cleanup cadence.
    if (Math.floor(controller.scheduledTime / 60_000) % 5 !== 0) return;
    try {
      await cleanTemporaryRecords(env.DB, Date.now());
    } catch {
      console.warn({event: 'waitlist_cleanup_failed'});
    }
  })());
}

export default {fetch: handle, scheduled};
