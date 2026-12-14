import assert from 'node:assert/strict';
import test from 'node:test';
import { authenticatedRestaurant, publicRestaurant } from '../src/media/public_discovery.js';
import { syncRestaurantProjection } from '../src/media/restaurant_projection.js';

const address = 'Synthetic branch, Alexandria';
const review = {
  precision: 'branch', address, sourceUrl: 'https://example.test/branch?token=private#secret',
  checkedAt: '2026-01-01', sourceType: 'field_check', confidence: 'high',
  reviewer: 'private-reviewer', method: 'private-method', notes: 'private-notes',
};
const canonical = {
  name: 'Harbor Café', nameAr: 'مقهى الميناء', address, city: 'Alexandria',
  verificationStatus: 'approved', listingKind: 'managed', ownerUid: 'private-owner',
  managerUids: ['private-manager'], applicant: 'private-applicant', evidence: 'private-proof',
  email: 'private-contact@example.test', phone: 'private-phone', submissionHash: 'private-hash',
  menuUpdatedBy: 'private-editor', lastMenuRequest: { id: 'private-request' },
  claimable: true, managementReviewRequired: true,
  publicEmail: 'orders@example.test', publicPhone: '+20 100 123 4567',
  description: 'Coffee and pastries', hours: '09:00–22:00',
  logoId: 'logo-id', coverId: 'cover-id', menuIds: ['menu-id', 'menu-id', { private: true }],
  photoIds: ['photo-id', '../../private'], followerCount: 8, itemReviewCount: 2, itemRatingAverage: 4.5,
  latitude: 31.2, longitude: 29.9, googlePlaceId: 'synthetic-place-id',
  locationEvidence: { ...review, latitude: 31.2, longitude: 29.9 },
  placeIdEvidence: { ...review, placeId: 'synthetic-place-id' },
  research: { researchedAt: '2026-01-01', sources: [{ url: 'https://example.test/research?secret=private', purpose: 'private-purpose' }], notes: 'private-research' },
  menuSourceUrl: 'https://example.test/menu?token=private', menuVerifiedAt: '2026-01-01',
  openingSchedule: {
    address, timezone: 'Africa/Cairo', sourceUrl: 'https://example.test/hours?token=private', checkedAt: '2026-01-01',
    reviewer: 'private-schedule',
    week: { mon: [{ start: '22:00', end: '02:00', reviewer: 'private-window' }], tue: [], wed: [], thu: [], fri: [], sat: [], sun: [] },
    exceptions: { '2026-12-31': [{ start: '00:00', end: '24:00', sourceText: 'private-exception' }] },
  },
  menuItems: [
    { id: 'coffee', name: 'Coffee', category: 'Drinks', priceCents: 5000, currency: 'EGP',
      schemaVersion: 2, reviewStatus: 'approved', description: 'Espresso', sourceText: 'private-ocr',
      sourceMediaId: 'private-scan', sourcePage: 1, warnings: ['private-warning'],
      variants: [{ name: 'Large', priceCents: 7000, sourceText: 'private-variant', reviewer: 'private-reviewer' }],
      modifiers: [{ name: 'Oat milk', priceCents: null, appliesTo: 'Coffee', sourceText: 'private-modifier' }] },
    { id: 'legacy', name: 'Tea', priceCents: 2500, currency: 'EGP' },
    { id: 'pending', name: 'Pending', schemaVersion: 2, reviewStatus: 'pending' },
    { id: 'unreviewed', name: 'Unreviewed', schemaVersion: 2 },
    { id: 'coffee', name: 'Duplicate' },
    { id: '../bad', name: 'Malformed' },
  ],
};

test('authenticated projection publishes only explicitly selected customer fields at every depth', () => {
  const row = authenticatedRestaurant('cafe', canonical);
  assert.equal(row.name, canonical.name);
  assert.equal(row.verificationStatus, 'approved');
  assert.equal(row.claimable, false);
  assert.equal(row.publicEmail, canonical.publicEmail);
  assert.equal(row.publicPhone, canonical.publicPhone);
  assert.equal(row.logoId, 'logo-id');
  assert.equal(row.coverId, 'cover-id');
  assert.deepEqual(row.menuIds, ['menu-id']);
  assert.deepEqual(row.photoIds, ['photo-id']);
  assert.equal(row.followerCount, 8);
  assert.equal(row.itemRatingAverage, 4.5);
  assert.deepEqual(row.menuItems.map(item => item.id), ['coffee', 'legacy']);
  assert.deepEqual(row.menuItems[0], {
    id: 'coffee', name: 'Coffee', category: 'Drinks', description: 'Espresso', priceCents: 5000, currency: 'EGP',
    schemaVersion: 2, reviewStatus: 'approved', variants: [{ name: 'Large', priceCents: 7000 }],
    modifiers: [{ name: 'Oat milk', priceCents: null, appliesTo: 'Coffee' }],
  });
  assert.deepEqual(row.openingSchedule.week.mon, [{ start: '22:00', end: '02:00' }]);
  assert.deepEqual(row.openingSchedule.exceptions['2026-12-31'], [{ start: '00:00', end: '24:00' }]);
  assert.equal(row.locationEvidenceVerified, true);
  assert.equal(row.placeIdEvidenceVerified, true);
  assert.equal(row.latitude, 31.2);
  assert.equal(row.googlePlaceId, 'synthetic-place-id');
  assert.deepEqual(row.locationEvidence, {
    precision: 'branch', address, latitude: 31.2, longitude: 29.9,
    sourceUrl: 'https://example.test/branch', checkedAt: '2026-01-01', sourceType: 'field_check', confidence: 'high',
  });
  assert.deepEqual(row.placeIdEvidence, {
    precision: 'branch', address, placeId: 'synthetic-place-id',
    sourceUrl: 'https://example.test/branch', checkedAt: '2026-01-01', sourceType: 'field_check', confidence: 'high',
  });
  assert.doesNotMatch(JSON.stringify(row), /private|sourceText|sourceMediaId|reviewer|ownerUid|managerUids|managementReviewRequired|lastMenuRequest|submissionHash/);
});

test('guest discovery remains explicit opt-in and excludes authenticated-only fields', () => {
  assert.equal(publicRestaurant('cafe', canonical), null);
  assert.ok(authenticatedRestaurant('cafe', { ...canonical, publicDiscovery: false }));
  const guest = publicRestaurant('cafe', { ...canonical, publicDiscovery: true }, { detail: true });
  assert.deepEqual(guest.menuItems[0], { id: 'coffee', name: 'Coffee', category: 'Drinks', priceCents: 5000, currency: 'EGP' });
  for (const key of ['claimable', 'logoId', 'coverId', 'menuIds', 'photoIds', 'publicEmail', 'publicPhone', 'googlePlaceId', 'placeIdEvidence', 'placeIdEvidenceVerified']) {
    assert.equal(Object.hasOwn(guest, key), false, key);
  }
  assert.doesNotMatch(JSON.stringify(guest), /private|reviewer|sourceText|sourceMediaId/);
});

test('visibility and claims follow canonical state; legacy discoverable rows remain visible', () => {
  for (const state of [null, {}, { ...canonical, suspended: true }, { ...canonical, deleted: true },
    { ...canonical, deletedAt: new Date() }, { ...canonical, status: 'deleted' },
    ...['pending', 'draft', 'rejected', 'changes_requested', 'suspended', 'deleted'].map(verificationStatus => ({ ...canonical, verificationStatus }))]) {
    assert.equal(authenticatedRestaurant('cafe', state), null);
  }
  const legacy = authenticatedRestaurant('legacy', { name: 'Legacy Café' });
  assert.equal(legacy.verificationStatus, 'unclaimed');
  assert.equal(legacy.claimable, false);
  const unclaimed = { name: 'Directory Café', verificationStatus: 'unclaimed', listingKind: 'unclaimed', managerUids: [] };
  assert.equal(authenticatedRestaurant('cafe', unclaimed).claimable, true);
  assert.equal(authenticatedRestaurant('cafe', { ...unclaimed, managerUids: ['manager'] }).claimable, false);
  assert.equal(authenticatedRestaurant('cafe', { ...unclaimed, ownerUid: 'owner' }).claimable, false);
  assert.equal(authenticatedRestaurant('cafe', { ...unclaimed, listingKind: 'managed' }).claimable, false);
  assert.equal(authenticatedRestaurant('cafe', { ...unclaimed, verificationStatus: 'approved', managementReviewRequired: true }).claimable, true);
  assert.equal(authenticatedRestaurant('cafe', { ...unclaimed, verificationStatus: 'approved', claimable: true }).claimable, false);
});

test('unreviewed, mismatched or malformed location evidence cannot publish a pin or place ID', () => {
  for (const changes of [
    { locationEvidence: null, placeIdEvidence: null },
    { locationEvidence: { ...canonical.locationEvidence, reviewer: undefined }, placeIdEvidence: { ...canonical.placeIdEvidence, method: '' } },
    { locationEvidence: { ...canonical.locationEvidence, checkedAt: '2999-01-01' }, placeIdEvidence: { ...canonical.placeIdEvidence, placeId: 'other-place' } },
    { address: 'Different branch' },
    { locationEvidence: { ...canonical.locationEvidence, sourceUrl: 'https://user:pass@example.test' }, placeIdEvidence: { ...canonical.placeIdEvidence, sourceUrl: 'http://example.test' } },
  ]) {
    const row = authenticatedRestaurant('cafe', { ...canonical, ...changes, locationEvidenceVerified: true, placeIdEvidenceVerified: true });
    assert.equal(row.locationEvidenceVerified, false);
    assert.equal(row.placeIdEvidenceVerified, false);
    for (const key of ['latitude', 'longitude', 'locationEvidence', 'googlePlaceId', 'placeIdEvidence']) assert.equal(Object.hasOwn(row, key), false, key);
  }
});

// Local fixture models a transaction retry with a newer canonical snapshot.
// No credentials, network or shared emulator are involved.
test('sync reads canonical state inside every transaction attempt, replaces, and deletes unavailable projections', async () => {
  const root = 'restaurants/cafe', target = 'publicRestaurants/cafe';
  const records = new Map([[root, canonical], [target, { obsoletePrivateField: 'private' }]]);
  let reads = 0, committedWrites = 0, retry = true;
  const db = {
    doc: path => path,
    async runTransaction(callback) {
      for (;;) {
        const writes = [];
        const result = await callback({
          async getAll(...refs) {
            assert.deepEqual(refs, [root, target]);
            reads++;
            return refs.map(ref => {
              const data = records.get(ref);
              return { exists: records.has(ref), data: () => data };
            });
          },
          set(ref, value, options) {
            assert.equal(ref, target);
            assert.equal(options, undefined);
            writes.push(() => records.set(ref, value));
          },
          delete(ref) { assert.equal(ref, target); writes.push(() => records.delete(ref)); },
        });
        if (retry) {
          retry = false;
          records.set(root, { ...canonical, name: 'New canonical name', logoId: undefined });
          continue;
        }
        writes.forEach(write => write());
        committedWrites += writes.length;
        return result;
      }
    },
  };
  assert.equal(await syncRestaurantProjection(db, 'cafe'), true);
  assert.equal(reads, 2);
  assert.equal(records.get(target).name, 'New canonical name');
  assert.equal(Object.hasOwn(records.get(target), 'obsoletePrivateField'), false);
  assert.equal(Object.hasOwn(records.get(target), 'logoId'), false);
  assert.equal(await syncRestaurantProjection(db, 'cafe'), true);
  assert.equal(committedWrites, 1);
  records.set(root, { ...canonical, suspended: true });
  assert.equal(await syncRestaurantProjection(db, 'cafe'), false);
  assert.equal(records.has(target), false);
  assert.equal(await syncRestaurantProjection(db, 'cafe'), false);
  assert.equal(committedWrites, 2);
  records.set(root, canonical);
  assert.equal(await syncRestaurantProjection(db, 'cafe'), true);
  records.delete(root);
  assert.equal(await syncRestaurantProjection(db, 'cafe'), false);
  assert.equal(records.has(target), false);
  assert.equal(committedWrites, 4);
  await assert.rejects(syncRestaurantProjection(db, '../cafe'));
});

test('restaurant ratings are allowlisted from complete, consistent customer buckets only', () => {
  const valid = { count: 2, average: 3, distribution: [1, 0, 0, 0, 1] };
  for (const project of [publicRestaurant, authenticatedRestaurant]) {
    const render = customerRating => project('cafe', { ...canonical, publicDiscovery: true, customerRating });
    assert.deepEqual(render({ ...valid, internal: 'hidden' }).customerRating, valid);
    for (const incomplete of [null, undefined, { ...valid, count: 9 }, { ...valid, average: 4 },
      { ...valid, distribution: [1, 0, 0, 0, 1, 0] }, { ...valid, distribution: [1, .5, -1, .5, 1] }]) {
      assert.equal(Object.hasOwn(render(incomplete), 'customerRating'), false);
    }
  }
});
