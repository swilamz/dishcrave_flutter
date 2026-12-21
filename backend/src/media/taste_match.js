import { z } from 'zod';
import { MediaError } from './config.js';
import { isDiscoverableRestaurant } from './business_identity.js';
import { customerMenuItems } from './public_discovery.js';
import { eligibleNotificationRecipients } from './blocks.js';

const id = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
const preference = z.strictObject({ enabled: z.boolean() });
const settings = (db, uid) => db.doc(`users/${uid}/preferences/tasteMatch`);
const topic = (value) => (typeof value === 'string' ? value.trim().slice(0, 50).toLowerCase() : '');
const cuisinesFor = new Map([
  ['pizza', 'italian'],
  ['pasta', 'italian'],
  ['sushi', 'japanese'],
  ['dessert', 'desserts'],
  ['burgers', 'american'],
]);
const mean = (rows) => rows.reduce((sum, row) => sum + row, 0) / rows.length;

// The same menu ID at another branch is a different dish. A missing rating
// contributes no evidence, including when only one side has tried the dish.
export function compareTaste(mine, theirs) {
  const dishes = [],
    places = [];
  for (const [key, row] of mine.ratings) {
    const peer = theirs.ratings.get(key);
    if (!peer) continue;
    (row.itemId ? dishes : places).push({ ...row, peerRating: peer.rating });
  }
  const shared = [...mine.topics].filter((t) => theirs.topics.has(t));
  const count = dishes.length + places.length;
  const agreement = (rows) => mean(rows.map((r) => 1 - Math.abs(r.rating - r.peerRating) / 4));
  const signals = [];
  if (dishes.length) signals.push([35, agreement(dishes)]);
  if (places.length) signals.push([25, agreement(places)]);
  if (mine.topics.size && theirs.topics.size) {
    signals.push([20, shared.length / new Set([...mine.topics, ...theirs.topics]).size]);
  }
  const score = signals.length
    ? Math.round(
        (100 * signals.reduce((n, [w, s]) => n + w * s, 0)) / signals.reduce((n, [w]) => n + w, 0),
      )
    : 0;
  return { count, score: count >= 5 ? score : null, dishes, places, shared };
}

function collect(rows, listings, posts, uid) {
  const topics = new Set(
    posts
      .filter((p) => p.authorUid === uid)
      .map((p) => topic(p.category))
      .filter(Boolean),
  );
  const ratings = new Map();
  for (const row of rows) {
    if (
      row.uid !== uid ||
      row.authorRestaurantId != null ||
      !Number.isInteger(row.rating) ||
      row.rating < 1 ||
      row.rating > 5
    )
      continue;
    const listing = listings.get(row.restaurantId);
    if (!listing || listing.ownerUid === uid || listing.managerUids?.includes(uid)) continue;
    const item = row.itemId && listing.items.find((i) => i.id === row.itemId);
    if (row.itemId && !item) continue;
    const category = topic(item?.category || listing.category);
    if (category && row.rating >= 4) topics.add(category);
    ratings.set(JSON.stringify([row.restaurantId, row.itemId]), {
      restaurantId: row.restaurantId,
      restaurant: listing.name,
      rating: row.rating,
      ...(item ? { itemId: item.id, name: item.name } : {}),
    });
  }
  return { ratings, topics };
}

// Use the existing account-closure UID indexes when available. Older
// installations can still compare the small launch catalog without a scan
// beyond the sample limit. Periodically recheck index availability.
async function reviews(db, group, uid, target, unavailable) {
  const source = db.collectionGroup(group);
  const fields = ['uid', 'itemId', 'rating', 'authorRestaurantId'];
  let snapshot;
  if (target && !(unavailable.get(group) > Date.now())) {
    try {
      snapshot = await source
        .where('uid', 'in', [uid, target])
        .select(...fields)
        .limit(80)
        .get();
    } catch (error) {
      if (error.code !== 9 || !/index/i.test(error.message)) throw error;
      unavailable.set(group, Date.now() + 300000);
    }
  }
  snapshot ??= await source
    .select(...fields)
    .limit(80)
    .get();
  return snapshot.docs.flatMap((doc) => {
    const [root, restaurantId, collection, , extra] = doc.ref.path.split('/');
    const data = doc.data();
    if (
      root !== 'restaurants' ||
      collection !== group ||
      extra ||
      data.authorRestaurantId != null ||
      (group === 'menuItemReviews' && !id.safeParse(data.itemId).success)
    )
      return [];
    return [{ ...data, restaurantId, itemId: group === 'reviews' ? null : data.itemId }];
  });
}

export function tasteService(db, auth) {
  const unavailable = new Map();
  return {
    async preferences(uid, body) {
      const ref = settings(db, uid);
      if (body === undefined) return { enabled: (await ref.get()).get('enabled') !== false };
      const value = preference.parse(body);
      await ref.set(value);
      return value;
    },
    async matches(uid, target, onRecommendation) {
      id.parse(uid);
      if (target !== undefined) id.parse(target);
      const empty = { matches: [] };
      const [viewer, setting] = await db.getAll(db.doc(`users/${uid}`), settings(db, uid));
      if (uid === target || !viewer.get('profileComplete') || viewer.get('accountKind') === 'business')
        return empty;
      if (setting.get('enabled') === false) return { enabled: false, matches: [] };
      const [items, places, feed] = await Promise.all([
        reviews(db, 'menuItemReviews', uid, target, unavailable),
        reviews(db, 'reviews', uid, target, unavailable),
        db
          .collection('posts')
          .orderBy('createdAt', 'desc')
          .limit(40)
          .select('authorUid', 'authorRestaurantId', 'category')
          .get(),
      ]);
      const posts = feed.docs.map((d) => d.data()).filter((p) => p.authorRestaurantId == null);
      const rows = [...items, ...places];
      const candidates = target
        ? [target]
        : [...new Set([...posts.map((p) => p.authorUid), ...rows.map((r) => r.uid)])]
            .filter((t) => t !== uid && id.safeParse(t).success)
            .slice(0, 12);
      const peers = await eligibleNotificationRecipients(db, db, uid, candidates);
      if (!peers.length) return empty;
      const [accounts, records] = await Promise.all([
        auth.getUsers(peers.map((uid) => ({ uid }))),
        db.getAll(...peers.flatMap((t) => [db.doc(`users/${t}`), settings(db, t)])),
      ]);
      const eligible = peers.filter(
        (t, i) =>
          accounts.users.some((a) => a.uid === t && !a.disabled) &&
          records[2 * i].get('profileComplete') &&
          records[2 * i].get('accountKind') !== 'business' &&
          records[2 * i + 1].get('enabled') !== false,
      );
      if (!eligible.length) return empty;
      const ids = [
        ...new Set(
          rows.filter((r) => r.uid === uid || eligible.includes(r.uid)).map((r) => r.restaurantId),
        ),
      ];
      const listings = new Map();
      if (ids.length) {
        const docs = await db.getAll(...ids.map((r) => db.doc(`restaurants/${r}`)), {
          fieldMask: [
            'name',
            'category',
            'menuItems',
            'ownerUid',
            'managerUids',
            'deleted',
            'deletedAt',
            'status',
            'suspended',
            'verificationStatus',
          ],
        });
        for (const doc of docs) {
          const data = doc.data();
          if (isDiscoverableRestaurant(data) && data.name)
            listings.set(doc.id, { ...data, items: customerMenuItems(data) });
        }
      }
      const mine = collect(rows, listings, posts, uid);
      // Only the viewer's own preferences may personalize their discovery.
      const cuisines = viewer.get('draft.cuisines');
      const liked = new Set(Array.isArray(cuisines) ? cuisines.map(topic).filter(Boolean) : []);
      const ranked = eligible
        .map((t) => {
          const peer = collect(rows, listings, posts, t);
          const match = compareTaste(mine, peer);
          const interests = [...peer.topics].filter(
            (c) => liked.has(c) || liked.has(cuisinesFor.get(c)),
          );
          const user = records[2 * peers.indexOf(t)];
          const topics = [...new Set([...match.shared, ...interests])];
          const overlap = topics.length;
          return {
            uid: t,
            name: user.get('displayName') || '',
            handle: user.get('handle') || '',
            ...match,
            overlap,
            topics: topics.slice(0, 6).map((c) => c[0].toUpperCase() + c.slice(1)),
            rank: (match.score ?? 0) + Math.min(5, match.count) * 3 + Math.min(5, overlap) * 4,
          };
        })
        .filter(
          (m) =>
            target ||
            (m.score == null
              ? m.overlap ||
                m.dishes.concat(m.places).some((r) => Math.abs(r.rating - r.peerRating) <= 1)
              : m.score >= 60),
        )
        .sort((a, b) => b.rank - a.rank || a.uid.localeCompare(b.uid));
      // Keep peer identities and individual ratings out of DishPick responses.
      if (onRecommendation) {
        for (const match of ranked.slice(0, 5)) {
          if (match.score == null || match.score < 60) continue;
          for (const row of rows) {
            if (row.uid === match.uid && row.authorRestaurantId == null && row.itemId && [4, 5].includes(row.rating)) {
              onRecommendation(row.restaurantId, row.itemId);
            }
          }
        }
      }
      return {
        matches: ranked
          .slice(0, 5)
          .map(({ rank, shared, ...m }) =>
            target
              ? m
              : {
                  uid: m.uid,
                  name: m.name,
                  handle: m.handle,
                  count: m.count,
                  score: m.score,
                  overlap: m.overlap,
                },
          ),
      };
    },
  };
}
