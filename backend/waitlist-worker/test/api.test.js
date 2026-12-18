import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, before, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { Miniflare } from 'miniflare';
import { deriveEmailToken } from '../src/email.js';
import worker from '../src/index.js';
import { drainOwnerAlerts } from '../src/owner-alerts.js';
import { tokenDigest } from '../src/security.js';
import { confirm, signup } from '../src/store.js';
import { registerTelegramWebhook, telegramWebhookPath } from '../src/telegram-commands.js';

const origin = 'https://dishcrave.online';
const endpoint = 'https://dishcrave-waitlist.abdoswilam79.workers.dev';
const path = '/api/waitlist/';
const secret = 'synthetic-test-token-secret-at-least-32-characters';
const rateSecret = 'synthetic-test-rate-secret-at-least-32-characters';
const ttl = 48 * 60 * 60_000;
const consentVersion = '2026-12-fixture';
let miniflare, db, verified, config;

const at = url => `${endpoint}${url.startsWith('/') ? url : `${path}${url}`}`;
const neutral = {accepted:true, confirmationRequired:true};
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
    WAITLIST_RESEND_LIMIT: '8',
    WAITLIST_EMAIL_FROM: 'Dishcrave <hello@mail.dishcrave.online>',
    WAITLIST_EMAIL_DAILY_LIMIT: '95',
    WAITLIST_EMAIL_MONTHLY_LIMIT: '2985',
    RESEND_API_KEY: 'fixture-only',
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
      if (request.url === 'https://api.resend.com/emails') return Response.json({id:'fixture-only'});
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
        hostname: state === 'wrong-host' ? 'outside.example' : 'dishcrave.online',
        challenge_ts: new Date(Date.now() - (state === 'expired' ? 10 * 60_000 : 0)).toISOString(),
      });
    },
  });
  db = await miniflare.getD1Database('DB');
  for (const name of ['0001_waitlist.sql', '0002_outbox.sql','0003_interests.sql','0004_owner_alerts.sql','0005_telegram_commands.sql']) {
    const sql = await readFile(new URL(`../migrations/${name}`, import.meta.url), 'utf8');
    await db.batch(sql.split(';').map(part => part.trim()).filter(Boolean).map(part => db.prepare(part)));
  }
});

beforeEach(async () => {
  verified = new Set();
  await db.batch([
    db.prepare('DELETE FROM waitlist_consent_history'),
    db.prepare('DELETE FROM waitlist_metrics'),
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
  assert.deepEqual(await health.json(), {ok: true, service: 'dishcrave-waitlist', contractVersion: 2});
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
  assert.deepEqual(accepted, neutral);
  const row = await subscriber();
  assert.equal(row.normalized_email, email);
  assert.equal(row.status, 'pending_confirmation');
  assert.equal(row.consent_version, consentVersion);
  assert.equal(row.consent_at, row.created_at);
  assert.equal(row.marketing_consent, 0);
  assert.equal(row.confirmed_at, null);
  const [job] = await rows('waitlist_email_outbox');
  assert.ok(['sent','sending','queued'].includes(job.status));
  assert.equal(job.id, row.confirmation_job_id);
  assert.equal(job.recipient_email, job.status === 'sent' ? '' : email);
  const secrets = Object.values(await tokensFor(row));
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
    WAITLIST_EMAIL_FROM: 'Dishcrave <hello@mail.dishcrave.online>', RESEND_API_KEY: 'fixture-only',
  };
  t.mock.method(globalThis, 'fetch', async (url, request) => {
    if (url === 'https://challenges.cloudflare.com/turnstile/v0/siteverify') {
      return Response.json({
        success: true, action: 'waitlist_consumer', hostname: 'dishcrave.online',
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
    body: JSON.stringify({...data, turnstileToken: crypto.randomUUID()}),
  }), env, {waitUntil: promise => background.push(promise)});

  try {
    const response = await submit(consumer);
    assert.equal(response.status, 200);
    const body = await response.json();
    assert.deepEqual(body, neutral);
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

test('a recovery tick sends due mail between the existing cleanup ticks', async t => {
  const env = {...config, DB: db};
  const now = Date.now();
  const minute = 60_000;
  const cleanupTime = Math.floor(now / (5 * minute)) * 5 * minute;
  await signup(db, env, 'consumer', {email, locale:'en'}, {now: now - minute});
  await db.prepare(`
    INSERT INTO waitlist_rate_limits (scope, bucket, starts_at, expires_at, hits)
    VALUES ('fixture', 'expired', ?, ?, 1)
  `).bind(now - 3 * 86_400_000, now - 2 * 86_400_000).run();
  const sent = t.mock.method(globalThis, 'fetch', async url => {
    assert.equal(url, 'https://api.resend.com/emails');
    return Response.json({id:'fixture-recovered'});
  });
  async function tick(scheduledTime) {
    const tasks = [];
    await worker.scheduled({scheduledTime}, env, {waitUntil: task => tasks.push(task)});
    await Promise.all(tasks);
  }
  await tick(cleanupTime - minute);
  assert.equal((await rows('waitlist_email_outbox'))[0].provider_id,'fixture-recovered');
  assert.equal((await rows('waitlist_rate_limits')).length,1);
  await tick(cleanupTime);
  assert.equal((await rows('waitlist_rate_limits')).length,0);
  assert.equal(sent.mock.callCount(),1);
});

const telegramFixture = {
  WAITLIST_TELEGRAM_BOT_TOKEN:'123456789:synthetic_telegram_token_fixture',
  WAITLIST_TELEGRAM_CHAT_ID:'123456789',
};
const ownerRows = () => rows('waitlist_owner_alerts');

test('only a verified join sends one private Telegram alert and the public response omits queue details', async t => {
  const env = {...config, ...telegramFixture, DB:db, REQUEST_LIMITER:{limit:async () => ({success:true})}};
  const background = [];
  const requests = [];
  t.mock.method(globalThis,'fetch',async (url, options) => {
    assert.equal(url, `https://api.telegram.org/bot${telegramFixture.WAITLIST_TELEGRAM_BOT_TOKEN}/sendMessage`);
    requests.push(JSON.parse(options.body));
    return Response.json({ok:true,result:{message_id:1}});
  });
  const now = Date.now() - 60_000;
  const existingEmail = 'already-joined@example.test';
  for (const type of ['consumer','business']) {
    const {queuedJobId} = await signup(db,env,type,{email:existingEmail,locale:'en'},{now});
    await confirm(db,await deriveEmailToken(secret,'confirm',queuedJobId),now + 1);
  }
  await signup(db,env,'consumer',{email:'still-pending@example.test',locale:'en'},{now});
  await signup(db,env,'consumer',{email,locale:'en'},{now});
  assert.deepEqual(await ownerRows(),[]);
  const signupRow = await db.prepare('SELECT * FROM waitlist_subscribers WHERE normalized_email = ?').bind(email).first();
  const {confirm:token} = await tokensFor(signupRow);
  const submit = () => worker.fetch(new Request(at('confirm'),{
    method:'POST', headers:{Origin:origin,'Content-Type':'application/json','CF-Connecting-IP':'192.0.2.10'},
    body:JSON.stringify({token,marketingConsent:false}),
  }),env,{waitUntil:promise => background.push(promise)});
  const response = await submit();
  assert.equal(response.status,200);
  const data = await response.json();
  assert.equal(data.confirmed,true);
  assert.equal('ownerAlertId' in data,false);
  assert.equal((await submit()).status,409);
  await Promise.all(background);
  assert.equal(requests.length,1);
  assert.equal(requests[0].chat_id,telegramFixture.WAITLIST_TELEGRAM_CHAT_ID);
  assert.match(requests[0].text,/Consumer/);
  assert.match(requests[0].text,/^Total confirmed: 2$/m);
  assert(!requests[0].text.includes(email));
  assert(!requests[0].text.includes(token));
  assert.equal((await ownerRows())[0].state,'sent');
});

test('Telegram recovery waits for rate limits and does not spend the subscriber email quota', async () => {
  const env = {...config, ...telegramFixture, DB:db};
  let now = Date.now();
  await signup(db,env,'consumer',{email,locale:'en'},{now});
  const owner = await subscriber();
  await db.prepare('INSERT INTO waitlist_owner_alerts (subscriber_id,type,created_at,due_at) VALUES (?,?,?,?)')
    .bind(owner.id,'consumer',now,now).run();
  let attempts = 0;
  const fetchImpl = async () => {
    attempts++;
    return attempts === 1
      ? Response.json({ok:false,error_code:429,parameters:{retry_after:120}},{status:429})
      : Response.json({ok:true,result:{message_id:2}});
  };
  const run = () => drainOwnerAlerts(env,{now:() => now,fetchImpl});
  await run();
  assert.equal((await ownerRows())[0].state,'pending');
  now += 119_999;
  await run();
  assert.equal(attempts,1);
  now += 1;
  await Promise.all([run(),run()]);
  assert.equal(attempts,2);
  assert.equal((await ownerRows())[0].state,'sent');
  assert.equal((await rows('waitlist_email_quota')).length,0);
});

test('/total only answers the paired private chat on the authenticated webhook', async () => {
  const env = {...config,...telegramFixture,DB:db};
  const now = Date.now();
  const {queuedJobId} = await signup(db,env,'consumer',{email,locale:'en'},{now});
  await confirm(db,await deriveEmailToken(secret,'confirm',queuedJobId),now + 1);
  await signup(db,env,'consumer',{email:'pending@example.test',locale:'en'},{now});

  let webhook;
  let registrations = 0;
  const register = () => registerTelegramWebhook(env,{now,fetchImpl:async (url, options) => {
    assert(url.endsWith('/setWebhook'));
    webhook = JSON.parse(options.body);
    registrations++;
    return Response.json({ok:true,result:true});
  }});
  await register();
  await register();
  assert.equal(registrations,1);
  assert.equal(webhook.url,at(telegramWebhookPath));
  const chat = Number(telegramFixture.WAITLIST_TELEGRAM_CHAT_ID);
  const message = {chat:{id:chat,type:'private'},from:{id:chat},text:'/total'};
  const send = (body, key) => worker.fetch(new Request(at(telegramWebhookPath),{
    method:'POST', headers:{'Content-Type':'application/json','X-Telegram-Bot-Api-Secret-Token':key},
    body:JSON.stringify({message:body}),
  }),env,{});
  assert.equal((await send(message,'wrong')).status,403);
  assert.equal((await send({...message,from:{id:chat+1}},webhook.secret_token)).status,204);
  assert.equal((await send({...message,chat:{id:chat,type:'group'}},webhook.secret_token)).status,204);
  assert.equal((await send({...message,text:'/start'},webhook.secret_token)).status,204);
  const response = await send(message,webhook.secret_token);
  assert.equal(response.status,200);
  assert.deepEqual(await response.json(),{
    method:'sendMessage',chat_id:String(chat),text:'Dishcrave waitlist\nTotal confirmed: 1',
  });
});

test('different consumer and restaurant signups preserve contact fields, aliases and scope', async () => {
  assert.equal((await enroll()).status, 200);
  const accepted = await enroll('business', {...business, email: 'restaurant@example.test',
    restaurantName: "'; DROP TABLE waitlist_subscribers; --"});
  assert.deepEqual(await accepted.json(), neutral);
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

test('one identity can independently confirm and unsubscribe two interests without disclosing either', async () => {
  const results = await Promise.all([enroll(), enroll(), enroll('business', {
    email, consent:true, city:'Cairo', restaurantName:'Cafe',
  })]);
  for (const result of results) {
    assert.equal(result.status, 200);
    assert.deepEqual(await result.json(), neutral);
  }
  assert.deepEqual(await (await enroll('consumer', {...consumer, email:'discard@example.test', honeypot:'filled'})).json(), neutral);
  assert.equal((await rows('waitlist_subscribers')).length, 2);
  assert.equal((await rows('waitlist_email_outbox')).length, 2);
  const consumerTokens = await tokensFor();
  const bizTokens = await tokensFor(await subscriber('business'));
  assert.equal((await post('confirm', {token:consumerTokens.confirm, marketingConsent:true})).status, 200);
  assert.equal((await subscriber('business')).status, 'pending_confirmation');
  assert.equal((await post('confirm',{token:bizTokens.confirm})).status, 200);
  assert.equal((await subscriber()).marketing_consent, 1);
  assert.equal((await subscriber('business')).marketing_consent, 0);
  assert.equal((await subscriber()).city, '');
  assert.equal((await subscriber('business')).city, 'Cairo');
  assert.equal((await post('unsubscribe',{token:bizTokens.unsubscribe})).status, 200);
  assert.equal((await subscriber()).status, 'registered');
  assert.equal((await subscriber('business')).status, 'unsubscribed');
});

test('duplicate signup never requeues mail and resend is scoped to the selected role', async () => {
  await enroll('business');
  const original = await subscriber('business');
  await db.batch([
    db.prepare("UPDATE waitlist_email_outbox SET status = 'sent' WHERE id = ?").bind(original.confirmation_job_id),
    db.prepare('UPDATE waitlist_subscribers SET confirmation_queued_at = ?').bind(Date.now() - 16 * 60_000),
  ]);
  assert.deepEqual(await (await enroll('business')).json(), neutral);
  assert.deepEqual(await (await resend()).json(), neutral);
  assert.equal((await rows('waitlist_email_outbox')).length, 1);
  const response = await post('resend',{email,type:'business',turnstileToken:'waitlist_resend:ok:business'});
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), neutral);
  const jobs = await rows('waitlist_email_outbox');
  assert.equal(jobs.length, 2);
  assert.ok(jobs.every(job => job.subscriber_id === original.id));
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
  assert.equal((await enroll('consumer', {...consumer, campaign: 'whatsapp'})).status, 200);
  assert.equal((await subscriber()).campaign, 'whatsapp');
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
  const {followUpToken, ...confirmedBody} = await replies.find(reply => reply.ok).json();
  assert.match(followUpToken, /^[a-f0-9]{64}$/);
  assert.deepEqual(confirmedBody, {confirmed:true,type:'consumer'});
  await reason(replies.find(reply => !reply.ok), 409, 'token_used');
  const confirmed = await subscriber();
  assert.equal(confirmed.status, 'registered');
  assert.ok(confirmed.confirmed_at >= confirmed.created_at);
  assert.ok(['sent', 'cancelled'].includes((await rows('waitlist_email_outbox'))[0].status));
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

test('only a fresh confirmation grants one profile write and only for its own role', async () => {
  await enroll();
  await enroll('business', {email,consent:true,restaurantName:'Cafe',city:'Alex'});
  const update = (followUpToken,city) => post('consumer/profile',{followUpToken,city});
  await reason(await update('b'.repeat(64),'Ignored'),410,'profile_expired');
  const {followUpToken} = await (await post('confirm',{token:(await tokensFor()).confirm})).json();
  const biz = (await tokensFor(await subscriber('business'))).confirm;
  const {followUpToken: grant} = await (await post('confirm',{token:biz})).json();
  await reason(await update(grant,'Ignored'),410,'profile_expired');
  await reason(await post('business/profile',{followUpToken,contactName:'Wrong'}),410,'profile_expired');
  await reason(await post('business/profile',{followUpToken:grant,websiteOrSocial:'javascript:alert(1)'}),400,'invalid_input');
  assert.deepEqual(await (await post('business/profile',{followUpToken:grant,role:'owner',contactName:'Test',phone:'01001234567',branchCount:4,websiteOrSocial:'example.test'})).json(),{updated:true});
  assert.equal((await subscriber('business')).phone,'+201001234567');
  const updates = await Promise.all([update(followUpToken,'Alexandria'),update(followUpToken,'Cairo')]);
  assert.deepEqual(updates.map(r=>r.status).sort(),[200,410]);
  const choice = (await subscriber()).city;
  assert.equal(choice,updates[0].ok ? 'Alexandria' : 'Cairo');
  await reason(await update(followUpToken,'Ignored'),410,'profile_expired');
  assert.equal((await subscriber()).city,choice);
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
  assert.ok(['sent', 'cancelled'].includes((await rows('waitlist_email_outbox'))[0].status));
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
  await db.prepare("UPDATE waitlist_email_outbox SET status = 'queued'").run();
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
  assert.ok(['sent','cancelled'].includes(jobs.find(job => job.id !== s.confirmation_job_id).status));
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
  assert.ok(['sent','sending','queued'].includes((await rows('waitlist_email_outbox'))[0].status));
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

test('per-IP and daily admission counters fail closed without PII', async t => {
  // Do not depend on eight browser submissions landing in one wall-clock minute.
  const date = Date.UTC(2026,11,1);
  const now = date + 30_000;
  t.mock.method(Date,'now',()=>now);
  t.mock.method(globalThis,'fetch',async url=>{
    if (url === 'https://api.resend.com/emails') return Response.json({id:'simulated'});
    assert.equal(url,'https://challenges.cloudflare.com/turnstile/v0/siteverify');
    return Response.json({success:true,action:'waitlist_consumer',hostname:'dishcrave.online',
      challenge_ts:new Date(now).toISOString()});
  });
  const background = [];
  const env = {...config,DB:db,REQUEST_LIMITER:{limit:async ()=>({success:true})}};
  const submit = (ip='192.0.2.10', address=email) => worker.fetch(new Request(at('consumer'), {
    method:'POST',
    headers:{Origin:origin,'Content-Type':'application/json','CF-Connecting-IP':ip},
    body:JSON.stringify({...consumer,email:address,turnstileToken:crypto.randomUUID()}),
  }),env,{waitUntil:promise=>background.push(promise)});
  for (let count = 0; count < 8; count++) assert.equal((await submit()).status, 200);
  await Promise.all(background);
  const limited = await submit();
  assert.equal(Number(limited.headers.get('retry-after')),30);
  await reason(limited, 429, 'rate_limited');
  await reason(await submit(), 429, 'rate_limited');
  const counters = await rows('waitlist_rate_limits');
  assert.equal(counters.find(row => row.scope === 'admission_global').hits, 1);
  assert.ok(!JSON.stringify(counters).includes('192.0.2.10'));
  await db.prepare("UPDATE waitlist_rate_limits SET hits = 70 WHERE scope = 'admission_global' AND starts_at = ?").bind(date).run();
  const full = await submit('192.0.2.11','another@example.test');
  assert.equal(Number(full.headers.get('retry-after')),86370);
  await reason(full,429,'daily_capacity');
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
  const mode = {...config, WAITLIST_ALLOWED_ORIGINS:'https://dishcrave-online--waitlist-staging-z8r58mi5.web.app', WAITLIST_SITE_URL:'https://dishcrave-online--waitlist-staging-z8r58mi5.web.app', WAITLIST_EMAIL_DAILY_LIMIT:'5', WAITLIST_EMAIL_MONTHLY_LIMIT:'15', WAITLIST_ADMISSION_LIMIT:'3',WAITLIST_RESEND_LIMIT:'1', DB: db, REQUEST_LIMITER: {limit: async () => ({success: true})}, WAITLIST_MODE: 'staging'};
  for (const recipients of [undefined, 'delivered+dishcrave-waitlist-staging@resend.dev']) {
    const response = await worker.fetch(new Request('https://dishcrave-waitlist-staging.abdoswilam79.workers.dev/api/waitlist/consumer', {
      method: 'POST',
      headers: {Origin: mode.WAITLIST_SITE_URL, 'Content-Type': 'application/json', 'CF-Connecting-IP': '192.0.2.10'},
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
  const attempts = await Promise.allSettled(Array.from({length:5},(_,i)=>enforceAdmissionLimit(env,'192.0.2.'+(20+i),now,i+'@example.test','consumer',false)));
  assert.equal(attempts.filter(result=>result.status==='fulfilled').length,3);
  assert.ok(attempts.filter(result=>result.status==='rejected').every(result=>result.reason.status===429));
  await enforceAdmissionLimit(env,'192.0.2.20',now+1000,'0@example.test','consumer',false);
});

test('business details belong only to the verified role and are editable once', async () => {
  const fields = {email, city: 'Cairo', restaurantName: 'Cafe', consent: true};
  for (const field of ['email', 'city', 'restaurantName']) {
    await reason(await enroll('business', {...fields, [field]: undefined}), 400, 'invalid_input');
  }
  assert.equal((await rows('waitlist_subscribers')).length, 0);
  assert.deepEqual(await (await enroll('business',fields)).json(), neutral);
  assert.deepEqual(await (await enroll('business',{...fields, restaurantName:'Wrong'})).json(), neutral);
  const token = (await tokensFor(await subscriber('business'))).confirm;
  const {followUpToken, ...result} = await (await post('confirm',{token})).json();
  assert.deepEqual(result, {confirmed:true, type:'business', restaurantName:'Cafe', city:'Cairo'});
  await reason(await post('confirm',{token}),409,'token_used');
  const correction = {restaurantName:'Cafe 2', city:'Alexandria', followUpToken};
  assert.deepEqual(await (await post('business/profile',correction)).json(),{updated:true});
  await reason(await post('business/profile',{...correction,city:'Ignored'}),410,'profile_expired');
  const row = await subscriber('business');
  assert.equal(row.restaurant_name,'Cafe 2');
  assert.equal(row.city,'Alexandria');
  assert.equal(row.business_role,'');
});

test('expired and revoked profile grants cannot change later verified consent', async () => {
  await enroll();
  const first = await tokensFor();
  const details = await (await post('confirm',{token:first.confirm,marketingConsent:true})).json();
  await db.prepare('UPDATE waitlist_tokens SET preferences_until=? WHERE preferences_hash IS NOT NULL').bind(Date.now()-1).run();
  const edit = grant => post('consumer/profile',{followUpToken:grant,city:'Ignored'});
  await reason(await edit(details.followUpToken),410,'profile_expired');
  assert.equal((await subscriber()).city,'');
  assert.equal((await post('unsubscribe',{token:first.unsubscribe})).status,200);
  await db.prepare('UPDATE waitlist_subscribers SET confirmation_queued_at=?').bind(Date.now()-ttl).run();
  await enroll();
  const second = await tokensFor();
  const next = await (await post('confirm',{token:second.confirm})).json();
  await reason(await post('unsubscribe',{token:first.unsubscribe}),404,'token_invalid');
  assert.equal((await subscriber()).status,'registered');
  assert.equal((await subscriber()).marketing_consent,0);
  const history = await db.prepare("SELECT marketing_consent FROM waitlist_consent_history WHERE event='registered' ORDER BY occurred_at").all();
  assert.deepEqual(history.results.map(row=>row.marketing_consent),[1,0]);
  await post('unsubscribe',{token:second.unsubscribe});
  await reason(await edit(next.followUpToken),410,'profile_expired');
  assert.equal((await subscriber()).city,'');
});

test('the same challenge is refused even during Siteverify convergence', async () => {
  const body = {...consumer,turnstileToken:'waitlist_consumer:ok:convergence'};
  assert.equal((await post('consumer',body)).status,200);
  verified.clear(); // An independent Siteverify replica still accepts this proof.
  await reason(await post('consumer',{...body,email:'other@example.test'}),400,'turnstile_invalid');
  assert.equal((await rows('waitlist_subscribers')).length,1);
});

test('indistinguishable responses across states, including concurrent duplicates and missing resends', async () => {
  const check = async submit => {
    const start = performance.now();
    const response = await submit();
    // Enforce the shared response floor, with timer-resolution headroom.
    // End-to-end internet latency still depends on provider and region.
    assert.ok(performance.now()-start>=90);
    assert.equal(response.status,200);
    assert.equal(await response.text(),JSON.stringify(neutral));
    assert.match(response.headers.get('cache-control'),/no-store/);
  };
  await check(resend);
  await Promise.all(Array.from({length:3},()=>check(enroll)));
  assert.equal((await rows('waitlist_subscribers')).length,1);
  assert.equal((await rows('waitlist_email_outbox')).length,1);
  const tokens = await tokensFor();
  await check(resend);
  assert.equal((await post('confirm',{token:tokens.confirm})).status,200);
  await check(enroll);
  await check(resend);
  await post('unsubscribe',{token:tokens.unsubscribe});
  await check(enroll);
  await db.prepare("UPDATE waitlist_subscribers SET status='suppressed'").run();
  await check(enroll);
  await check(resend);
  await check(()=>enroll('business'));
  assert.equal((await rows('waitlist_email_outbox')).length,1);
  assert.equal((await rows('waitlist_subscribers')).length,1);
  assert.equal((await subscriber()).status,'suppressed');
});

test('resends cannot exhaust new admissions and closed admissions leave token actions available', async () => {
  const {enforceAdmissionLimit} = await import('../src/security.js');
  const now = Date.UTC(2026,11,3,23,59,59);
  const env = {...config,DB:db,WAITLIST_RESEND_LIMIT:'1',WAITLIST_ADMISSION_LIMIT:'1'};
  const consume = (resend) => enforceAdmissionLimit(env,'192.0.2.1',now,email,'consumer',resend);
  await consume(true);
  await assert.rejects(consume(true),e=>e.message==='daily_capacity' && e.retryAfter===1);
  await consume(false);
  await assert.rejects(consume(false),e=>e.message==='daily_capacity' && e.retryAfter===1);
  await db.prepare('DELETE FROM waitlist_rate_limits').run();
  await enroll();
  const tokens = await tokensFor();
  const closed = {...config,DB:db,WAITLIST_ADMISSIONS_ENABLED:'false',REQUEST_LIMITER:{limit:async()=>({success:true})}};
  const invoke = (name,data) => worker.fetch(new Request(at(name),{
    method:'POST',headers:{Origin:origin,'Content-Type':'application/json','CF-Connecting-IP':'192.0.2.10'},body:JSON.stringify(data)
  }),closed);
  await reason(await invoke('consumer',consumer),503,'registration_unavailable');
  assert.equal((await invoke('confirm',{token:tokens.confirm})).status,200);
  assert.equal((await subscriber()).status,'registered');
  assert.equal((await invoke('unsubscribe',{token:tokens.unsubscribe})).status,200);
  assert.equal((await subscriber()).status,'unsubscribed');
});
