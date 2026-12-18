import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import test from 'node:test';
import { importLegacySnapshot } from '../scripts/legacy-snapshot.mjs';

const created = 1780000000000;
const hash = token => createHash('sha256').update(token).digest('hex');
const entry = (id, fields = {}) => ({
  id, type: 'consumer', email: `${id}@example.test`, locale: 'ar',
  status: 'pending_confirmation', confirmationStatus: 'pending',
  createdAt: { seconds: created / 1000, nanoseconds: 0 }, updatedAt: created + 500,
  marketingConsent: true, ...fields,
});
const migrations = ['0001_waitlist.sql', '0002_outbox.sql','0003_interests.sql'].map(name =>
  readFileSync(new URL(`../migrations/${name}`, import.meta.url), 'utf8'));

function isolated(t) {
  const db = new DatabaseSync(':memory:');
  t.after(() => db.close());
  db.exec('PRAGMA foreign_keys = ON');
  for (const migration of migrations) db.exec(migration);
  return db;
}

test('empty legacy audit yields a zero-write dry run', () => {
  const result = importLegacySnapshot({ entries: [], confirmations: [], unsubscribes: [] });
  assert.deepEqual({ ...result, byStatus: { ...result.byStatus } }, {
    mode: 'dry-run', subscribers: 0, tokenCount: 0, byStatus: {}, inserted: 0, skipped: 0,
  });
});

test('legacy statuses, consent, timestamps and existing links survive import without queuing email', t => {
  const db = isolated(t);
  const activeHash = hash('old bounded confirmation');
  const unsubscribeHash = hash('old unsubscribe');
  const result = importLegacySnapshot({
    entries: [
      entry('pending', { email: ' First.Last+DishCrave@EXAMPLE.TEST ', consentAt: created, consentVersion: 'legacy-v1' }),
      entry('confirmed', { status: 'registered', confirmationStatus: 'confirmed', confirmedAt: created + 100 }),
      entry('unsubscribed', { status: 'unsubscribed', unsubscribedAt: created + 200 }),
      entry('suppressed', { status: 'suppressed' }),
    ],
    confirmations: [{
      hash: activeHash, entryId: 'pending', type: 'consumer', createdAt: created, expiresAt: created + 172800000,
    }],
    unsubscribes: [{ hash: unsubscribeHash, entryId: 'unsubscribed', createdAt: created }],
  }, { db });
  assert.equal(result.inserted, 4);
  assert.deepEqual({ ...result.byStatus }, { pending_confirmation: 1, registered: 1, unsubscribed: 1, suppressed: 1 });
  const get = id => db.prepare('SELECT * FROM waitlist_subscribers WHERE id = ?').get(id);
  assert.equal(get('pending').normalized_email, 'first.last+dishcrave@example.test');
  assert.equal(get('pending').consent_version, 'legacy-v1');
  assert.equal(get('pending').consent_at, created);
  assert.equal(get('pending').created_at, created);
  assert.equal(get('confirmed').confirmed_at, created + 100);
  assert.equal(get('unsubscribed').unsubscribed_at, created + 200);
  assert.equal(get('unsubscribed').marketing_consent, 0);
  assert.equal(get('suppressed').marketing_consent, 0);
  const token = db.prepare('SELECT * FROM waitlist_tokens WHERE hash = ?').get(activeHash);
  assert.equal(token.job_id, get('pending').confirmation_job_id);
  assert.equal(token.purpose, 'confirm');
  assert.equal(token.expires_at, created + 172800000);
  assert.equal(db.prepare('SELECT purpose FROM waitlist_tokens WHERE hash = ?').get(unsubscribeHash).purpose, 'unsubscribe');
  assert.equal(db.prepare('SELECT count(*) AS total FROM waitlist_email_outbox').get().total, 0);
});

test('source record and token conflicts fail before importing anything', t => {
  const db = isolated(t);
  assert.throws(() => importLegacySnapshot({
    entries: [entry('a'), entry('b', { email: 'A@example.test' })],
  }, { db }), /duplicate subscriber identity/);
  assert.throws(() => importLegacySnapshot({ entries: [entry('malformed', { email: 'invalid' })] }, { db }), /field: email/);
  assert.throws(() => importLegacySnapshot({
    entries: [entry('d', { status: 'registered' })],
  }, { db }), /confirmation state/);
  assert.throws(() => importLegacySnapshot({
    entries: [entry('consumer')],
    confirmations: [{
      hash: hash('mismatch'), entryId: 'consumer', type: 'business', createdAt: created, expiresAt: created + 1000,
    }],
  }, { db }), /subscriber/);
  assert.equal(db.prepare('SELECT count(*) AS total FROM waitlist_subscribers').get().total, 0);
});

test('repeat imports preserve newer unsubscriptions and partial application rolls back', t => {
  const db = isolated(t);
  const snapshot = { entries: [entry('stable')] };
  importLegacySnapshot(snapshot, { db });
  db.prepare(`
    UPDATE waitlist_subscribers SET status = 'unsubscribed', marketing_consent = 0, unsubscribed_at = ?
    WHERE id = 'stable'
  `).run(created + 700);
  assert.equal(importLegacySnapshot(snapshot, { db }).skipped, 1);
  assert.throws(() => importLegacySnapshot({
    entries: [entry('another'), entry('conflicting-id', { email: 'stable@example.test' })],
  }, { db }), /destination duplicate/);
  const rows = db.prepare('SELECT id, status, unsubscribed_at FROM waitlist_subscribers').all().map(row => ({ ...row }));
  assert.deepEqual(rows, [{ id: 'stable', status: 'unsubscribed', unsubscribed_at: created + 700 }]);
});

test('migration 0003 preserves a populated v2 database, including opt-outs, active grants and mail leases', t => {
  const db = new DatabaseSync(':memory:');
  t.after(() => db.close());
  db.exec('PRAGMA foreign_keys = ON');
  db.exec(migrations[0]);
  db.exec(migrations[1]);
  importLegacySnapshot({
    entries: [
      entry('pending',{consentAt:created,consentVersion:'legacy-v1'}),
      entry('active',{status:'registered',confirmationStatus:'confirmed',confirmedAt:created + 50}),
      entry('out',{status:'unsubscribed',unsubscribedAt:created + 100}),
      entry('blocked',{status:'suppressed'}),
    ],
    confirmations: [{hash:hash('prior'),entryId:'pending',type:'consumer',createdAt:created,expiresAt:created+172800000}],
    unsubscribes: [{hash:hash('stop'),entryId:'active',createdAt:created}],
  },{db});
  db.prepare(`
    INSERT INTO waitlist_email_outbox(id,subscriber_id,type,locale,recipient_email,created_at,next_attempt_at,
      status,lease_id,lease_until,attempts,payload_hash,uncertain_since)
    VALUES('job','pending','consumer','ar','pending@example.test',?,?,'sending','lease',?,1,?,?)
  `).run(created,created+3000,created+3000,hash('payload'),created);
  db.exec("INSERT INTO waitlist_email_quota(id,day,month,day_attempts,month_attempts) VALUES(1,'2026-12-10','2026-12',5,50)");
  const snapshot = () => ['subscribers','tokens','email_outbox','email_quota']
    .map(table=>db.prepare('SELECT * FROM waitlist_'+table+' ORDER BY 1').all());
  const [subscribers,tokens,jobs,quota] = snapshot();
  db.exec(migrations[2]);
  const [afterRows,afterTokens,afterJobs,afterQuota] = snapshot();
  assert.deepEqual(afterRows,subscribers);
  assert.deepEqual(afterQuota,quota);
  assert.deepEqual(afterTokens.map(row=>({...row})),tokens.map(row=>({...row,preferences_hash:null,preferences_until:null})));
  assert.deepEqual(afterJobs.map(row=>({...row})),jobs.map(row=>({...row,template_version:1})));
  assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(),[]);
  assert.equal(db.prepare('SELECT confirmed_consumers FROM waitlist_owner_overview').get().confirmed_consumers,1);
});
