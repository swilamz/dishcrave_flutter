import assert from 'node:assert/strict';
import { once } from 'node:events';
import test, { after, before } from 'node:test';
import { assertFails, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { doc, getDoc } from 'firebase/firestore';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { createMediaApp } from '../src/media/app.js';
import { config } from '../src/media/config.js';
import { publicDiscoveryService, publicRestaurant } from '../src/media/public_discovery.js';
import { checkedBranchCoordinates } from '../src/media/restaurant_location_evidence.js';
import { openStorage } from '../src/media/storage.js';

const projectId = 'demo-dishcrave-public-discovery';
const approved = {
  name: 'Harbor Café', nameAr: 'مقهى الميناء', city: 'Alexandria', address: 'Synthetic branch address',
  publicDiscovery: true, verificationStatus: 'approved',
  ownerUid: 'hidden-owner', managerUids: ['hidden-manager'], evidence: 'private-image-reference',
  logoId: 'protected-image', googlePlaceId: 'unchecked-id',
  publicEmail: 'owner@example.test', menuSourceUrl: 'https://example.test/?token=hidden',
  latitude: 31.2, longitude: 29.9,
  menuItems: [
    { id: 'coffee', name: 'Coffee', category: 'Drinks', currency: 'EGP', priceCents: 5000,
      sourceText: 'private-extraction', sourceMediaId: 'hidden-source' },
    { id: 'draft', name: 'Draft item', priceCents: null, reviewStatus: 'pending' },
  ],
};
let env, adminApp, db, service;

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  env = await initializeTestEnvironment({
    projectId, firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  await env.clearFirestore();
  adminApp = initializeApp({ projectId }, projectId);
  db = getFirestore(adminApp);
  service = publicDiscoveryService(db);
  const batch = db.batch();
  for (let i = 1; i <= 30; i++) {
    batch.create(db.doc(`restaurants/cafe-${String(i).padStart(2, '0')}`), {
      ...approved, verificationStatus: i === 24 ? 'pending' : 'approved',
    });
  }
  batch.create(db.doc('restaurants/private'), { ...approved, publicDiscovery: false });
  batch.create(db.doc('restaurants/cafe-01/reviews/shared'), {
    publicDiscovery: true, rating: 4, text: 'The cappuccino was good.', uid: 'private-author',
    createdAt: new Date('2026-11-17T12:00:00Z'),
  });
  batch.create(db.doc('restaurants/cafe-01/reviews/shared-new'), {
    publicDiscovery: true, rating: 5, text: 'The flat white was excellent.', uid: 'another-author',
    createdAt: new Date('2026-11-18T12:00:00Z'),
  });
  batch.create(db.doc('restaurants/cafe-01/reviews/business-authored'), {
    publicDiscovery: true, rating: 1, text: 'Business-authored review.', uid: 'business-author',
    authorRestaurantId: 'another-restaurant', createdAt: new Date('2026-11-19T12:00:00Z'),
  });
  batch.create(db.doc('restaurants/cafe-01/reviews/signed-in-only'), {
    rating: 2, text: 'Signed-in audience only.', uid: 'second-author',
  });
  await batch.commit();
});

after(async () => {
  await env?.cleanup();
  if (adminApp) await deleteApp(adminApp);
});

test('the public projection copies selected public fields only and requires reviewed pin evidence', () => {
  const record = publicRestaurant('cafe', approved, { detail: true });
  assert.deepEqual(record.menuItems, [{ id: 'coffee', name: 'Coffee', category: 'Drinks', currency: 'EGP', priceCents: 5000 }]);
  assert.doesNotMatch(JSON.stringify(record), /hidden|owner|protected|private|latitude|draft|unchecked/);
  assert.equal(record.menuSourceUrl, 'https://example.test/');
  const locationEvidence = {
    precision: 'branch', address: approved.address, latitude: 31.2, longitude: 29.9,
    sourceUrl: 'https://example.test/branch?access_token=guest-visible#internal', checkedAt: '2026-11-17',
    sourceType: 'field_check', confidence: 'high', method: 'Confirmed against the branch entrance', reviewer: 'Test reviewer',
  };
  const reviewed = publicRestaurant('cafe', {
    ...approved, latitude: 31.2, longitude: 29.9, locationEvidence,
  });
  assert.equal(reviewed.latitude, 31.2);
  assert.equal(reviewed.locationEvidenceVerified, true);
  assert.deepEqual(reviewed.locationEvidence, {
    precision: 'branch', address: approved.address, latitude: 31.2, longitude: 29.9,
    sourceUrl: 'https://example.test/branch', checkedAt: '2026-11-17', sourceType: 'field_check',
    confidence: 'high',
  });
  const trustedDetails = publicRestaurant('cafe', {
    ...approved,
    menuCoverage: 'partial',
    menuScope: 'brand',
    menuVerifiedAt: '2026-11-17',
    menuUpdatedAt: '2026-11-16',
    menuSourceUrl: 'https://example.test/menu?token=private#section',
    hours: '10:00–20:00',
    hoursEvidence: {
      hours: '10:00–20:00', sourceUrl: 'https://example.test/hours?key=secret', checkedAt: '2026-11-17',
    },
    restaurantAvailability: 'temporarily_closed',
    availabilityEvidence: {
      availability: 'temporarily_closed', sourceUrl: 'https://example.test/status?key=secret', checkedAt: '2026-11-17',
    },
    openingSchedule: {
      timezone: 'Africa/Cairo',
      week: Object.fromEntries(['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'].map(day => [day, []])),
      address: approved.address, sourceUrl: 'https://example.test/schedule?key=secret', checkedAt: '2026-11-17',
    },
    diningEvidence: {
      address: approved.address, options: ['dine_in', 'not-supported'],
      sourceUrl: 'https://example.test/dining?key=secret', checkedAt: '2026-11-17',
    },
    dietaryEvidence: {
      address: approved.address, options: ['halal'],
      sourceUrl: 'https://example.test/dietary?key=secret', checkedAt: '2026-11-17',
    },
    research: {
      researchedAt: '2026-11-17',
      sources: [{ url: 'https://example.test/research?key=secret#private' }],
    },
  }, { detail: true });
  assert.equal(trustedDetails.menuCoverage, 'partial');
  assert.equal(trustedDetails.menuScope, 'brand');
  assert.equal(trustedDetails.menuSourceUrl, 'https://example.test/menu');
  assert.equal(trustedDetails.menuVerifiedAt, '2026-11-17');
  assert.deepEqual(trustedDetails.hoursEvidence, {
    hours: '10:00–20:00', sourceUrl: 'https://example.test/hours', checkedAt: '2026-11-17',
  });
  assert.deepEqual(trustedDetails.availabilityEvidence, {
    availability: 'temporarily_closed', sourceUrl: 'https://example.test/status', checkedAt: '2026-11-17',
  });
  assert.deepEqual(trustedDetails.diningEvidence.options, ['dine_in']);
  assert.deepEqual(trustedDetails.dietaryEvidence.options, ['halal']);
  assert.equal(trustedDetails.openingSchedule.timezone, 'Africa/Cairo');
  assert.deepEqual(trustedDetails.research.sources, [{ url: 'https://example.test/research' }]);
  assert.equal(checkedBranchCoordinates({ ...approved, latitude: 31.2, longitude: 29.9,
    locationEvidence: { ...locationEvidence, sourceType: undefined } }), null);
  assert.equal(checkedBranchCoordinates({ ...approved, latitude: 31.2, longitude: 29.9,
    locationEvidence: { ...locationEvidence, checkedAt: '2026-12-04' } }, { today: '2026-12-03' }), null);
  assert.equal(publicRestaurant('cafe', { ...approved, locationEvidence, longitude: 30.1 }).latitude, undefined);
  assert.equal(publicRestaurant('cafe', { ...approved, locationEvidence, address: 'New branch' }).latitude, undefined);
  assert.equal(publicRestaurant('cafe', { ...approved, verificationStatus: 'draft' }), null);
});

test('guest schedules validate the canonical shape and expose only reconstructed interval fields', () => {
  const week = Object.fromEntries(['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'].map(day => [day, []]));
  week.mon = [
    { start: '22:00', end: '02:00', reviewerUid: 'private-reviewer', sourceText: 'private note' },
    { start: '09:00', end: '24:00', internalId: 'secret-window-id' },
  ];
  const exceptions = {
    '2026-12-01': [{ start: '00:00', end: '08:30', evidence: 'private-evidence' }],
  };
  const source = {
    timezone: 'Africa/Cairo', week, exceptions, address: approved.address,
    sourceUrl: 'https://example.test/hours?token=private', checkedAt: '2026-11-17', reviewerUid: 'secret-reviewer',
  };
  const projected = publicRestaurant('cafe', { ...approved, openingSchedule: source }).openingSchedule;
  assert.deepEqual(projected, {
    timezone: 'Africa/Cairo',
    week: {
      mon: [{ start: '22:00', end: '02:00' }, { start: '09:00', end: '24:00' }],
      tue: [], wed: [], thu: [], fri: [], sat: [], sun: [],
    },
    exceptions: { '2026-12-01': [{ start: '00:00', end: '08:30' }] },
    address: approved.address, sourceUrl: 'https://example.test/hours', checkedAt: '2026-11-17',
  });
  assert.doesNotMatch(JSON.stringify(projected), /private|secret|reviewer|evidence|internalId/);

  const invalidSchedules = [
    { ...source, timezone: 'Not/A_Timezone' },
    { ...source, week: { ...week, extra: [] } },
    { ...source, week: { ...week, mon: [{ start: '24:00', end: '02:00' }] } },
    { ...source, week: { ...week, mon: [{ start: '09:60', end: '10:00' }] } },
    { ...source, week: { ...week, mon: [{ start: '09:00', end: '09:00' }] } },
    { ...source, week: { ...week, mon: Array(9).fill({ start: '09:00', end: '10:00' }) } },
    { ...source, exceptions: { '2026-02-30': [] } },
    { ...source, exceptions: Object.fromEntries(Array.from({ length: 101 }, (_, i) => [`2026-01-${String(i + 1).padStart(2, '0')}`, []])) },
  ];
  for (const openingSchedule of invalidSchedules) {
    assert.equal(publicRestaurant('cafe', { ...approved, openingSchedule }).openingSchedule, undefined);
  }
});

test('bounded pages keep hidden cursor boundaries without exposing hidden records', async () => {
  const first = await service.page({});
  assert.equal(first.restaurants.length, 23);
  assert.equal(first.restaurants.at(-1).id, 'cafe-23');
  assert.equal(first.next, 'cafe-24');
  const second = await service.page({ after: first.next });
  assert.deepEqual(second.restaurants.map(row => row.id), ['cafe-25', 'cafe-26', 'cafe-27', 'cafe-28', 'cafe-29', 'cafe-30']);
  assert.equal(second.next, null);
  await assert.rejects(service.page({ after: ['cafe-24'] }), { status: 400 });
  await assert.rejects(service.detail('private'), { status: 404 });
  await assert.rejects(service.detail('cafe-24'), { status: 404 });
  const client = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(client, 'restaurants/cafe-01')));
});

test('guest read routes are disabled by default and write/media paths still require authentication', async () => {
  for (const enabled of [false, true]) {
    const root = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-test-guest-'));
    const settings = config({ MEDIA_STORAGE_ROOT: root, PUBLIC_DISCOVERY_ENABLED: String(enabled) });
    const storage = await openStorage(settings);
    const app = createMediaApp({ config: settings,
      services: { publicDiscovery: service }, storage });
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    try {
      const request = (path, init) => fetch(`http://127.0.0.1:${server.address().port}${path}`, init);
      const result = await request('/v1/discovery/restaurants/cafe-01');
      assert.equal(result.status, enabled ? 200 : 401);
      if (enabled) {
        assert.equal(result.headers.get('cache-control'), 'private, no-store');
        const detail = await result.json();
        assert.equal(detail.restaurant.id, 'cafe-01');
        assert.deepEqual(detail.reviews, [
          { rating: 5, text: 'The flat white was excellent.', createdAt: '2026-11-18' },
          { rating: 4, text: 'The cappuccino was good.', createdAt: '2026-11-17' },
        ]);
      }
      assert.equal((await request('/v1/business/restaurants/cafe-01/save', { method: 'PUT' })).status, 401);
      assert.equal((await request('/v1/media/protected-image')).status, 401);
      assert.equal((await request('/v1/discovery/restaurants/cafe-01', { method: 'POST' })).status, 401);
    } finally {
      await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
      await storage.close();
      await rm(root, { recursive: true, force: true });
    }
  }
});
