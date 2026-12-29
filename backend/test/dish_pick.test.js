import test from 'node:test';
import assert from 'node:assert/strict';
import { dishPickService } from '../src/media/dish_pick.js';

function fixture(taste) {
  const records = new Map([
    [
      'publicRestaurants/cafe',
      {
        name: 'Cafe',
        verificationStatus: 'approved',
        ownerUid: 'private',
        menuItems: [
          { id: 'coffee', name: 'Latte', category: 'Coffee', priceCents: 9500, currency: 'EGP' },
          { id: 'tea', name: 'Tea', reviewStatus: 'pending' },
        ],
      },
    ],
    ['users/a', { 'draft.cuisines': ['coffee'] }],
  ]);
  const snap = (path) => ({
    id: path.split('/').pop(),
    get: (k) => records.get(path)?.[k],
    data: () => records.get(path),
  });
  const docs = [
    {
      ref: { path: 'restaurants/cafe/menuItemReviews/one' },
      data: () => ({ uid: 'a', itemId: 'coffee', rating: 2 }),
    },
  ];
  const query = (rows) => ({
    where() { return this; },
    orderBy() { return this; },
    select() {
      return this;
    },
    limit() {
      return this;
    },
    get: async () => ({ docs: rows, size: rows.length }),
  });
  const db = {
    doc: (path) => ({ path, get: async () => snap(path) }),
    collection: (path) => query(path === 'publicRestaurants' ? [snap('publicRestaurants/cafe')] : path.endsWith('/menuItemReviews') ? docs : []),
    runTransaction: (fn) =>
      fn({ get: (ref) => ref.get(), set: (ref, value) => records.set(ref.path, value) }),
  };
  return dishPickService(db, taste ?? {
    matches: async (uid, target, emit) => {
      if (uid === 'a') emit('cafe', 'coffee');
    },
  });
}
const save = { restaurantId: 'cafe', itemId: 'coffee', saved: true };
test('returns approved menu data, filters private fields and ranks per viewer', async () => {
  const service = fixture();
  const [r] = (await service.load('a')).restaurants;
  assert.equal(r.ownerUid, undefined);
  assert.equal(r.menuItems.length, 1);
  const [d] = r.menuItems;
  assert.ok(d.preferred && d.peer && d.disliked);
  assert.equal(d.average, 2);
  const [other] = (await service.load('b')).restaurants[0].menuItems;
  assert.ok(!other.disliked && !other.peer && !other.preferred);
  assert.ok(other.score > d.score);
});
test('bookmarks are idempotent and scoped to the authenticated user', async () => {
  const s = fixture();
  const saved = async (uid) => (await s.load(uid)).restaurants[0].menuItems[0].saved;
  await s.save('a', save);
  await s.save('a', save);
  assert.equal(await saved('a'), true);
  assert.equal(await saved('b'), false);
  await s.save('a', { ...save, saved: false });
  assert.equal(await saved('a'), false);
  await assert.rejects(s.save('a', { ...save, uid: 'b' }));
  await assert.rejects(s.save('a', { ...save, itemId: 'tea' }));
  await assert.rejects(s.save('a', { ...save, restaurantId: '../cafe' }));
});

test('unindexed optional taste history leaves menus and own dish ratings available', async () => {
  const service = fixture({ matches: async (_uid, _target, emit) => {
    emit('cafe', 'coffee');
    throw Object.assign(new Error('The query requires a COLLECTION_GROUP_ASC index for collection reviews and field uid.'), { code: 9 });
  } });
  const [dish] = (await service.load('a')).restaurants[0].menuItems;
  assert.equal(dish.name, 'Latte');
  assert.equal(dish.peer, false);
  assert.equal(dish.average, 2);
  assert.equal(dish.disliked, true);
  assert.equal(dish.preferred, true);
});

test('unrelated taste failures still reach the caller', async () => {
  const error = Object.assign(new Error('Permission denied'), { code: 7 });
  const service = fixture({ matches: async () => { throw error; } });
  await assert.rejects(service.load('a'), error);
});
