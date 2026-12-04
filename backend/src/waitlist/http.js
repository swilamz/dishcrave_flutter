import express from 'express';
import { checkRateLimit } from './rate_limit.js';
import {
  confirmWaitlistToken,
  registerBusiness,
  registerConsumer,
  unsubscribeWaitlistToken,
  updateConsumerOptionalProfile,
  WaitlistError,
} from './service.js';

export const WAITLIST_ORIGINS = [
  'https://dishcrave.online',
  'https://www.dishcrave.online',
  'https://dishcrave-app.web.app',
  'https://dishcrave-app.firebaseapp.com',
  'https://dishcrave-online.web.app',
  'https://dishcrave-online.firebaseapp.com',
];

export function resolveAllowedOrigins(env = process.env) {
  const configured = (env.WAITLIST_ALLOWED_ORIGINS || '')
    .split(',')
    .map(v => v.trim())
    .filter(Boolean);
  return new Set(configured.length ? configured : WAITLIST_ORIGINS);
}

export function isOriginAllowed(origin, env = process.env) {
  if (!origin) return false;
  const allowed = resolveAllowedOrigins(env);
  if (allowed.has(origin)) return true;
  if (env.NODE_ENV !== 'production') {
    return /^http:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/.test(origin);
  }
  return false;
}

export function createWaitlistRouter(db, { env = process.env, now = Date.now, admissionsReady = () => env.NODE_ENV !== 'production' } = {}) {
  const app = express();
  app.disable('x-powered-by');
  app.set('trust proxy', 1);

  // Strict security headers on all API responses
  app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Referrer-Policy', 'no-referrer');

    const origin = req.headers.origin;
    if (origin && isOriginAllowed(origin, env)) {
      res.setHeader('Access-Control-Allow-Origin', origin);
      res.setHeader('Vary', 'Origin');
      res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
      res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
      res.setHeader('Access-Control-Max-Age', '3600');
    }

    if (req.method === 'OPTIONS') {
      if (origin && !isOriginAllowed(origin, env)) {
        return res.status(403).json({ error: 'origin_not_allowed' });
      }
      return res.status(204).end();
    }
    return next();
  });

  // Strict 16 KB JSON body limit
  app.use(express.json({ limit: '16kb', strict: true }));

  app.use((err, _req, res, next) => {
    if (err?.type === 'entity.too.large') {
      return res.status(413).json({ error: 'payload_too_large', message: 'Request payload is too large.' });
    }
    if (err instanceof SyntaxError && 'body' in err) {
      return res.status(400).json({ error: 'malformed_json', message: 'Invalid JSON request.' });
    }
    return next(err);
  });

  async function enforceRateLimit(req, res, scope, maxRequests) {
    const clientIp = req.ip || req.headers['x-forwarded-for']?.split(',')[0]?.trim() || 'unknown';
    const result = await checkRateLimit(db, { scope, clientIp, maxRequests, windowMs: 60_000, now });
    if (!result.allowed) {
      res.setHeader('Retry-After', String(result.retryAfterSeconds));
      res.status(429).json({
        error: 'rate_limited',
        message: 'Too many requests. Please try again in a moment.',
      });
      return false;
    }
    return true;
  }

  function handleError(res, error) {
    if (error instanceof WaitlistError) {
      return res.status(error.status).json({ error: error.code, message: error.message });
    }
    return res.status(503).json({
      error: 'service_unavailable',
      message: 'Waitlist is temporarily unavailable. Please try again.',
    });
  }

  // Keep token redemption and opt-out available during a registration pause.
  function ready() {
    try { return admissionsReady() === true; } catch { return false; }
  }
  function requireAdmissions(_req, res, next) {
    if (ready()) return next();
    return res.status(503).json({ error: 'registration_unavailable' });
  }
  app.get('/api/waitlist/health', (_req, res) => {
    const ok = ready();
    res.status(ok ? 200 : 503).json({ ok, service: 'dishcrave-waitlist' });
  });

  app.post('/api/waitlist/consumer', requireAdmissions, async (req, res) => {
    try {
      if (!(await enforceRateLimit(req, res, 'consumer_reg', 10))) return;
      const result = await registerConsumer(db, req.body, { now });
      res.status(200).json(result);
    } catch (error) {
      handleError(res, error);
    }
  });

  app.post('/api/waitlist/consumer/profile', async (req, res) => {
    try {
      if (!(await enforceRateLimit(req, res, 'consumer_profile', 12))) return;
      const result = await updateConsumerOptionalProfile(db, req.body, { now });
      res.status(200).json(result);
    } catch (error) {
      handleError(res, error);
    }
  });

  app.post('/api/waitlist/business', requireAdmissions, async (req, res) => {
    try {
      if (!(await enforceRateLimit(req, res, 'business_reg', 8))) return;
      const result = await registerBusiness(db, req.body, { now });
      res.status(200).json(result);
    } catch (error) {
      handleError(res, error);
    }
  });

  app.post('/api/waitlist/confirm', async (req, res) => {
    try {
      if (!(await enforceRateLimit(req, res, 'confirm', 20))) return;
      const result = await confirmWaitlistToken(db, req.body, { now });
      res.status(200).json(result);
    } catch (error) {
      handleError(res, error);
    }
  });

  app.post('/api/waitlist/unsubscribe', async (req, res) => {
    try {
      if (!(await enforceRateLimit(req, res, 'unsubscribe', 20))) return;
      const result = await unsubscribeWaitlistToken(db, req.body);
      res.status(200).json(result);
    } catch (error) {
      handleError(res, error);
    }
  });

  return app;
}
