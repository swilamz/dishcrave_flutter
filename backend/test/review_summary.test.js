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
  assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe'), { count: 121, average: 4 });
  assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe', 'coffee'), { count: 2, average: 3 });
  assert.deepEqual(await customerReviewSummary(db, 'fixture-cafe', 'tea'), { count: 0, average: null });
  for (const [restaurantId, itemId] of [['hidden'], ['missing'], ['fixture-cafe', 'hidden']]) {
    await assert.rejects(customerReviewSummary(db, restaurantId, itemId), { status: 404 });
  }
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
  assert.deepEqual(await first.json(), { count: 121, average: 4 });
  assert.deepEqual(await second.json(), { count: 2, average: 3 });
  assert.equal((await fetch(base + '/items/hidden/review-summary', { headers })).status, 404);
});
