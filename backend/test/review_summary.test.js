import assert from 'node:assert/strict';
import { once } from 'node:events';
import { mkdtemp, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import test, { after, before } from 'node:test';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { createMediaApp } from '../src/media/app.js';
import { config, MediaError } from '../src/media/config.js';
import { customerReviewSummary } from '../src/media/review_summary.js';
import { openStorage } from '../src/media/storage.js';

import { socialServices } from '../src/media/social.js';
import { backfillRestaurantProjections } from '../src/media/restaurant_projection.js';
import { migrateBusinessActors } from '../src/media/business_actor_migration.js';
import { publicDiscoveryService } from '../src/media/public_discovery.js';

let app, db;
before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  app = initializeApp({ projectId: 'demo-dishcrave-ratings' }, 'review-summaries');
  db = getFirestore(app);
  const batch = db.batch();
  const cafe = db.doc('restaurants/fixture-cafe');
  batch.set(cafe, {
    name: 'Fixture Cafe', verificationStatus: 'approved',
    menuItems: [
      { id: 'coffee', name: 'Coffee' },
      { id: 'tea', name: 'Tea' },
      { id: 'hidden', name: 'Hidden', schemaVersion: 2, reviewStatus: 'pending' },
    ],
  });
  for (let number = 0; number < 121; number++) {
    batch.set(cafe.collection('reviews').doc(`customer-${number}`), {
      rating: 4,
      ...(number % 2 === 0 ? { authorRestaurantId: null } : {}),
    });
  }
  for (const [index, fields] of [
    { rating: 1, authorRestaurantId: 'other-business' },
    { rating: 1, authorRestaurantId: '' },
    { rating: 1, authorRestaurantId: 42 },
    { rating: null },
    { rating: '4' },
    { rating: 8 },
    { rating: -1 },
    { rating: 2.5 },
    {},
  ].entries()) {
    batch.set(cafe.collection('reviews').doc(`excluded-${index}`), fields);
  }
  for (const [index, fields] of [
    { itemId: 'coffee', rating: 1 },
    { itemId: 'coffee', rating: 5, authorRestaurantId: null },
    { itemId: 'coffee', rating: 5, authorRestaurantId: 'source-business' },
    { itemId: 'coffee', rating: '5' },
    { itemId: 'tea', rating: 5, authorRestaurantId: 'source-business' },
    { itemId: 'hidden', rating: 5 },
  ].entries()) {
    batch.set(cafe.collection('menuItemReviews').doc(`item-${index}`), fields);
  }
  batch.set(db.doc('restaurants/hidden'), { name: 'Hidden', suspended: true });
  await batch.commit();
});
after(async () => {
  if (app) await deleteApp(app);
});

test('customer summaries include old and new personal reviews beyond 100 and exclude business and invalid ratings', async () => {
  assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe'), { count: 121, average: 4, distribution: [0, 0, 0, 121, 0] });
  assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe', 'coffee'), { count: 2, average: 3 });
  assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe', 'tea'), { count: 0, average: null });
  for (const [restaurantId, itemId] of [['hidden'], ['missing'], ['fixture-cafe', 'hidden']]) {
    await assert.rejects(customerReviewSummary(db, restaurantId, itemId), { status: 404 });
  }
});

test('small legacy restaurant returns exact buckets without composite indexes', async () => {
  const cafe = db.collection('restaurants').doc();
  await cafe.set({ name: 'Legacy', verificationStatus: 'unclaimed' });
  // Simulate the production index gap that the emulator does not enforce.
  const aggregateType = cafe.collection('reviews').count().constructor;
  const withoutAggregates = {
    doc: path => db.doc(path),
    runTransaction: (read, options) => db.runTransaction(tx => read({
      get: query => {
        if (query instanceof aggregateType) throw new Error('requires an index');
        return tx.get(query);
      },
    }), options),
  };
  const summary = () => customerReviewSummary(withoutAggregates, cafe.id);
  assert.deepEqual(await summary(), { count: 0, average: null, distribution: [0, 0, 0, 0, 0] });
  const reviews = cafe.collection('reviews');
  for (const [id, row] of Object.entries({
    old: { rating: 3 }, personal: { rating: 5, authorRestaurantId: null },
    business: { rating: 1, authorRestaurantId: 'brand' }, invalid: { rating: 2.5 },
  })) await reviews.doc(id).set(row);
  assert.deepEqual(await summary(), { count: 2, average: 4, distribution: [0, 0, 1, 0, 1] });
});

test('item summaries follow visible review records after moderation', async () => {
  const review = db.doc('restaurants/fixture-cafe/menuItemReviews/item-0');
  const before = (await review.get()).data();
  await review.delete();
  try {
    assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe', 'coffee'), { count: 1, average: 5 });
  } finally {
    await review.set(before);
  }
  assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe', 'coffee'), { count: 2, average: 3 });
});

test('summary endpoints require verified identity and only return the customer totals', async (t) => {
  const root = await mkdtemp(path.join(os.tmpdir(), 'dishcrave-test-ratings-'));
  const settings = config({ MEDIA_STORAGE_ROOT: root, PUBLIC_DISCOVERY_ENABLED: 'true' });
  const storage = await openStorage(settings);
  const services = {
    verify: async (token) => {
      if (token !== 'verified-fixture-token') throw new MediaError(401, 'Invalid fixture identity.');
      return { uid: 'fixture-diner' };
    },
    reviewSummary: (restaurantId, itemId) => customerReviewSummary(db, restaurantId, itemId),
  };
  const server = createMediaApp({ config: settings, storage, services }).listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(async () => {
    await new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
    await storage.close();
    await rm(root, { recursive: true, force: true });
  });
  const base = `http://127.0.0.1:${server.address().port}/v1/business/restaurants/fixture-cafe`;
  for (const method of ['POST', 'DELETE']) {
    assert.equal((await fetch(base + '/reviews', { method })).status, 401);
  }
  const paths = ['/review-summary', '/items/coffee/review-summary'];
  for (const suffix of paths) {
    assert.equal((await fetch(base + suffix)).status, 401);
    assert.equal((await fetch(base + suffix, {
      headers: { Authorization: 'Bearer invalid' },
    })).status, 401);
  }
  const headers = { Authorization: 'Bearer verified-fixture-token' };
  const first = await fetch(base + paths[0], { headers });
  const second = await fetch(base + paths[1], { headers });
  assert.equal(first.status, 200);
  assert.equal(second.status, 200);
  assert.deepEqual(await first.json(), { count: 121, average: 4, distribution: [0, 0, 0, 121, 0] });
  assert.deepEqual(await second.json(), { count: 2, average: 3 });
  assert.equal((await fetch(base + '/items/hidden/review-summary', { headers })).status, 404);
});

test('concurrent ratings stay in sync across edits, deletion, business migration, guest and projection repair', async () => {
  const id = 'rating-lifecycle';
  const cafe = db.doc('restaurants/' + id);
  const projected = db.doc('publicRestaurants/' + id);
  const reviews = cafe.collection('reviews');
  const api = socialServices(db);
  const check = async expected => {
    assert.deepEqual(await customerReviewSummary(db, id), expected);
    assert.deepEqual((await projected.get()).get('customerRating'), expected);
    assert.deepEqual((await cafe.get()).get('customerRating'), expected);
    const guests = await publicDiscoveryService(db).page({});
    assert.deepEqual(guests.restaurants.find(row => row.id === id).customerRating, expected);
  };
  await cafe.set({ name: 'Cafe', verificationStatus: 'approved', publicDiscovery: true,
    ownerUid: 'owner', managerUids: ['operator'], itemRatingAverage: 5, itemReviewCount: 100 });
  for (const uid of ['a', 'b', 'owner', 'operator']) {
    await db.doc('users/' + uid).set({ accountKind: 'reviewer' });
  }
  await reviews.doc('legacy').set({ rating: 2, text: 'Legacy' });
  await reviews.doc('spoof').set({ rating: 1, authorRestaurantId: 'cafe-other' });
  const review = (uid, rating) => api.review(uid, id, { rating, text: 'Review' });
  for (const uid of ['owner', 'operator']) await assert.rejects(review(uid, 5), { status: 403 });
  for (const rating of [0, 6, 2.5, '5']) await assert.rejects(review('a', rating), { name: 'ZodError' });
  await Promise.all([review('a', 3), review('b', 4), review('a', 3)]);
  await check({ count: 3, average: 3, distribution: [0, 1, 1, 1, 0] });
  await Promise.all([review('a', 5), api.deleteReview('b', id)]);
  await api.deleteReview('b', id);
  await check({ count: 2, average: 3.5, distribution: [0, 1, 0, 0, 1] });
  const closing = db.doc('accountClosureJobs/a');
  await closing.set({ status: 'pending' });
  await assert.rejects(review('a', 4), { status: 403 });
  await assert.rejects(api.deleteReview('a', id), { status: 403 });
  await closing.delete();
  const brand = 'brand-test';
  await db.doc('restaurants/' + brand).set({ name: 'Brand', verificationStatus: 'approved', managerUids: ['a'] });
  await assert.rejects(api.review('a', id, { rating: 1, text: 'Switch', authorRestaurantId: brand }), { status: 409 });
  const migration = { entries: [{ path: reviews.doc('a').path, actorUid: 'a', restaurantId: brand, evidence: 'Synthetic reviewed evidence' }] };
  await migrateBusinessActors(db, migration, { backup: async () => {} });
  await db.doc('restaurants/' + brand).update({ managerUids: [] });
  await assert.rejects(review('a', 4), { status: 403 });
  await assert.rejects(api.deleteReview('a', id), { status: 403 });
  await check({ count: 1, average: 2, distribution: [0, 1, 0, 0, 0] });
  await reviews.doc('imported').set({ rating: 4 });
  const dry = await backfillRestaurantProjections(db, { ratings: true });
  assert.ok(dry.ratingChanges >= 1);
  assert.equal((await cafe.get()).get('customerRating.count'), 1);
  await backfillRestaurantProjections(db, { ratings: true, apply: true });
  await check({ count: 2, average: 3, distribution: [0, 1, 0, 1, 0] });
  assert.equal((await backfillRestaurantProjections(db, { ratings: true, apply: true })).ratingChanges, 0);
});
