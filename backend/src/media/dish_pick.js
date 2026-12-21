import { z } from 'zod';
import { MediaError } from './config.js';
import { customerMenuItems } from './public_discovery.js';
import { restaurantIdSchema, isDiscoverableRestaurant } from './business_identity.js';

const saveInput = z.strictObject({
  restaurantId: restaurantIdSchema,
  itemId: restaurantIdSchema,
  saved: z.boolean(),
});
const savedRef = (db, uid) => db.doc(`users/${uid}/preferences/dishPicks`);
const key = (rid, item) => rid + ':' + item;
const savedKeys = (doc) => new Set(doc.get('keys') ?? []);
const lower = (str) => String(str ?? '').toLowerCase();
const cuisines = {
  pizza: 'italian',
  pasta: 'italian',
  burgers: 'american',
  dessert: 'desserts',
  sushi: 'japanese',
  grills: 'grill',
};

// Return only per-dish evidence and ranking, never another member's history.
export function rankDish(item, restaurant, signals) {
  const category = lower(item.category);
  const tags = [
    category,
    cuisines[category],
    ...lower(restaurant.cuisine)
      .split(/[/·،,]/)
      .map((v) => v.trim()),
  ];
  const preferred = tags.some((tag) => tag && signals.preferences.has(tag));
  const { peer, bookmarked, tried, ratings } = signals;
  const average = ratings.length ? ratings.reduce((a, b) => a + b, 0) / ratings.length : null;
  const credibility = average ? (((average - 3) / 2) * ratings.length) / (ratings.length + 3) : 0;
  const score =
    (preferred ? 25 : 0) +
    (peer ? 15 : 0) +
    15 * credibility +
    (bookmarked ? 10 : 0) +
    (tried >= 4 ? 6 : tried && tried <= 2 ? -60 : 0);
  return {
    score,
    preferred,
    peer,
    bookmarked,
    disliked: !!tried && tried <= 2,
    tried: !!tried,
    average,
    count: ratings.length,
  };
}

export function dishPickService(db, taste) {
  return {
    async load(uid) {
      const matches = new Set();
      const [catalog, viewer, saved, places, reviews] = await Promise.all([
        db.collection('publicRestaurants').limit(64).get(),
        db.doc(`users/${uid}`).get(),
        savedRef(db, uid).get(),
        db.collection(`users/${uid}/savedRestaurants`).limit(100).get(),
        db
          .collectionGroup('menuItemReviews')
          .select('uid', 'rating', 'itemId', 'authorRestaurantId')
          .limit(201)
          .get(),
        taste.matches(uid, undefined, (rid, item) => matches.add(key(rid, item))),
      ]);
      const preferences = new Set(
        (Array.isArray(viewer.get('draft.cuisines')) ? viewer.get('draft.cuisines') : []).map(lower),
      );
      const bookmarks = new Set(places.docs.map((doc) => doc.id));
      const keys = savedKeys(saved);
      const ratings = new Map();
      // Never report a partial rating as a complete average.
      if (reviews.size <= 200)
        for (const doc of reviews.docs) {
          const [root, rid, group, , extra] = doc.ref.path.split('/');
          const r = doc.data();
          if (
            root !== 'restaurants' ||
            group !== 'menuItemReviews' ||
            extra ||
            r.authorRestaurantId != null ||
            !r.uid ||
            ![1, 2, 3, 4, 5].includes(r.rating)
          )
            continue;
          const id = key(rid, r.itemId);
          if (!ratings.has(id)) ratings.set(id, new Map());
          ratings.get(id).set(r.uid, r.rating);
        }
      const restaurants = [];
      for (const doc of catalog.docs) {
        const row = doc.data();
        if (!isDiscoverableRestaurant(row) || !row.name) continue;
        const menuItems = customerMenuItems(row).map((item) => {
          const id = key(doc.id, item.id);
          const byUser = ratings.get(id) ?? new Map();
          return {
            id: item.id,
            name: item.name,
            category: item.category ?? '',
            priceCents: item.priceCents,
            currency: item.currency,
            saved: keys.has(id),
            ...rankDish(item, row, {
              preferences,
              peer: matches.has(id),
              bookmarked: bookmarks.has(doc.id) || keys.has(id),
              tried: byUser.get(uid),
              ratings: [...byUser.values()],
            }),
          };
        });
        if (menuItems.length)
          restaurants.push({
            id: doc.id,
            ...Object.fromEntries(
              [
                'name',
                'nameAr',
                'city',
                'branch',
                'neighborhood',
                'neighbourhood',
                'district',
                'address',
                'location',
                'logoId',
                'openingSchedule',
                'restaurantAvailability',
                'availabilityEvidence',
                'diningEvidence',
                'dietaryEvidence',
                'latitude',
                'longitude',
                'locationEvidence',
                'locationEvidenceVerified',
                'verificationStatus',
              ]
                .filter((k) => row[k] != null)
                .map((k) => [k, row[k]]),
            ),
            menuItems,
          });
      }
      return { restaurants };
    },
    async save(uid, body) {
      const { restaurantId, itemId, saved } = saveInput.parse(body);
      const ref = savedRef(db, uid);
      return db.runTransaction(async (tx) => {
        const keys = savedKeys(await tx.get(ref));
        const id = key(restaurantId, itemId);
        if (saved) {
          const row = (await tx.get(db.doc(`publicRestaurants/${restaurantId}`))).data();
          if (!isDiscoverableRestaurant(row) || !customerMenuItems(row).some((i) => i.id === itemId))
            throw new MediaError(404, 'Dish unavailable.');
          keys.add(id);
          if (keys.size > 500) throw new MediaError(409, 'Saved dish limit reached.');
        } else keys.delete(id);
        tx.set(ref, { keys: [...keys] });
        return { saved };
      });
    },
  };
}
