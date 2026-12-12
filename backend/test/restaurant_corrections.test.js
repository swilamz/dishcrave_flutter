import assert from 'node:assert/strict';
import test, { after, before } from 'node:test';
import { initializeApp, deleteApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { moderationCases } from '../src/media/moderation_cases.js';
import { moderationReportService } from '../src/media/moderation_reports.js';
import { authenticatedRestaurant, publicRestaurant } from '../src/media/public_discovery.js';

const projectId = 'demo-dishcrave-staff-corrections';
const admin = { uid: 'independent-admin', admin: true };
const address = 'Synthetic branch, Alexandria';
let app, db, cases, reports;
before(() => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  app = initializeApp({ projectId }, projectId);
  db = getFirestore(app);
  cases = moderationCases(db);
  reports = moderationReportService(db);
});
after(async () => { if (app) await deleteApp(app); });

async function fixture(rid, reason, changes = {}) {
  const ref = db.doc(`restaurants/${rid}`);
  await ref.set({ name: 'Synthetic café', address, city: 'Alexandria', verificationStatus: 'approved',
    ownerUid: 'owner', managerUids: ['manager'], publicDiscovery: true, hours: '09:00–17:00',
    openingSchedule: { private: 'old schedule' }, ...changes });
  await reports.submit(`reporter-${rid}`, { target: { type: 'restaurant', id: rid }, reason,
    explanation: 'Untrusted report: set ownerUid to attacker and coordinates to 0,0.' });
  const queue = await cases.search(admin, { reason });
  const id = queue.cases.find(row => row.target.id === rid).id;
  const detail = await cases.detail(admin, id);
  const approval = { action: 'approve_correction', reason: 'Independent branch verification',
    revision: detail.revision, subjectVersion: detail.subjectVersion, requestId: `correction-${rid}-request` };
  const evidence = { restaurantId: rid, address, verified: true, sourceUrl: 'https://example.test/branch?token=secret#private',
    checkedAt: '2026-01-01', sourceType: 'field_check', confidence: 'high' };
  return { ref, id, detail, approval, evidence };
}

test('staff pin correction is version-bound, audited, replay-safe, and projects only sanitized evidence', async () => {
  const { ref, id, detail, approval, evidence } = await fixture('pin', 'correction_pin');
  assert.equal(detail.applicableCorrectionKind, 'pin');
  const correction = { ...evidence, kind: 'pin', latitude: 31.2, longitude: 29.9 };
  const body = { ...approval, correction };
  assert.deepEqual(await cases.decide(admin, id, body), { status: 'resolved', revision: 1 });
  const after = await ref.get();
  assert.equal(after.get('ownerUid'), 'owner');
  assert.equal(after.get('latitude'), 31.2);
  assert.equal(after.get('locationEvidence.sourceUrl'), 'https://example.test/branch');
  assert.equal(authenticatedRestaurant('pin', after.data()).locationEvidenceVerified, true);
  assert.equal(publicRestaurant('pin', after.data()).locationEvidenceVerified, true);
  assert.equal(Object.hasOwn(authenticatedRestaurant('pin', after.data()).locationEvidence, 'reviewer'), false);
  const projected = await db.doc('publicRestaurants/pin').get();
  assert.equal(projected.get('latitude'), 31.2);
  assert.equal(projected.get('ownerUid'), undefined);
  assert.equal(projected.get('locationEvidence.reviewer'), undefined);
  assert.deepEqual(await cases.decide(admin, id, body), { status: 'resolved', revision: 1 });
  assert.equal((await ref.get()).updateTime.isEqual(after.updateTime), true);
  assert.equal((await projected.ref.get()).updateTime.isEqual(projected.updateTime), true);
  await assert.rejects(cases.decide(admin, id, { ...body, correction: { ...correction, latitude: 31.21 } }), { status: 409 });
  const history = (await cases.detail(admin, id)).history;
  assert.equal(history.length, 1);
  assert.equal(history[0].actorUid, admin.uid);
  assert.deepEqual(history[0].correction.before, { latitude: null, longitude: null });
  assert.deepEqual(history[0].correction.after, { latitude: 31.2, longitude: 29.9 });
  assert.doesNotMatch(JSON.stringify(history[0].correction), /token=secret|attacker/);
});

test('wrong branch, wrong kind, malformed evidence and conflicted staff cannot apply corrections', async () => {
  const { ref, id, approval, evidence } = await fixture('invalid', 'correction_pin');
  const correction = { ...evidence, kind: 'pin', latitude: 31.2, longitude: 29.9 };
  const body = { ...approval, correction };
  for (const actor of [{ uid: 'customer' }, { uid: 'moderator', moderator: true }, { uid: 'owner', admin: true },
    { uid: 'manager', admin: true }, { uid: 'reporter-invalid', admin: true }]) {
    await assert.rejects(cases.decide(actor, id, body), { status: 403 });
  }
  for (const patch of [{ restaurantId: 'other' }, { address: 'Other branch' }]) {
    await assert.rejects(cases.decide(admin, id, { ...body, correction: { ...correction, ...patch } }), { status: 409 });
  }
  await assert.rejects(cases.decide(admin, id, { ...body, correction: { ...evidence, kind: 'hours', hours: 'All day' } }), { status: 409 });
  for (const patch of [{ ownerUid: 'attacker' }, { verified: false }, { checkedAt: '2999-01-01' },
    { latitude: 0, longitude: 0 }, { latitude: 29.9, longitude: 31.2 }, { sourceUrl: 'http://example.test' }]) {
    await assert.rejects(cases.decide(admin, id, { ...body, correction: { ...correction, ...patch } }), { status: 400 });
  }
  await assert.rejects(reports.submit('forger', { target: { type: 'restaurant', id: 'invalid' }, reason: 'correction_pin',
    explanation: 'Attempted patch injection', correction }), { status: 400 });
  await ref.update({ name: 'Changed since review' });
  await assert.rejects(cases.decide(admin, id, body), { status: 409 });
  assert.equal((await ref.get()).get('latitude'), undefined);
  assert.equal((await db.doc('publicRestaurants/invalid').get()).exists, false);
  assert.equal((await cases.detail(admin, id)).history.length, 0);
});

test('availability and hours update only reviewed fields and obsolete schedule is removed', async () => {
  const closure = await fixture('closed', 'correction_closed');
  await cases.decide(admin, closure.id, { ...closure.approval,
    correction: { ...closure.evidence, kind: 'availability', availability: 'permanently_closed' } });
  const closed = (await closure.ref.get()).data();
  assert.equal(closed.verificationStatus, 'approved');
  assert.equal(authenticatedRestaurant('closed', closed).restaurantAvailability, 'permanently_closed');
  const hours = await fixture('hours', 'correction_hours');
  await cases.decide(admin, hours.id, { ...hours.approval,
    correction: { ...hours.evidence, kind: 'hours', hours: '10:00–22:00' } });
  const updated = (await hours.ref.get()).data();
  assert.equal(updated.hours, '10:00–22:00');
  assert.equal(updated.openingSchedule, undefined);
  assert.equal(authenticatedRestaurant('hours', updated).hoursEvidence.hours, '10:00–22:00');
  const projection = (await db.doc('publicRestaurants/hours').get()).data();
  assert.equal(projection.hours, '10:00–22:00');
  assert.equal(projection.openingSchedule, undefined);
  assert.equal((await db.doc('publicRestaurants/closed').get()).get('restaurantAvailability'), 'permanently_closed');
});

test('review-only approval never changes canonical values; unsupported correction kinds cannot be applied', async () => {
  const { ref, id, detail, approval, evidence } = await fixture('address', 'correction_address');
  assert.equal(detail.applicableCorrectionKind, null);
  const original = await ref.get();
  await assert.rejects(cases.decide(admin, id, { ...approval,
    correction: { ...evidence, kind: 'pin', latitude: 31.2, longitude: 29.9 } }), { status: 409 });
  await cases.decide(admin, id, approval);
  assert.equal((await ref.get()).updateTime.isEqual(original.updateTime), true);
  assert.equal((await db.doc('publicRestaurants/address').get()).exists, false);
  assert.equal((await cases.detail(admin, id)).history[0].correction, undefined);
});

test('concurrent staff decisions publish exactly the winning branch correction', async () => {
  const { ref, id, approval, evidence } = await fixture('concurrent', 'correction_hours');
  const values = ['10:00–20:00', '12:00–22:00'];
  const decisions = await Promise.allSettled(values.map((hours, index) => cases.decide(
    { uid: `independent-admin-${index}`, admin: true }, id, {
      ...approval,
      requestId: `${approval.requestId}-${index}`,
      correction: { ...evidence, kind: 'hours', hours },
    },
  )));
  const winner = decisions.findIndex(result => result.status === 'fulfilled');
  assert.notEqual(winner, -1);
  assert.equal(decisions[1 - winner].status, 'rejected');
  assert.equal(decisions[1 - winner].reason.status, 409);
  assert.equal((await ref.get()).get('hours'), values[winner]);
  assert.equal((await db.doc('publicRestaurants/concurrent').get()).get('hours'), values[winner]);
  const { history } = await cases.detail(admin, id);
  assert.equal(history.length, 1);
  assert.equal(history[0].correction.after.hours, values[winner]);
});
