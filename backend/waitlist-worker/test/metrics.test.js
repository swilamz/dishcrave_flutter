import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {after, before, beforeEach, test} from 'node:test';
import {Miniflare} from 'miniflare';
import {metricsSql} from '../scripts/owner-metrics.mjs';
import {deriveEmailToken} from '../src/email.js';
import {recordEvent} from '../src/security.js';
import {confirm, signup, unsubscribe} from '../src/store.js';
import {eventFields} from '../src/validation.js';

let local, db;
const day = 86_400_000;
const start = Math.floor(Date.now() / day) * day - 4 * day;
const date = ms => new Date(ms).toISOString().slice(0, 10);
const env = {TOKEN_SIGNING_SECRET:'local-synthetic-signing-secret-fixture', WAITLIST_CONSENT_VERSION:'fixture'};
const consumer = {email:'fixture@example.test', locale:'en', campaign:'whatsapp'};
const token = (purpose, job) => deriveEmailToken(env.TOKEN_SIGNING_SECRET, purpose, job.queuedJobId);
const statements = sql => sql.split(';').map(s => s.trim()).filter(Boolean).map(s => db.prepare(s));

before(async () => {
  local = new Miniflare({modules:true, script:'export default {fetch(){return new Response()}}',
    d1Databases:{DB:'isolated-metrics'}});
  db = await local.getD1Database('DB');
  for (const file of ['0001_waitlist.sql','0002_outbox.sql','0003_interests.sql']) {
    await db.batch(statements(await readFile(new URL('../migrations/'+file, import.meta.url),'utf8')));
  }
});
after(async () => {await local?.dispose();});
beforeEach(async () => {
  await db.batch(['consent_history','subscribers','metrics','rate_limits','email_quota']
    .map(table => db.prepare('DELETE FROM waitlist_' + table)));
});

async function report(mode='production') {
  // Execute the actual read-only D1 Console SQL on the private fixture.
  const sql = metricsSql(mode);
  assert.doesNotMatch(sql, /\b(?:DELETE|UPDATE|INSERT|DROP|ALTER)\b/i);
  const [totals, delivery, capacity, funnel, events] = await db.batch(statements(sql));
  return {overview:totals.results[0], jobs:delivery.results, budget:capacity.results[0],
    conversions:funnel.results, interactions:events.results};
}

test('duplicate, dual-interest and reconfirmation preserve first-touch counts per role', async () => {
  const first = await signup(db,env,'consumer',consumer,{now:start});
  const repeat = {...consumer,campaign:'facebook'};
  await signup(db,env,'consumer',repeat,{now:start+1});
  const business = await signup(db,env,'business',{...consumer,locale:'ar',campaign:'instagram',
    restaurantName:'Fixture Kitchen',city:'Alexandria'},{now:start+2});
  const pending = await report();
  assert.equal(pending.overview.submitted_identities,1);
  assert.equal(pending.overview.pending,2);
  assert.equal(pending.conversions.length,2);
  assert(pending.conversions.every(row => row.event==='accepted' && row.hits===1));
  await confirm(db,await token('confirm',first),start+day,true);
  await confirm(db,await token('confirm',business),start+day,true);
  await unsubscribe(db,await token('unsubscribe',first),start+day+100);
  const optedOut = await report();
  assert.equal(optedOut.overview.unsubscribed,1);
  assert.equal(optedOut.overview.confirmed_consumers,0);
  assert.equal(optedOut.overview.confirmed_businesses,1);
  const next = await signup(db,env,'consumer',repeat,{now:start+2*day});
  await confirm(db,await token('confirm',next),start+3*day);
  const result = await report();
  assert.deepEqual(result.overview,{submitted_interests:2,submitted_identities:1,confirmed_identities:1,
    confirmed_consumers:1,confirmed_businesses:1,pending:0,unsubscribed:0,suppressed_identities:0});
  assert.deepEqual(result.conversions, optedOut.conversions);
  assert.equal(result.conversions.length,4);
  for (const row of result.conversions) {
    assert.equal(row.day,date(row.event==='confirmed'? start+day : start));
    assert.equal(row.source,row.type==='consumer'?'whatsapp':'instagram');
    assert.equal(row.hits,1);
  }
  await db.prepare("UPDATE waitlist_subscribers SET status='suppressed', marketing_consent=0 WHERE type='consumer'").run();
  const suppressed = await report();
  assert.equal(suppressed.overview.suppressed_identities,1);
  assert.equal(suppressed.overview.confirmed_identities,0);
  assert.equal(suppressed.overview.confirmed_businesses,0);
});

test('internal registrations, confirmations and mail jobs stay out of reports, legacy arbitrary sources collapse to other', async () => {
  // Reproduce historical imported rows, bypassing the new campaign schema only here.
  const internal = await signup(db,env,'consumer',{...consumer,campaign:' INTERNAL_RELEASE_TEST_fixture '},{now:start});
  await confirm(db,await token('confirm',internal),start+1);
  await signup(db,env,'business',{...consumer,email:'legacy@example.test',campaign:'legacy@example.test'},{now:start});
  const result = await report();
  assert.equal(result.overview.submitted_interests,1);
  assert.equal(result.overview.confirmed_identities,0);
  assert.deepEqual(result.conversions,[{day:date(start),type:'business',locale:'en',source:'other',event:'accepted',hits:1}]);
  assert.deepEqual(result.jobs,[{status:'queued',last_error:null,jobs:1,oldest_created_ms:start,delayed_over_15m:1}]);
  assert.doesNotMatch(JSON.stringify(result),/@|internal_release_test|fixture/i);
});

test('interaction counters accept only predefined dimensions and cannot create conversions', async () => {
  const click = {event:'cta',campaign:'instagram',locale:'ar'};
  for (const extension of [{event:'accepted'},{event:'confirmed'},{email:consumer.email},
    {token:'private'},{campaign:'internal_release_test_1'},{campaign:consumer.email},{locale:'somewhere'}]) {
    assert.equal(eventFields.safeParse({...click,...extension}).success,false);
  }
  await Promise.all([1,2].map(() => recordEvent({DB:db},eventFields.parse(click),start)));
  const result = await report();
  assert.deepEqual(result.interactions,[{...click,day:date(start),hits:2}]);
  assert.deepEqual(result.conversions,[]);
  assert.equal(result.overview.submitted_identities,0);
});

test('owner capacity SQL handles fresh budgets, stale counters, exhaustion and staging isolation', async () => {
  assert.throws(()=>metricsSql('other'));
  const fresh = (await report()).budget;
  assert.deepEqual(fresh,{signup_remaining:70,resend_remaining:8,email_attempts_today_remaining:95,
    email_attempts_month_remaining:2985,paused_until_utc:null});
  await db.batch(statements(`
    INSERT INTO waitlist_rate_limits VALUES
    ('admission_global','all',unixepoch('now','start of day')*1000,unixepoch('now','+1 day')*1000,5),
    ('resend_global','all',unixepoch('now','start of day')*1000,unixepoch('now','+1 day')*1000,8);
    INSERT INTO waitlist_email_quota VALUES(1,date('now'),strftime('%Y-%m','now'),95,130,0);
  `));
  assert.deepEqual((await report()).budget,{signup_remaining:65,resend_remaining:0,
    email_attempts_today_remaining:0,email_attempts_month_remaining:2855,paused_until_utc:null});
  assert.equal((await report('staging')).budget.signup_remaining,0);
  await db.prepare("UPDATE waitlist_email_quota SET day='2000-01-01', month='2000-01'").run();
  assert.equal((await report()).budget.email_attempts_today_remaining,95);
  assert.equal((await report()).budget.email_attempts_month_remaining,2985);
});
