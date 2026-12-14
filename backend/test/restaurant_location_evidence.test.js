import assert from 'node:assert/strict';
import test from 'node:test';
import {
  checkedBranchCoordinates,
  checkedBranchPlaceId,
  planRestaurantLocations,
  planRestaurantPlaceIds,
} from '../src/media/restaurant_location_evidence.js';

const listing = { id: 'example-branch', city: 'Alexandria', address: 'Fixture branch address',
  ownerUid: 'owner', verificationStatus: 'approved', latitude: null, longitude: null };
const review = { restaurantId: listing.id, address: listing.address, latitude: 31.2, longitude: 29.9,
  precision: 'branch', checkedAt: '2026-11-17', sourceUrl: 'https://example.test/branch',
  sourceType: 'official_locator', confidence: 'high',
  method: 'Matched the source address and branch entrance', reviewer: 'Test reviewer' };
const plan = rows => planRestaurantLocations([listing], rows, { today: '2026-11-29' });

test('a review-only plan keeps current coordinates and proposes only branch evidence fields', () => {
  const [change] = plan([review]);
  assert.equal(change.restaurantId, listing.id);
  assert.deepEqual(change.before, { address: listing.address, latitude: null, longitude: null, locationEvidence: null });
  assert.deepEqual(Object.keys(change.after).sort(), ['latitude', 'locationEvidence', 'longitude']);
  assert.equal(change.after.locationEvidence.reviewer, 'Test reviewer');
  assert.equal(listing.latitude, null);
  assert.deepEqual(checkedBranchCoordinates({ ...listing, ...change.after }), { latitude: 31.2, longitude: 29.9 });
});

test('missing identity, stale address, approximate or reversed coordinates and future claims are refused', () => {
  for (const changed of [
    { restaurantId: 'other-branch' }, { address: 'Previous address' },
    { precision: 'neighborhood' }, { latitude: 29.9, longitude: 31.2 },
    { latitude: 0, longitude: 0 }, { checkedAt: '2026-12-04' },
    { confidence: 'low' },
    { sourceUrl: 'https://user:private@example.test/branch' },
  ]) assert.throws(() => plan([{ ...review, ...changed }]));
  assert.throws(() => plan([review, review]), /Duplicate/);
});

const placeReview = {
  restaurantId: listing.id, address: listing.address, placeId: 'ChIJBc8zSy7F9RQR5mNni7V4Rxs',
  precision: 'branch', checkedAt: '2026-11-17', sourceUrl: 'https://example.test/branch',
  sourceType: 'official_locator', confidence: 'high',
  method: 'Matched the official branch locator', reviewer: 'Test reviewer',
};

test('a reviewed Place ID plan binds the ID to the canonical branch without mutating the catalog', () => {
  const [change] = planRestaurantPlaceIds([listing], [placeReview], { today: '2026-11-29' });
  assert.equal(change.restaurantId, listing.id);
  assert.equal(change.before.googlePlaceId, null);
  assert.equal(change.after.googlePlaceId, placeReview.placeId);
  assert.equal(checkedBranchPlaceId({ ...listing, ...change.after }, { today: '2026-11-29' }), placeReview.placeId);
  assert.equal(listing.googlePlaceId, undefined);
});

test('Place ID planning refuses stale, low-confidence, mismatched and malformed branch evidence', () => {
  for (const changed of [
    { address: 'Another branch' }, { placeId: 'not a valid ID' },
    { confidence: 'low' }, { checkedAt: '2026-12-04' },
  ]) assert.throws(() => planRestaurantPlaceIds([listing], [{ ...placeReview, ...changed }], { today: '2026-11-29' }));
  assert.equal(checkedBranchPlaceId({
    ...listing,
    googlePlaceId: placeReview.placeId,
    placeIdEvidence: { ...placeReview, placeId: placeReview.placeId, restaurantId: undefined },
  }), placeReview.placeId);
});

test('Alexandria expansion pins bind to their own address and only to reviewed coordinates', async () => {
  const { readFile } = await import('node:fs/promises');
  const { restaurants } = JSON.parse(await readFile(new URL('../../data/alexandria_expansion.json', import.meta.url)));
  const evidence = restaurants.filter(row => row.locationEvidence)
    .map(row => ({restaurantId:row.id,...row.locationEvidence}));
  const plan = planRestaurantLocations(restaurants,evidence);
  assert.ok(plan.length>0);
  for (const row of restaurants) {
    const pin=plan.find(p=>p.restaurantId===row.id);
    assert.equal(Boolean(pin),Boolean(checkedBranchCoordinates(row)));
    if (!pin) continue;
    assert.equal(pin.after.latitude,row.latitude);
    assert.equal(pin.after.longitude,row.longitude);
    assert.equal(pin.after.locationEvidence.address,row.address);
    assert.equal(checkedBranchCoordinates({...row,address:'Different branch'}),null);
  }
});
