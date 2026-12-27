import test from 'node:test';
import assert from 'node:assert/strict';
import { tasteService } from '../src/media/taste_match.js';

function fixture() {
  const docs = new Map(),
    disabled = new Set();
  for (const uid of ['a', 'b', 'c'])
    docs.set('users/' + uid, {
      accountKind: 'reviewer',
      profileComplete: true,
      displayName: uid,
      draft: { cuisines: ['Coffee'], diets: ['secret'] },
      email: 'private@example.com',
    });
  const doc = (path) => ({ path, set: async (value) => docs.set(path, value) });
  const read = (ref) => ({
    ref,
    id: ref.path.split('/').at(-1),
    exists: docs.has(ref.path),
    data: () => docs.get(ref.path),
    get: (key) => key.split('.').reduce((row, k) => row?.[k], docs.get(ref.path)),
  });
  const query = (name) => ({
    doc: (key) => doc(name + '/' + key),
    where(field, op, values) {
      this.matches = row => op === "in" ? values.includes(row[field]) : row[field] !== values;
      return this;
    },
    select() {
      return this;
    },
    limit() {
      return this;
    },
    orderBy() {
      return this;
    },
    async get() {
      return {docs: [...docs.keys()].filter(p =>
        (p.split('/').at(-2) === name || p.startsWith(name + '/')) &&
        (!this.matches || this.matches(docs.get(p)))).map(p => read(doc(p)))};
    },
  });
  const db = {
    doc: (path) => ({ ...doc(path), get: async () => read(doc(path)) }),
    collection: query,
    collectionGroup: query,
    getAll: async (...refs) => refs.filter((r) => r.path).map(read),
  };
  const auth = {
    getUsers: async (ids) => ({ users: ids.map(({ uid }) => ({ uid, disabled: disabled.has(uid) })) }),
  };
  const service = tasteService(db, auth);
  function dish(rid, uid, rating, extra = {}) {
    docs.set('restaurants/' + rid, {
      name: rid,
      menuItems: [{ id: 'cup', name: 'Latte', category: 'Coffee' }],
    });
    docs.set('restaurants/' + rid + '/menuItemReviews/' + uid, { uid, rating, itemId: 'cup', ...extra });
  }
  return { docs, service, dish, disabled };
}

test('matches by branch and dish, excludes business authors and removed dishes', async () => {
  const { service, dish, docs } = fixture();
  dish('one', 'a', 4);
  dish('two', 'b', 4);
  dish('three', 'a', 4);
  dish('three', 'b', 4, { authorRestaurantId: 'brand' });
  dish('four', 'a', 4);
  dish('four', 'b', 4);
  docs.get('restaurants/four').menuItems = [];
  dish('five', 'a', 4);
  dish('five', 'b', 5);
  const {
    matches: [m],
  } = await service.matches('a', 'b');
  assert.equal(m.score, null);
  assert.equal(m.count, 1);
  assert.deepEqual(m.dishes, [
    { restaurantId: 'five', restaurant: 'five', itemId: 'cup', name: 'Latte', rating: 4, peerRating: 5 },
  ]);
  assert.doesNotMatch(JSON.stringify(m), /secret|private@example/);
});
test('threshold, disagreement, symmetry and edits', async () => {
  const { service, dish, docs } = fixture();
  for (let i = 0; i < 4; i++) {
    dish('c' + i, 'a', 5);
    dish('c' + i, 'b', 5);
  }
  const score = async (a, b) => (await service.matches(a, b)).matches[0].score;
  assert.equal(await score('a', 'b'), null);
  for (const uid of ['a', 'b']) docs.set('restaurants/c0/reviews/' + uid, { uid, rating: 1 });
  assert.equal(await score('a', 'b'), 100);
  dish('c1', 'b', 1);
  assert.equal(await score('a', 'b'), 89);
  assert.equal(await score('b', 'a'), 89);
  docs.delete('restaurants/c0/reviews/a');
  assert.equal(await score('a', 'b'), null);
});
test('discovery prioritizes shared evidence, returns summaries only', async () => {
  const { service, dish } = fixture();
  dish('one', 'c', 4);
  dish('two', 'b', 4);
  dish('two', 'a', 4);
  const result = await service.matches('a');
  assert.deepEqual(
    result.matches.map((m) => m.uid),
    ['b', 'c'],
  );
  assert.ok(result.matches.every((m) => !m.dishes && !m.places && !m.topics));
});
test('both block directions, account closure, disabled users, businesses and self', async () => {
  const { service, docs, disabled } = fixture();
  assert.deepEqual((await service.matches('a', 'a')).matches, []);
  for (const key of ['users/a/blockedUsers/b', 'users/b/blockedUsers/a', 'accountClosureJobs/b']) {
    docs.set(key, {});
    assert.deepEqual((await service.matches('a', 'b')).matches, []);
    docs.delete(key);
  }
  disabled.add('b');
  assert.deepEqual((await service.matches('a', 'b')).matches, []);
  disabled.clear();
  docs.get('users/b').accountKind = 'business';
  assert.deepEqual((await service.matches('a', 'b')).matches, []);
  assert.deepEqual((await service.matches('b', 'a')).matches, []);
});
test('opt out in both directions and validate changes', async () => {
  const { service } = fixture();
  await assert.rejects(service.preferences('a', { enabled: true, uid: 'b' }));
  await assert.rejects(service.matches('a', '../b'));
  await service.preferences('a', { enabled: false });
  assert.equal((await service.preferences('a')).enabled, false);
  assert.deepEqual((await service.matches('b', 'a')).matches, []);
  assert.deepEqual((await service.matches('a', 'b')).matches, []);
  await service.preferences('a', { enabled: true });
  assert.equal((await service.matches('b', 'a')).matches.length, 1);
});
