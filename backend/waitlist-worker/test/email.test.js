import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { after, before, beforeEach, test } from 'node:test';
import { Miniflare } from 'miniflare';
import { deriveEmailToken, drainOutbox, emailConfigurationReady, emailDeliveryState } from '../src/email.js';

const START = Date.UTC(2026, 10, 18, 10);
const MINUTE = 60_000;
const HOUR = 60 * MINUTE;
const DAY = 24 * HOUR;
const NEXT_DAY = Date.UTC(2026, 10, 19);
const NEXT_MONTH = Date.UTC(2026, 11, 1);
const SECRET = 'synthetic-test-secret-not-a-real-key';
let miniflare, db, now, env;

const hash = (text) => createHash('sha256').update(text).digest('hex');
const reply = (json, status = 200, headers) => Response.json(json, { status, headers });
const run = (fetchImpl, changes) => drainOutbox({ ...env, ...changes }, { now: () => now, fetchImpl });
const job = (id) => db.prepare('SELECT * FROM waitlist_email_outbox WHERE id = ?').bind(id).first();
const quota = () => db.prepare('SELECT * FROM waitlist_email_quota WHERE id = 1').first();

before(async () => {
  miniflare = new Miniflare({
    modules: true,
    script: 'export default { fetch() { return new Response("fixture"); } }',
    d1Databases: { DB: 'synthetic-email-test' },
  });
  db = await miniflare.getD1Database('DB');
  for (const path of ['0001_waitlist.sql', '0002_outbox.sql','0003_interests.sql']) {
    const sql = await readFile(new URL(`../migrations/${path}`, import.meta.url), 'utf8');
    const statements = sql.split(';').map((statement) => statement.trim()).filter(Boolean);
    await db.batch(statements.map((statement) => db.prepare(statement)));
  }
});

beforeEach(async () => {
  now = START;
  env = {
    DB: db,
    TOKEN_SIGNING_SECRET: SECRET,
    WAITLIST_MODE:'production',
    WAITLIST_EMAIL_DAILY_LIMIT:'95',
    WAITLIST_EMAIL_MONTHLY_LIMIT:'2985',
    WAITLIST_SITE_URL: 'https://dishcrave.online',
    RESEND_API_KEY: 'fixture-only',
    WAITLIST_EMAIL_FROM: 'Dishcrave <hello@mail.dishcrave.online>',
  };
  await db.batch([
    db.prepare('DELETE FROM waitlist_email_outbox'),
    db.prepare('DELETE FROM waitlist_tokens'),
    db.prepare('DELETE FROM waitlist_subscribers'),
    db.prepare('DELETE FROM waitlist_email_quota'),
  ]);
});

after(async () => {
  await miniflare?.dispose();
});

async function seed(suffix, { type = 'consumer', locale = 'en', expires = now + 48 * HOUR } = {}) {
  const id = `job-${suffix}`, subscriber = `sub-${suffix}`, email = `${suffix}@example.test`;
  const confirmation = await deriveEmailToken(SECRET, 'confirm', id);
  const unsubscribe = await deriveEmailToken(SECRET, 'unsubscribe', id);
  await db.batch([
    db.prepare(`
      INSERT INTO waitlist_subscribers (id, type, email, normalized_email, status, locale, created_at, updated_at,
        confirmation_job_id, confirmation_expires_at, confirmation_queued_at)
      VALUES (?, ?, ?, ?, 'pending_confirmation', ?, ?, ?, ?, ?, ?)
    `).bind(subscriber, type, email, email, locale, now, now, id, expires, now),
    db.prepare(`
      INSERT INTO waitlist_tokens (hash, subscriber_id, purpose, job_id, created_at, expires_at)
      VALUES (?, ?, 'confirm', ?, ?, ?), (?, ?, 'unsubscribe', ?, ?, NULL)
    `).bind(hash(confirmation), subscriber, id, now, expires, hash(unsubscribe), subscriber, id, now),
    db.prepare(`
      INSERT INTO waitlist_email_outbox (id, subscriber_id, type, locale, recipient_email, recipient_name, restaurant_name,
        created_at, next_attempt_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    `).bind(id, subscriber, type, locale, email, '<b>Fixture</b>', '<img onerror=forbidden>', now, now),
  ]);
  return { id, subscriber, email, confirmation, unsubscribe };
}

test('unconfigured or disabled dispatch leaves pending jobs untouched', async () => {
  const { id } = await seed('unconfigured');
  assert.equal(emailConfigurationReady(env), true);
  assert.equal(emailConfigurationReady({ ...env, WAITLIST_SITE_URL: 'http://dishcrave.example' }), false);
  assert.equal(emailConfigurationReady({ ...env, WAITLIST_EMAIL_LOGO_URL: 'https://foreign.example/logo.png' }), false);
  assert.equal(emailConfigurationReady({ ...env, WAITLIST_EMAIL_DAILY_LIMIT: '101' }), false);
  assert.equal(emailConfigurationReady({ ...env, WAITLIST_EMAIL_DAILY_LIMIT: '0' }), false);
  assert.equal(await emailDeliveryState(env, now), 'queued');
  assert.equal(await emailDeliveryState({ ...env, DB: undefined }, now), 'delayed');
  const neverFetch = () => assert.fail('Expected no provider calls');
  assert.equal((await run(neverFetch, { RESEND_API_KEY: undefined })).state, 'unconfigured');
  assert.equal((await run(neverFetch, { WAITLIST_EMAIL_DAILY_LIMIT: '0' })).state, 'quota_paused');
  assert.equal((await job(id)).status, 'queued');
  assert.equal(await quota(), null);
});

test('provider acceptance stores only sanitized metadata and sends escaped bilingual email with fragment links', async () => {
  const seedResult = await seed('accept', { type: 'business', locale: 'ar' });
  const { id, email, confirmation, unsubscribe } = seedResult;
  assert.match(confirmation, /^[a-f0-9]{64}$/);
  assert.notEqual(confirmation, unsubscribe);
  const summary = await run(async (url, request) => {
    assert.equal(url, 'https://api.resend.com/emails');
    assert.equal(request.redirect, 'manual');
    assert.equal(request.headers['Idempotency-Key'], `dishcrave-waitlist/${id}`);
    const data = JSON.parse(request.body);
    assert.deepEqual(data.to, [email]);
    assert.match(data.html, /<html lang="ar" dir="rtl">/);
    assert.match(data.html, /&lt;img onerror=forbidden&gt;/);
    assert.doesNotMatch(data.html, /<img onerror=forbidden>/);
    for (const [path, token] of [['confirm', confirmation], ['unsubscribe', unsubscribe]]) {
      const link = `https://dishcrave.online/${path}/?lang=ar#token=${token}`;
      assert.ok(data.html.includes(link));
      assert.ok(data.text.includes(link));
      assert.equal(new URL(link).searchParams.has('token'), false);
    }
    return reply({ id: 'provider-accepted' });
  });
  assert.equal(summary.accepted, 1);
  const record = await job(id);
  assert.equal(record.status, 'sent');
  assert.equal(record.provider_id, 'provider-accepted');
  assert.equal(record.attempts, 1);
  assert.equal(record.sent_at, now);
  for (const value of [email, confirmation, unsubscribe]) assert.ok(!JSON.stringify(record).includes(value));
  const storedTokens = await db.prepare('SELECT hash FROM waitlist_tokens WHERE subscriber_id = ?').bind(seedResult.subscriber).all();
  assert.deepEqual(storedTokens.results.map((result) => result.hash).sort(), [hash(confirmation), hash(unsubscribe)].sort());
  assert.equal((await quota()).day_attempts, 1);
});

test('immediate delivery claims only its own job and shares the scheduled drain lease', async () => {
  const backlog = await seed('a-backlog');
  const fresh = await seed('z-fresh');
  const keys = [];
  const provider = async (_url, request) => {
    keys.push(request.headers['Idempotency-Key']);
    return reply({id: 'fixture-provider-id'});
  };
  const immediate = jobId => drainOutbox(env, {now: () => now, fetchImpl: provider, jobId});
  await Promise.all([immediate(fresh.id), immediate(fresh.id)]);
  assert.equal((await job(backlog.id)).status, 'queued');
  assert.equal((await job(fresh.id)).status, 'sent');
  await run(provider);
  const concurrent = await seed('concurrent');
  await Promise.all([run(provider), immediate(concurrent.id)]);
  assert.deepEqual(keys, [fresh, backlog, concurrent].map(({id}) => `dishcrave-waitlist/${id}`));
});

test('does not follow a provider redirect or mark it accepted', async () => {
  const { id } = await seed('redirect');
  const summary = await run(async (_url, request) => {
    assert.equal(request.redirect, 'manual');
    return new Response(null, { status: 307, headers: { Location: 'https://redirect.example' } });
  });
  assert.equal(summary.accepted, 0);
  assert.equal((await job(id)).last_error, 'provider_rejected');
});

test('timeout and malformed provider acceptance retry the same body and key within the idempotency window', async () => {
  const { id } = await seed('ambiguous');
  const requests = [];
  const provider = async (_url, request) => {
    requests.push([request.headers['Idempotency-Key'], request.body]);
    if (requests.length === 1) throw new Error('simulated lost reply containing sensitive provider info');
    if (requests.length === 2) return reply({ details: 'missing required provider ID' });
    return reply({ id: 'existing-provider-id' });
  };
  assert.equal((await run(provider)).retried, 1);
  assert.equal((await job(id)).last_error, 'provider_uncertain');
  assert.equal((await job(id)).uncertain_since, START);
  assert.equal(await emailDeliveryState(env, now), 'delayed');
  now += MINUTE - 1;
  assert.equal((await run(provider)).retried, 0);
  now += 1;
  assert.equal((await run(provider)).retried, 1);
  now += 2 * MINUTE;
  assert.equal((await run(provider)).accepted, 1);
  assert.equal(requests.length, 3);
  assert.deepEqual(requests[0], requests[1]);
  assert.deepEqual(requests[1], requests[2]);
  assert.equal((await quota()).day_attempts, 3);
});

test('provider acceptance can be reconciled after D1 finalization fails', async () => {
  const { id } = await seed('reconcile');
  const calls = [];
  const provider = async (_url, request) => {
    calls.push([request.headers['Idempotency-Key'], request.body]);
    return reply({ id: 'same-provider-id' });
  };
  const simulatedUnavailable = {
    batch: (...args) => db.batch(...args),
    prepare(sql) {
      if (sql.includes('SET status = ?, next_attempt_at = ?, last_error = ?')) {
        return { bind: () => ({ run: () => { throw new Error('fixture D1 outage'); } }) };
      }
      return db.prepare(sql);
    },
  };
  await assert.rejects(run(provider, { DB: simulatedUnavailable }), /fixture D1 outage/);
  assert.equal((await job(id)).status, 'sending');
  now += 2 * MINUTE;
  assert.equal((await run(provider)).accepted, 1);
  assert.deepEqual(calls, [calls[0], calls[0]]);
  assert.equal((await job(id)).provider_id, 'same-provider-id');
});

test('known HTTP quota rejections pause provider requests through the applicable UTC boundary', async () => {
  const { id } = await seed('provider-quota');
  const provider = (name) => async () => reply({ name, message: 'private fixture content' }, 429);
  assert.equal((await run(provider('daily_quota_exceeded'))).state, 'provider_paused');
  assert.equal((await job(id)).next_attempt_at, NEXT_DAY);
  assert.equal((await job(id)).uncertain_since, null);
  assert.equal((await quota()).paused_until, NEXT_DAY);
  now = NEXT_DAY - 1;
  assert.equal((await run(() => assert.fail('Provider paused'))).state, 'quota_paused');
  now = NEXT_DAY;
  assert.equal((await run(provider('monthly_quota_exceeded'))).state, 'provider_paused');
  assert.equal((await job(id)).next_attempt_at, NEXT_MONTH);
  assert.equal((await quota()).paused_until, NEXT_MONTH);
  assert.equal((await job(id)).last_error, 'monthly_quota_exceeded');
  now = NEXT_MONTH;
  // The provider definitively rejected both previous attempts. On recovery,
  // only send once the recipient has a fresh window to act on this link.
  assert.equal((await run(async () => {
    const row = await db.prepare("SELECT expires_at FROM waitlist_tokens WHERE purpose='confirm' AND job_id=?").bind(id).first();
    assert.equal(row.expires_at, NEXT_MONTH + 48 * HOUR);
    return reply({id:'accepted-after-quota'});
  })).accepted, 1);
  assert.equal((await job(id)).provider_id, 'accepted-after-quota');
  assert.equal((await job(id)).attempts, 3);
  assert.equal((await quota()).month_attempts, 1);
});

test('provider rate limit honors Retry-After and invalid recipient errors never store raw provider data', async () => {
  const { id } = await seed('status');
  await run(async () => reply({ name: 'rate_limit_exceeded' }, 429, { 'Retry-After': '240' }));
  assert.equal((await job(id)).next_attempt_at, now + 4 * MINUTE);
  now += 4 * MINUTE;
  assert.equal((await run(async () => reply({ message: 'email / token / raw SQL fixture' }, 422))).failed, 1);
  const record = await job(id);
  assert.equal(record.last_error, 'provider_rejected');
  assert.equal(record.recipient_email, '');
});

test('provider configuration failures pause the queue and recover after credentials change', async () => {
  const { id } = await seed('credentials');
  assert.equal((await run(async () => reply({ name: 'invalid_api_key', message: 'raw fixture' }, 401))).state,
    'provider_paused');
  const retry = await job(id);
  assert.equal(retry.last_error, 'provider_configuration');
  assert.equal(retry.uncertain_since, null);
  assert.equal(await emailDeliveryState(env, now), 'delayed');
  now += 15 * MINUTE;
  assert.equal(await emailDeliveryState(env, now), 'queued');
  assert.equal((await run(async (_url, request) => {
    assert.equal(request.headers.Authorization, 'Bearer rotated-fixture');
    return reply({ id: 'provider-id' });
  }, { RESEND_API_KEY: 'rotated-fixture' })).accepted, 1);
  assert.equal((await job(id)).attempts, 2);
});

test('daily and monthly deployment caps reserve atomically across concurrent dispatchers', async () => {
  const first = await seed('first');
  const second = await seed('second');
  const attempts = [];
  const provider = async (_url, request) => {
    attempts.push(request.headers['Idempotency-Key']);
    return reply({ id: 'provider-id' });
  };
  const caps = { WAITLIST_EMAIL_DAILY_LIMIT: '1', WAITLIST_EMAIL_MONTHLY_LIMIT: '1' };
  await Promise.all([run(provider, caps), run(provider, caps)]);
  assert.equal(attempts.length, 1);
  const jobs = await Promise.all([job(first.id), job(second.id)]);
  assert.equal(jobs.filter((row) => row.status === 'sent').length, 1);
  assert.equal(jobs.filter((row) => row.attempts === 0).length, 1);
  assert.equal((await quota()).month_attempts, 1);
  now = NEXT_DAY;
  assert.equal((await run(provider, caps)).state, 'quota_paused');
  assert.equal(attempts.length, 1);
});

test('parallel dispatchers cannot claim the same due job', async () => {
  const { id } = await seed('concurrent');
  let sent = 0;
  const provider = async () => {
    sent++;
    return reply({ id: 'provider-id' });
  };
  await Promise.all([run(provider), run(provider), run(provider)]);
  assert.equal(sent, 1);
  assert.equal((await job(id)).status, 'sent');
});

test('cancel inactive subscribers, missing or expired tokens, and superseded jobs without sending', async () => {
  const revoked = await seed('revoked');
  const missing = await seed('missing');
  const expired = await seed('expired', { expires: now + 1 });
  const superseded = await seed('superseded');
  await db.batch([
    db.prepare("UPDATE waitlist_subscribers SET status = 'unsubscribed', unsubscribed_at = ? WHERE id = ?").bind(now, revoked.subscriber),
    db.prepare("DELETE FROM waitlist_tokens WHERE subscriber_id = ? AND purpose = 'confirm'").bind(missing.subscriber),
    db.prepare('UPDATE waitlist_subscribers SET confirmation_job_id = ? WHERE id = ?').bind('replacement', superseded.subscriber),
  ]);
  now++;
  assert.equal((await run(() => assert.fail('Inactive outbox job must not send'))).cancelled, 4);
  for (const { id } of [revoked, missing, expired, superseded]) {
    const record = await job(id);
    assert.equal(record.status, 'cancelled');
    assert.equal(record.attempts, 0);
    assert.equal(record.recipient_email, '');
  }
  assert.equal(await quota(), null);
});

test('provider completion cannot restore a job cancelled during an in-flight request', async () => {
  const { id, subscriber } = await seed('cancel-in-flight');
  const result = await run(async () => {
    await db.batch([
      db.prepare("UPDATE waitlist_subscribers SET status = 'unsubscribed', unsubscribed_at = ? WHERE id = ?")
        .bind(now, subscriber),
      db.prepare(`
        UPDATE waitlist_email_outbox SET status = 'cancelled', lease_id = NULL, lease_until = NULL,
          recipient_email = '', recipient_name = '', restaurant_name = '' WHERE id = ?
      `).bind(id),
    ]);
    return reply({ id: 'in-flight-provider-id' });
  });
  assert.equal(result.accepted, 0);
  assert.equal((await job(id)).status, 'cancelled');
  assert.equal((await job(id)).provider_id, null);
});

test('outbox stops after five attempts, changed payload, or the ambiguous send window', async () => {
  const providerError = async () => reply({}, 503);
  const limited = await seed('max-attempts');
  for (let index = 0; index < 5; index++) {
    await run(providerError);
    now += 2 ** index * MINUTE;
  }
  assert.equal((await job(limited.id)).status, 'failed');
  assert.equal((await job(limited.id)).attempts, 5);
  const changed = await seed('payload-change');
  await run(providerError);
  now += MINUTE;
  await run(() => assert.fail('Changed payload must not be sent'), { WAITLIST_EMAIL_LOGO_URL: 'https://dishcrave.online/other.png' });
  assert.equal((await job(changed.id)).last_error, 'delivery_payload_changed');
  const stale = await seed('idempotency-window');
  await run(providerError);
  now += 23 * HOUR;
  await run(() => assert.fail('Expired provider idempotency window'));
  assert.equal((await job(stale.id)).last_error, 'retry_window_closed');
  assert.equal((await job(stale.id)).attempts, 1);
  assert.ok(now < START + DAY);
});

test('unsent 48-hour jobs get a fresh window after a prolonged outage, including legacy queue entries', async () => {
  const legacy = await seed('legacy');
  const current = await seed('current',{type:'business',locale:'ar'});
  await db.prepare("UPDATE waitlist_email_outbox SET template_version=2 WHERE id=?").bind(current.id).run();
  now += 10*DAY;
  const { cleanTemporaryRecords } = await import('../src/security.js');
  await cleanTemporaryRecords(db,now);
  const bodies = {};
  const summary = await run(async (_,opts)=>{
    const payload=JSON.parse(opts.body);
    bodies[payload.to[0]]=payload.text;
    return reply({id:'fixture'});
  });
  assert.equal(summary.accepted,2);
  assert.ok(bodies[current.email].includes('lang=ar&type=business#token='+current.confirmation));
  assert.ok(bodies[legacy.email].includes('lang=en#token='+legacy.confirmation));
  for(const item of [legacy,current]){
    const row=await db.prepare("SELECT t.expires_at,s.confirmation_expires_at FROM waitlist_tokens t JOIN waitlist_subscribers s ON s.id=t.subscriber_id WHERE t.job_id=? AND purpose='confirm'").bind(item.id).first();
    assert.deepEqual(row,{expires_at:now+48*HOUR,confirmation_expires_at:now+48*HOUR});
  }
});

test('ambiguous or suppressed delivery never revives a previously exposed link', async () => {
  const stale = await seed('stale');
  const denied = await seed('denied');
  await db.prepare("UPDATE waitlist_email_outbox SET template_version=2").run();
  now += 48*HOUR;
  await db.prepare('UPDATE waitlist_email_outbox SET uncertain_since=?,attempts=1 WHERE id=?').bind(now-60_000,stale.id).run();
  await db.prepare("UPDATE waitlist_subscribers SET status='suppressed' WHERE id=?").bind(denied.subscriber).run();
  let calls=0;
  const result = await run(async ()=>{calls++;return reply({id:'unexpected'});});
  assert.equal(calls,0);
  assert.equal(result.cancelled,2);
  const latest=await db.prepare("SELECT max(expires_at) AS expiry FROM waitlist_tokens WHERE purpose='confirm'").first();
  assert.equal(latest.expiry,now);
});

test('old dispatcher finishing after midnight cannot reset an already advanced email quota', async () => {
  await seed('midnight');
  await db.prepare("INSERT INTO waitlist_email_quota(id,day,month,day_attempts,month_attempts) VALUES(1,?,?,?,?)")
    .bind('2026-11-19','2026-11',95,95).run();
  let calls=0;
  await run(async ()=>{calls++;return reply({id:'unexpected'});});
  assert.equal(calls,0);
  assert.equal((await quota()).day_attempts,95);
});
