import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, before, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { Miniflare } from 'miniflare';
import { deriveEmailToken } from '../src/email.js';
import worker from '../src/index.js';
import { tokenDigest } from '../src/security.js';

const origin = 'https://dishcrave.example';
const endpoint = 'https://worker.example';
const path = '/api/waitlist/';
const secret = 'synthetic-test-token-secret-at-least-32-characters';
const rateSecret = 'synthetic-test-rate-secret-at-least-32-characters';
const day = 24 * 60 * 60_000;
const ttl = 48 * 60 * 60_000;
const consentVersion = '2026-12-fixture';
let miniflare, db, verified, config;

const at = url => `${endpoint}${url.startsWith('/') ? url : `${path}${url}`}`;
const email = 'qa.+tag@example.test';
const consumer = {email: ' QA.+tag@EXAMPLE.TEST ', consent: true, marketingConsent: false};
const business = {
  email, consent: true, marketingConsent: true, restaurantName: 'Fixture Kitchen',
  contactName: 'Fixture Owner', city: 'Alexandria', locale: 'ar', role: 'owner',
  phone: '01001234567', branchCount: '4',
};

before(async () => {
  config = {
    WAITLIST_MODE: 'production',
    WAITLIST_ADMISSIONS_ENABLED: 'true',
    WAITLIST_ALLOWED_ORIGINS: origin,
    WAITLIST_SITE_URL: origin,
    WAITLIST_CONSENT_VERSION: consentVersion,
    WAITLIST_ADMISSION_LIMIT: '70',
    TURNSTILE_SECRET_KEY: 'synthetic-siteverify-secret-key-without-access',
    TOKEN_SIGNING_SECRET: secret,
    RATE_LIMIT_SECRET: rateSecret,
  };
  miniflare = new Miniflare({
    modules: true,
    compatibilityDate: '2026-08-06',
    scriptPath: fileURLToPath(new URL('../.wrangler/bundle/index.js', import.meta.url)),
    d1Databases: {DB: 'synthetic-api-test'},
    bindings: config,
    ratelimits: {REQUEST_LIMITER: {namespace_id: '10201', simple: {limit: 1000, period: 60}}},
    outboundService: async request => {
      assert.equal(request.url, 'https://challenges.cloudflare.com/turnstile/v0/siteverify');
      assert.equal(request.method, 'POST');
      const {secret: sentSecret, response, remoteip} = await request.json();
      assert.equal(sentSecret, config.TURNSTILE_SECRET_KEY);
      assert.match(remoteip, /^[\da-f.:]+$/i);
      const [action, state = 'ok'] = response.split(':');
      if (state === 'outage') return Response.json({}, {status: 500});
      if (state === 'redirect') return new Response(null, {status: 307, headers: {Location: 'https://redirect.example'}});
      if (state === 'invalid' || verified.has(response)) {
        return Response.json({success: false, 'error-codes': ['timeout-or-duplicate']});
      }
      verified.add(response);
      return Response.json({
        success: true,
        action: state === 'wrong-action' ? 'wrong' : action,
        hostname: state === 'wrong-host' ? 'outside.example' : 'dishcrave.example',
        challenge_ts: new Date(Date.now() - (state === 'expired' ? 10 * 60_000 : 0)).toISOString(),
      });
    },
  });
  db = await miniflare.getD1Database('DB');
  for (const name of ['0001_waitlist.sql', '0002_outbox.sql']) {
    const sql = await readFile(new URL(`../migrations/${name}`, import.meta.url), 'utf8');
    await db.batch(sql.split(';').map(part => part.trim()).filter(Boolean).map(part => db.prepare(part)));
  }
});

beforeEach(async () => {
  verified = new Set();
  await db.batch([
    db.prepare('DELETE FROM waitlist_subscribers'),
    db.prepare('DELETE FROM waitlist_rate_limits'),
    db.prepare('DELETE FROM waitlist_email_quota'),
  ]);
});
after(async () => { await miniflare?.dispose(); });

const request = (name, args = {}) => miniflare.dispatchFetch(at(name), args);
const post = (name, body, headers = {}) => request(name, {
  method: 'POST',
  headers: {Origin: origin, 'Content-Type': 'application/json', 'CF-Connecting-IP': '192.0.2.10', ...headers},
  body: JSON.stringify(body),
});

const enroll = (type = 'consumer', data = type === 'business' ? business : consumer, state = 'ok') =>
  post(type, {...data, turnstileToken: `waitlist_${type}:${state}:${crypto.randomUUID()}`});

const resend = () => post('resend', {email, type: 'consumer', turnstileToken: `waitlist_resend:ok:${crypto.randomUUID()}`});
const subscriber = (type = 'consumer') => db.prepare('SELECT * FROM waitlist_subscribers WHERE type = ?').bind(type).first();
const rows = table => db.prepare(`SELECT * FROM ${table}`).all().then(result => result.results);
async function reason(response, status, code) {
  assert.equal(response.status, status);
  assert.deepEqual(await response.json(), {error: code});
}
const tokensFor = async (row = null) => {
  const s = row ?? await subscriber();
  return {
    confirm: await deriveEmailToken(secret, 'confirm', s.confirmation_job_id),
    unsubscribe: await deriveEmailToken(secret, 'unsubscribe', s.confirmation_job_id),
  };
};

test('bundled Worker serves minimal health over HTTPS and enforces exact CORS', async () => {
  const health = await request('/health', {headers: {Origin: origin}});
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), {ok: true, service: 'dishcrave-waitlist'});
  assert.equal(health.headers.get('Access-Control-Allow-Origin'), origin);
  assert.match(health.headers.get('Cache-Control'), /no-store/);
  const opts = headers => request('consumer', {method: 'OPTIONS', headers});
  const preflight = await opts({Origin: origin, 'Access-Control-Request-Method': 'POST', 'Access-Control-Request-Headers': 'CONTENT-TYPE'});
  assert.equal(preflight.status, 204);
  assert.equal(preflight.headers.get('Access-Control-Allow-Methods'), 'POST');
  const denied = await opts({Origin: `${origin}.spoof.example`, 'Access-Control-Request-Method': 'POST'});
  assert.equal(denied.headers.has('Access-Control-Allow-Origin'), false);
  await reason(denied, 403, 'origin_not_allowed');
  await reason(await opts({Origin: origin, 'Access-Control-Request-Method': 'POST', 'Access-Control-Request-Headers': 'Authorization'}), 403, 'origin_not_allowed');
  await reason(await request('consumer', {method: 'POST', body: '{}'}), 403, 'origin_not_allowed');
  await reason(await request('/api/waitlist/admin/subscribers', {headers: {Origin: origin, Authorization: 'Bearer forged'}}), 404, 'not_found');
});

test('valid signup creates subscriber, consent, hashed tokens and outbox atomically', async () => {
  const response = await enroll();
  assert.equal(response.status, 200);
  const accepted = await response.json();
  assert.equal(accepted.accepted, true);
  assert.equal(accepted.confirmationRequired, true);
  assert.equal(accepted.emailStatus, 'delayed');
  assert.match(accepted.followUpToken, /^[a-f0-9]{64}$/);
  const row = await subscriber();
  assert.equal(row.normalized_email, email);
  assert.equal(row.status, 'pending_confirmation');
  assert.equal(row.consent_version, consentVersion);
  assert.equal(row.consent_at, row.created_at);
  assert.equal(row.marketing_consent, 0);
  assert.equal(row.confirmed_at, null);
  const [job] = await rows('waitlist_email_outbox');
  assert.equal(job.status, 'queued');
  assert.equal(job.id, row.confirmation_job_id);
  assert.equal(job.recipient_email, email);
  const secrets = [accepted.followUpToken, ...Object.values(await tokensFor(row))];
  const tokens = await rows('waitlist_tokens');
  assert.deepEqual(tokens.map(item => item.hash).sort(), (await Promise.all(secrets.map(tokenDigest))).sort());
  assert.ok(secrets.every(value => !JSON.stringify({tokens, job}).includes(value)));
});

test('signup starts background delivery before the cron and duplicate submissions do not schedule it', {timeout: 5000}, async (t) => {
  const providerReply = Promise.withResolvers();
  const background = [];
  const deliveries = [];
  const env = {
    ...config, DB: db, REQUEST_LIMITER: {limit: async () => ({success: true})},
    WAITLIST_EMAIL_FROM: 'Dishcrave <hello@dishcrave.example>', RESEND_API_KEY: 'fixture-only',
  };
  t.mock.method(globalThis, 'fetch', async (url, request) => {
    if (url === 'https://challenges.cloudflare.com/turnstile/v0/siteverify') {
      return Response.json({
        success: true, action: 'waitlist_consumer', hostname: 'dishcrave.example',
        challenge_ts: new Date().toISOString(),
      });
    }
    assert.equal(url, 'https://api.resend.com/emails');
    deliveries.push(JSON.parse(request.body).to);
    return providerReply.promise;
  });
  const submit = data => worker.fetch(new Request(at('consumer'), {
    method: 'POST',
    headers: {Origin: origin, 'Content-Type': 'application/json', 'CF-Connecting-IP': '192.0.2.10'},
    body: JSON.stringify({...data, turnstileToken: 'fixture'}),
  }), env, {waitUntil: promise => background.push(promise)});

  try {
    const response = await submit(consumer);
    assert.equal(response.status, 200);
    const body = await response.json();
    assert.equal(body.emailStatus, 'queued');
    assert.equal('queuedJobId' in body, false);
    assert.equal(background.length, 1);
  } finally {
    providerReply.resolve(Response.json({id: 'fixture-immediate-delivery'}));
    await Promise.all(background);
  }
  assert.deepEqual(deliveries, [[email]]);
  const [job] = await rows('waitlist_email_outbox');
  assert.equal(job.status, 'sent');
  assert.equal(job.provider_id, 'fixture-immediate-delivery');

  assert.equal((await submit(consumer)).status, 200);
  assert.equal((await submit({...consumer, email: 'bot@example.test', honeypot: 'filled'})).status, 200);
  assert.equal(background.length, 1);
  assert.equal((await rows('waitlist_email_outbox')).length, 1);
});

test('different consumer and restaurant signups preserve contact fields, aliases and scope', async () => {
  assert.equal((await enroll()).status, 200);
  const accepted = await enroll('business', {...business, email: 'restaurant@example.test',
    restaurantName: "'; DROP TABLE waitlist_subscribers; --"});
  assert.deepEqual(await accepted.json(), {accepted: true, confirmationRequired: true, emailStatus: 'delayed'});
  assert.equal((await rows('waitlist_subscribers')).length, 2);
  const row = await subscriber('business');
  assert.equal(row.locale, 'ar');
  assert.equal(row.branch_count, 4);
  assert.equal(row.phone, '+201001234567');
  assert.equal(row.marketing_consent, 0);
  assert.equal(row.restaurant_name, "'; DROP TABLE waitlist_subscribers; --");
  const jobs = await rows('waitlist_email_outbox');
  assert.equal(jobs.length, 2);
  assert.ok(jobs.every(job => job.recipient_name === '' && job.restaurant_name === ''));
  const {confirm: token} = await tokensFor(row);
  assert.equal((await post('confirm', {token, marketingConsent: true})).status, 200);
  assert.equal((await subscriber('business')).marketing_consent, 1);
  await reason(await post('confirm', {token, marketingConsent: false}), 409, 'token_used');
  assert.equal((await subscriber('business')).marketing_consent, 1);
});

test('concurrent signup across both forms creates one record and reports duplicate emails', async () => {
  const results = await Promise.all([enroll(), enroll(), enroll('business')]);
  assert.ok(results.every(result => result.status === 200));
  const accepted = await Promise.all(results.map(result => result.json()));
  const duplicates = accepted.filter(item => item.alreadyJoined);
  assert.equal(duplicates.length, 2);
  for (const item of duplicates) assert.deepEqual(item, {
    accepted: true, confirmationRequired: true, alreadyJoined: true,
  });
  const bot = await (await enroll('consumer', {...consumer, email: 'discard@example.test', honeypot: 'filled'})).json();
  assert.equal(bot.alreadyJoined, undefined);
  assert.match(bot.followUpToken, /^[a-f0-9]{64}$/);
  assert.equal((await rows('waitlist_subscribers')).length, 1);
  assert.equal((await rows('waitlist_email_outbox')).length, 1);
});

test('duplicate signup never requeues mail after cooldown, but resend works from either form', async () => {
  await enroll('business');
  const original = await subscriber('business');
  await db.batch([
    db.prepare("UPDATE waitlist_email_outbox SET status = 'sent' WHERE id = ?").bind(original.confirmation_job_id),
    db.prepare('UPDATE waitlist_subscribers SET confirmation_queued_at = ?').bind(Date.now() - 16 * 60_000),
  ]);
  assert.equal((await (await enroll()).json()).alreadyJoined, true);
  assert.equal((await (await enroll('business')).json()).alreadyJoined, true);
  assert.equal((await rows('waitlist_email_outbox')).length, 1);

  const response = await resend();
  assert.equal(response.status, 200);
  assert.equal((await response.json()).alreadyJoined, undefined);
  const jobs = await rows('waitlist_email_outbox');
  assert.equal(jobs.length, 2);
  assert.equal(jobs.find(job => job.status === 'queued').subscriber_id, original.id);
});

test('malformed, oversized, non-JSON and disallowed requests never touch subscribers', async () => {
  await reason(await request('business', {method: 'GET'}), 405, 'method_not_allowed');
  await reason(await post('consumer', consumer), 400, 'turnstile_required');
  await reason(await post('consumer', {...consumer, consent: false, turnstileToken: 'fixture'}), 400, 'consent_required');
  await reason(await enroll('consumer', {...consumer, email: "a@x.com'); DROP TABLE anything;"}), 400, 'invalid_input');
  await reason(await enroll('consumer', {...consumer, internalAdmin: true}), 400, 'invalid_input');
  await reason(await post('consumer', consumer, {'Content-Type': 'text/plain'}), 415, 'unsupported_media_type');
  const raw = body => request('consumer', {
    method: 'POST',
    headers: {'Origin': origin, 'Content-Type': 'application/json', 'CF-Connecting-IP': '192.0.2.11'},
    body,
  });
  await reason(await raw('{malformed'), 400, 'malformed_json');
  await reason(await raw('a'.repeat(16385)), 413, 'payload_too_large');
  assert.equal((await rows('waitlist_subscribers')).length, 0);
  assert.equal(verified.size, 0);
});

test('public attribution cannot impersonate internal test records or hide subscribers from owner reports', async () => {
  // Owner reporting deliberately excludes internal_release_test_* records.
  // Public callers must not be able to set that reserved attribution.
  for (const campaign of ['internal_release_test_2026_12_03', ' INTERNAL_RELEASE_TEST_future ']) {
    await reason(await enroll('consumer', {...consumer, campaign}), 400, 'invalid_input');
  }
  await reason(await enroll('business', {...business, campaign: 'internal_release_test_2026_12_03'}), 400, 'invalid_input');
  assert.equal((await rows('waitlist_subscribers')).length, 0);
  assert.equal((await rows('waitlist_email_outbox')).length, 0);
  assert.equal(verified.size, 0);
  assert.equal((await enroll('consumer', {...consumer, campaign: 'launch-social'})).status, 200);
  assert.equal((await subscriber()).campaign, 'launch-social');
});

test('Turnstile rejects expiration, wrong action, wrong host and spent tokens', async () => {
  for (const state of ['expired', 'wrong-action', 'wrong-host', 'invalid']) {
    await reason(await enroll('consumer', consumer, state), 400, 'turnstile_invalid');
  }
  await reason(await enroll('consumer', consumer, 'outage'), 503, 'turnstile_unavailable');
  await reason(await enroll('consumer', consumer, 'redirect'), 503, 'turnstile_unavailable');
  const payload = {...consumer, turnstileToken: 'waitlist_consumer:ok:one-time'};
  assert.equal((await post('consumer', payload)).status, 200);
  await reason(await post('consumer', {...payload, email: 'other@example.test'}), 400, 'turnstile_invalid');
  assert.equal((await rows('waitlist_subscribers')).length, 1);
});

test('browser scanners only redirect confirmation links and concurrent redemption is single-use', async () => {
  await enroll();
  const {confirm: token, unsubscribe: unsubscription} = await tokensFor();
  const response = await request(`confirm?token=${token}&lang=ar`, {redirect: 'manual'});
  assert.equal(response.status, 303);
  assert.equal(response.headers.get('location'), `${origin}/confirm/?lang=ar#token=${token}`);
  assert.equal((await subscriber()).status, 'pending_confirmation');
  await reason(await post('confirm', {token: unsubscription}), 404, 'token_invalid');
  const replies = await Promise.all([post('confirm', {token}), post('confirm', {token})]);
  assert.deepEqual(replies.map(reply => reply.status).sort(), [200, 409]);
  assert.deepEqual(await replies.find(reply => reply.ok).json(), {confirmed: true, type: 'consumer'});
  await reason(replies.find(reply => !reply.ok), 409, 'token_used');
  const confirmed = await subscriber();
  assert.equal(confirmed.status, 'registered');
  assert.ok(confirmed.confirmed_at >= confirmed.created_at);
  assert.equal((await rows('waitlist_email_outbox'))[0].status, 'cancelled');
});

test('confirmation tokens cannot be reassigned to another subscriber', async () => {
  const otherEmail = 'other-subscriber@example.test';
  assert.equal((await enroll()).status, 200);
  const first = await subscriber();
  assert.equal((await enroll('consumer', {...consumer, email: otherEmail})).status, 200);
  const {confirm: token} = await tokensFor(first);

  await reason(await post('confirm', {token, email: otherEmail}), 400, 'invalid_input');
  assert.equal((await post('confirm', {token})).status, 200);
  const states = new Map((await rows('waitlist_subscribers')).map(row => [row.normalized_email, row.status]));
  assert.equal(states.get(email), 'registered');
  assert.equal(states.get(otherEmail), 'pending_confirmation');
});

test('follow-up tokens are short-lived, isolated, indistinguishable and one-time', async () => {
  const {followUpToken} = await (await enroll()).json();
  const {followUpToken: dummy} = await (await enroll('consumer', {...consumer, honeypot: 'filled'})).json();
  const update = (token, city) => post('consumer/profile', {followUpToken: token, city});
  assert.deepEqual(await (await update(dummy, 'Ignored')).json(), {updated: true});
  assert.deepEqual(await (await update(followUpToken, 'Alexandria')).json(), {updated: true});
  assert.equal((await subscriber()).city, 'Alexandria');
  assert.deepEqual(await (await update(followUpToken, 'Ignored')).json(), {updated: true});
  assert.equal((await subscriber()).city, 'Alexandria');
});

test('confirming an email removes signup-browser authority to edit its profile', async () => {
  const {followUpToken} = await (await enroll()).json();
  const {confirm: token} = await tokensFor();
  assert.equal((await post('confirm', {token})).status, 200);
  const before = await subscriber();
  const response = await post('consumer/profile', {followUpToken, city: 'Alexandria'});
  assert.deepEqual(await response.json(), {updated: true});
  assert.deepEqual(await subscriber(), before);
});

test('fresh consent plus fresh confirmation is required after unsubscribing', async () => {
  await enroll();
  const previous = await tokensFor();
  const optOut = await post('unsubscribe', {token: previous.unsubscribe});
  assert.deepEqual(await optOut.json(), {unsubscribed: true});
  const stopped = await subscriber();
  assert.equal(stopped.status, 'unsubscribed');
  assert.ok(stopped.unsubscribed_at >= stopped.created_at);
  assert.deepEqual(await (await post('unsubscribe', {token: previous.unsubscribe})).json(), {unsubscribed: true});
  assert.equal((await subscriber()).unsubscribed_at, stopped.unsubscribed_at);
  assert.equal((await rows('waitlist_email_outbox'))[0].status, 'cancelled');
  await reason(await post('confirm', {token: previous.confirm}), 404, 'token_invalid');

  await db.prepare('UPDATE waitlist_subscribers SET confirmation_queued_at = ?').bind(Date.now() - ttl).run();
  assert.equal((await resend()).status, 200);
  assert.equal((await subscriber()).status, 'unsubscribed');
  await reason(await enroll('consumer', {...consumer, consent: false}), 400, 'consent_required');
  assert.equal((await enroll()).status, 200);
  const pending = await subscriber();
  assert.equal(pending.id, stopped.id);
  assert.equal(pending.status, 'pending_confirmation');
  assert.equal(pending.unsubscribed_at, stopped.unsubscribed_at);
  assert.ok(pending.consent_at >= stopped.unsubscribed_at);
  await reason(await post('confirm', {token: previous.confirm}), 404, 'token_invalid');
  assert.equal((await post('confirm', {token: (await tokensFor()).confirm})).status, 200);
});

test('a consumed confirmation can explain an opt-out without reactivating it', async () => {
  await enroll();
  const {confirm: token, unsubscribe} = await tokensFor();
  assert.equal((await post('confirm', {token})).status, 200);
  assert.equal((await post('unsubscribe', {token: unsubscribe})).status, 200);
  const before = await subscriber();

  await reason(await post('confirm', {token}), 409, 'token_unsubscribed');
  assert.deepEqual(await subscriber(), before);
  assert.equal((await rows('waitlist_email_outbox')).length, 1);

  await db.prepare('UPDATE waitlist_tokens SET expires_at = ? WHERE hash = ?')
    .bind(before.created_at + 1, await tokenDigest(token)).run();
  await reason(await post('confirm', {token}), 404, 'token_invalid');
});

test('an older valid confirmation survives resend and cancels the replacement when redeemed', async () => {
  await enroll();
  const s = await subscriber();
  const original = await tokensFor(s);
  await db.prepare('UPDATE waitlist_subscribers SET confirmation_queued_at = ?').bind(Date.now() - 16 * 60_000).run();
  assert.equal((await resend()).status, 200);
  assert.equal((await subscriber()).confirmation_job_id, s.confirmation_job_id);
  await db.prepare("UPDATE waitlist_email_outbox SET status = 'sent' WHERE id = ?").bind(s.confirmation_job_id).run();
  assert.equal((await resend()).status, 200);
  const rotated = await tokensFor();
  assert.notEqual(rotated.confirm, original.confirm);
  assert.equal((await post('confirm', {token: original.confirm})).status, 200);
  await reason(await post('confirm', {token: rotated.confirm}), 409, 'token_used');
  const jobs = await rows('waitlist_email_outbox');
  assert.equal(jobs.find(job => job.id !== s.confirmation_job_id).status, 'cancelled');
  assert.equal(jobs.find(job => job.id === s.confirmation_job_id).status, 'sent');
});

test('an expired confirmation cannot activate a subscription', async () => {
  await enroll();
  const {confirm: token} = await tokensFor();
  await db.prepare(`
    UPDATE waitlist_tokens SET created_at = ?, expires_at = ? WHERE hash = ?
  `).bind(Date.now() - 2000, Date.now() - 1000, await tokenDigest(token)).run();
  await reason(await post('confirm', {token}), 410, 'token_expired');
  assert.equal((await subscriber()).status, 'pending_confirmation');
});

test('unsubscribe honors explicit legacy expiry and preserves valid open-ended links', async () => {
  await enroll();
  const {unsubscribe: token} = await tokensFor();
  const now = Date.now();
  await db.prepare(`UPDATE waitlist_tokens SET created_at = ?, expires_at = ? WHERE hash = ?`)
    .bind(now - 2000, now - 1000, await tokenDigest(token)).run();
  await reason(await post('unsubscribe', {token}), 404, 'token_invalid');
  assert.equal((await subscriber()).status, 'pending_confirmation');
  assert.equal((await rows('waitlist_email_outbox'))[0].status, 'queued');
  await db.prepare(`UPDATE waitlist_tokens SET expires_at = NULL WHERE hash = ?`).bind(await tokenDigest(token)).run();
  assert.equal((await post('unsubscribe', {token})).status, 200);
  assert.equal((await subscriber()).status, 'unsubscribed');
});

test('suppressed subscribers remain suppressed through enroll, resend and valid unsubscribe', async () => {
  await enroll();
  const original = await tokensFor();
  await db.prepare("UPDATE waitlist_subscribers SET status = 'suppressed'").run();
  assert.equal((await enroll()).status, 200);
  assert.equal((await resend()).status, 200);
  assert.equal((await post('unsubscribe', {token: original.unsubscribe})).status, 200);
  assert.equal((await subscriber()).status, 'suppressed');
  await reason(await post('confirm', {token: original.confirm}), 404, 'token_invalid');
});

test('an unexpired imported legacy token stays valid through duplicate signup', async () => {
  const now = Date.now(), token = 'a'.repeat(64);
  await db.batch([
    db.prepare(`INSERT INTO waitlist_subscribers
      (id, type, email, normalized_email, status, created_at, updated_at)
      VALUES (?, 'consumer', ?, ?, 'pending_confirmation', ?, ?)`).bind('legacy-fixture', email, email, now, now),
    db.prepare(`INSERT INTO waitlist_tokens
      (hash, subscriber_id, purpose, created_at, expires_at) VALUES (?, ?, 'confirm', ?, ?)`)
      .bind(await tokenDigest(token), 'legacy-fixture', now, now + ttl),
  ]);
  assert.equal((await enroll()).status, 200);
  assert.equal((await subscriber()).confirmation_job_id, null);
  assert.equal((await rows('waitlist_email_outbox')).length, 0);
  assert.equal((await post('confirm', {token})).status, 200);
});

test('per-IP and daily admission counters fail closed without PII', async () => {
  const now = Date.now(), date = now - now % day;
  for (let count = 0; count < 8; count++) assert.equal((await enroll()).status, 200);
  const limited = await enroll();
  assert.ok(Number(limited.headers.get('retry-after')) <= 60);
  await reason(limited, 429, 'rate_limited');
  await reason(await enroll(), 429, 'rate_limited');
  const counters = await rows('waitlist_rate_limits');
  assert.equal(counters.find(row => row.scope === 'admission_global').hits, 8);
  assert.ok(!JSON.stringify(counters).includes('192.0.2.10'));
  await db.prepare("UPDATE waitlist_rate_limits SET hits = 70 WHERE scope = 'admission_global' AND starts_at = ?").bind(date).run();
  await reason(await post('consumer', {...consumer, turnstileToken: 'waitlist_consumer:ok:other-ip'},
    {'CF-Connecting-IP': '192.0.2.11'}), 429, 'quota_exhausted');
  assert.equal((await rows('waitlist_subscribers')).length, 1);
});

test('database failure rolls back subscriber, token and outbox and exposes no diagnostic data', async () => {
  await db.prepare(`
    CREATE TRIGGER test_outbox_unavailable BEFORE INSERT ON waitlist_email_outbox
    BEGIN SELECT RAISE(ABORT, 'private fixture message'); END;
  `).run();
  try {
    await reason(await enroll(), 503, 'service_unavailable');
    assert.equal((await rows('waitlist_subscribers')).length, 0);
    assert.equal((await rows('waitlist_tokens')).length, 0);
    assert.equal((await rows('waitlist_email_outbox')).length, 0);
  } finally {
    await db.prepare('DROP TRIGGER test_outbox_unavailable').run();
  }
});

test('test credentials cannot enable admissions on a hosted Worker', async () => {
  const dummy = '1x0000000000000000000000000000000AA';
  for (const mode of ['production', 'staging', 'local']) {
    const response = await worker.fetch(new Request(at('/health')), {...config, DB: db, WAITLIST_MODE: mode, TURNSTILE_SECRET_KEY: dummy});
    assert.equal(response.status, 503);
    assert.equal((await response.json()).ok, false);
  }
  const missing = await worker.fetch(new Request(at('/health')), {...config, DB: null});
  assert.equal(missing.status, 503);
});

test('staging rejects non-test recipients before Turnstile or any database write', async () => {
  const mode = {...config, DB: db, REQUEST_LIMITER: {limit: async () => ({success: true})}, WAITLIST_MODE: 'staging'};
  for (const recipients of [undefined, 'delivered+dishcrave-waitlist-staging@resend.dev']) {
    const response = await worker.fetch(new Request(at('consumer'), {
      method: 'POST',
      headers: {Origin: origin, 'Content-Type': 'application/json', 'CF-Connecting-IP': '192.0.2.10'},
      body: JSON.stringify({...consumer, turnstileToken: 'unused'}),
    }), {...mode, WAITLIST_STAGING_RECIPIENTS: recipients});
    await reason(response, 403, 'staging_recipient_required');
  }
  assert.equal(await subscriber(), null);
  assert.equal((await rows('waitlist_email_outbox')).length, 0);
});


test('missing or broken edge limiter fails closed before any hosted database request', async () => {
  let calls = 0;
  const fakeDb = {prepare() { calls++; throw new Error('unexpected database call'); }};
  const request = name => new Request(at(name), {
    method: name === 'health' ? 'GET' : 'POST',
    headers: {Origin: origin, 'Content-Type': 'application/json', 'CF-Connecting-IP': '192.0.2.10'},
    ...(name === 'health' ? {} : {body: JSON.stringify({token: 'a'.repeat(64)})}),
  });
  for (const binding of [undefined, {}, {limit: async () => {throw new Error('private limiter failure');}}]) {
    for (const name of ['health','consumer','business','resend','consumer/profile','confirm','unsubscribe']) {
      const response = await worker.fetch(request(name), {...config, DB: fakeDb, REQUEST_LIMITER: binding});
      assert.equal(response.status, 503, name);
      const body = await response.json();
      assert.equal(name === 'health' ? body.ok : body.error, name === 'health' ? false : 'service_unavailable');
    }
  }
  assert.equal(calls, 0);
});


test('admission budgets fail closed on malformed hosted configuration and enforce the configured cap', async () => {
  let calls = 0;
  const fakeDb = {prepare() { calls++; throw new Error('unexpected database call'); }};
  const binding = {limit: async () => ({success: true})};
  for (const limit of [undefined, '', '0', '-1', '1.5', '501', 'bad']) {
    const env = {...config, DB: fakeDb, REQUEST_LIMITER: binding, WAITLIST_ADMISSION_LIMIT: limit};
    const health = await worker.fetch(new Request(at('/health'), {headers: {'CF-Connecting-IP': '192.0.2.10'}}), env);
    assert.deepEqual(await health.json(), {ok:false,service:'dishcrave-waitlist'});
    assert.equal(health.status,503);
    await reason(await worker.fetch(new Request(at('consumer'), {
      method:'POST', headers:{Origin:origin,'Content-Type':'application/json','CF-Connecting-IP':'192.0.2.10'},
      body:JSON.stringify(consumer),
    }),env),503,'registration_unavailable');
  }
  assert.equal(calls,0);
  const {enforceAdmissionLimit} = await import('../src/security.js');
  const now = Date.UTC(2026,11,3,23,59,59);
  const env = {...config,DB:db,WAITLIST_ADMISSION_LIMIT:'3'};
  const attempts = await Promise.allSettled(Array.from({length:5},(_,i)=>enforceAdmissionLimit(env,'192.0.2.'+(20+i),now)));
  assert.equal(attempts.filter(result=>result.status==='fulfilled').length,3);
  assert.ok(attempts.filter(result=>result.status==='rejected').every(result=>result.reason.status===429));
  await enforceAdmissionLimit(env,'192.0.2.20',now+1000);
});
