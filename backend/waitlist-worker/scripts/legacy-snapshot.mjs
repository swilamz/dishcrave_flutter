import { readFile, stat } from 'node:fs/promises';
import { DatabaseSync } from 'node:sqlite';
import { pathToFileURL } from 'node:url';
import { normalizeEmail, isValidEmailFormat } from '../../src/waitlist/validation.js';

const statusValues = new Set([
  'pending_confirmation', 'registered', 'invited', 'converted', 'unsubscribed', 'suppressed',
]);
const confirmedStatuses = new Set(['registered', 'invited', 'converted']);
const stoppedStatuses = new Set(['unsubscribed', 'suppressed']);
const columns = [
  'id', 'type', 'email', 'normalized_email', 'status', 'locale', 'first_name', 'city',
  'platform', 'restaurant_name', 'contact_name', 'phone', 'business_role', 'branch_count',
  'website_or_social', 'source', 'campaign', 'marketing_consent', 'consent_at', 'consent_version',
  'created_at', 'updated_at', 'confirmed_at', 'unsubscribed_at', 'confirmation_queued_at',
];

class SnapshotError extends Error {}
function requireRecord(condition, field) {
  if (!condition) throw new SnapshotError(`Invalid legacy snapshot field: ${field}`);
}

function timestamp(value, field, required = false) {
  if (value == null && !required) return null;
  const time = value && typeof value === 'object' &&
    Number.isSafeInteger(value.seconds) && Number.isInteger(value.nanoseconds) &&
    value.nanoseconds >= 0 && value.nanoseconds < 1e9
    ? value.seconds * 1000 + Math.floor(value.nanoseconds / 1e6)
    : value;
  requireRecord(Number.isSafeInteger(time) && time >= 0, field);
  return time;
}

function text(value, field) {
  if (value == null) return '';
  requireRecord(typeof value === 'string' && value.length <= 2000 && !value.includes('\0'), field);
  return value;
}

function entry(source) {
  const email = normalizeEmail(source.email);
  requireRecord(typeof source.id === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(source.id), 'id');
  requireRecord(isValidEmailFormat(email) && (
    source.normalizedEmail == null || normalizeEmail(source.normalizedEmail) === email
  ), 'email');
  requireRecord(['consumer', 'business'].includes(source.type), 'type');
  requireRecord(statusValues.has(source.status), 'status');
  const created = timestamp(source.createdAt, 'createdAt', true);
  const updated = timestamp(source.updatedAt, 'updatedAt', true);
  const confirmed = timestamp(source.confirmedAt, 'confirmedAt');
  const unsubscribed = timestamp(source.unsubscribedAt, 'unsubscribedAt');
  const consent = timestamp(source.consentAt, 'consentAt');
  const consentVersion = text(source.consentVersion, 'consentVersion');
  const queued = timestamp(source.lastConfirmationSentAt, 'lastConfirmationSentAt');
  requireRecord(updated >= created &&
    [confirmed, unsubscribed, consent, queued].every(time => time == null || time >= created),
  'timestamp order');
  requireRecord((confirmed != null) === (source.confirmationStatus === 'confirmed') &&
    (!confirmedStatuses.has(source.status) || confirmed != null) &&
    (source.status !== 'pending_confirmation' || confirmed == null),
  'confirmation state');
  requireRecord(source.status !== 'unsubscribed' || unsubscribed != null, 'unsubscription state');
  requireRecord((consent == null) === (consentVersion === ''), 'consent provenance');
  const locale = source.locale || 'en';
  const platform = source.platform || '';
  const branches = source.branchCount ?? null;
  requireRecord(['en', 'ar'].includes(locale), 'locale');
  requireRecord(['', 'ios', 'android', 'both'].includes(platform), 'platform');
  requireRecord(branches == null || (Number.isInteger(branches) && branches >= 1 && branches <= 500),
    'branchCount');
  return [
    source.id, source.type, email, email, source.status, locale,
    text(source.firstName, 'firstName'), text(source.city, 'city'), platform,
    text(source.restaurantName, 'restaurantName'), text(source.contactName, 'contactName'),
    text(source.phone, 'phone'), text(source.role, 'role'), branches,
    text(source.websiteOrSocial, 'websiteOrSocial'), text(source.source, 'source'), text(source.campaign, 'campaign'),
    Number(source.marketingConsent === true && !stoppedStatuses.has(source.status)),
    consent, consentVersion || null, created, updated, confirmed, unsubscribed, queued,
  ];
}

function plan(snapshot) {
  requireRecord(snapshot && Array.isArray(snapshot.entries), 'entries');
  const entries = new Map();
  const identities = new Set();
  const statuses = Object.create(null);
  for (const source of snapshot.entries) {
    requireRecord(source && typeof source === 'object', 'subscriber');
    const fields = entry(source);
    const identity = `${source.type}:${fields[3]}`;
    requireRecord(!entries.has(source.id) && !identities.has(identity), 'duplicate subscriber identity');
    entries.set(source.id, { fields, tokens: [] });
    identities.add(identity);
    statuses[source.status] = (statuses[source.status] ?? 0) + 1;
  }
  const hashes = new Set();
  for (const [key, purpose] of [
    ['confirmations', 'confirm'], ['unsubscribes', 'unsubscribe'], ['followUps', 'profile'],
  ]) {
    const records = snapshot[key] ?? [];
    requireRecord(Array.isArray(records), key);
    for (const record of records) {
      const subscriber = entries.get(record?.entryId);
      requireRecord(subscriber != null && /^[a-f0-9]{64}$/.test(record.hash ?? '') &&
        !hashes.has(record.hash) && (purpose !== 'confirm' || record.type === subscriber.fields[1]),
      `${key} hash, purpose or subscriber`);
      const created = timestamp(record.createdAt ?? subscriber.fields[20], `${key}.createdAt`, true);
      const expires = timestamp(record.expiresAt, `${key}.expiresAt`, purpose !== 'unsubscribe');
      const used = timestamp(record.usedAt, `${key}.usedAt`);
      requireRecord((expires == null || expires > created) && (used == null || used >= created), key);
      hashes.add(record.hash);
      subscriber.tokens.push([record.hash, record.entryId, purpose, created, expires, used]);
    }
  }
  return { entries, tokenCount: hashes.size, statuses };
}

export function importLegacySnapshot(snapshot, { db } = {}) {
  const { entries, statuses, tokenCount } = plan(snapshot);
  const result = {
    mode: db ? 'local-sqlite-apply' : 'dry-run',
    subscribers: entries.size, tokenCount, byStatus: statuses, inserted: 0, skipped: 0,
  };
  if (!db) return result;
  const existing = db.prepare('SELECT type, normalized_email FROM waitlist_subscribers WHERE id = ?');
  const identity = db.prepare('SELECT id FROM waitlist_subscribers WHERE type = ? AND normalized_email = ?');
  const insert = db.prepare(`
    INSERT INTO waitlist_subscribers (${columns.join(', ')})
    VALUES (${columns.map(() => '?').join(', ')})
  `);
  const insertToken = db.prepare(`
    INSERT INTO waitlist_tokens (hash, subscriber_id, purpose, created_at, expires_at, used_at)
    VALUES (?, ?, ?, ?, ?, ?)
  `);
  db.exec('BEGIN IMMEDIATE');
  try {
    for (const [id, { fields, tokens }] of entries) {
      const [, type, , email] = fields;
      const current = existing.get(id);
      if (current) {
        requireRecord(current.type === type && current.normalized_email === email, 'destination identity conflict');
        result.skipped++;
        continue;
      }
      requireRecord(!identity.get(type, email), 'destination duplicate');
      insert.run(...fields);
      for (const token of tokens) insertToken.run(...token);
      result.inserted++;
    }
    db.exec('COMMIT');
    return result;
  } catch (error) {
    db.exec('ROLLBACK');
    if (error instanceof SnapshotError) throw error;
    throw new SnapshotError('Local import rolled back because a destination constraint failed.');
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [snapshotPath, option, databasePath, extra] = process.argv.slice(2);
  let db;
  try {
    if (!snapshotPath || extra || (option != null && (option !== '--apply-local' || !databasePath))) {
      throw new SnapshotError('Usage: node scripts/legacy-snapshot.mjs private-snapshot.json [--apply-local isolated.sqlite]');
    }
    const snapshot = JSON.parse(await readFile(snapshotPath, 'utf8'));
    if (option) {
      if (!(await stat(databasePath)).isFile()) throw new SnapshotError('Use an existing isolated SQLite database.');
      db = new DatabaseSync(databasePath);
      db.exec('PRAGMA foreign_keys = ON');
    }
    console.log(JSON.stringify(importLegacySnapshot(snapshot, { db }), null, 2));
  } catch (error) {
    console.error(error instanceof SnapshotError ? error.message : 'Could not read the private snapshot or isolated database.');
    process.exitCode = 1;
  } finally {
    db?.close();
  }
}
