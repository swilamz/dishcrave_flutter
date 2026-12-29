import { FieldPath } from 'firebase-admin/firestore';
import { readCustomerItemRating } from './review_summary.js';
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
  const { peer, bookmarked, tried, average = null, count = 0 } = signals;
  const credibility = average ? (((average - 3) / 2) * count) / (count + 3) : 0;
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
    count,
  };
}

const pageSize = 30;

// A small branch needs one projected read. On overflow discard the sample,
// fetch the viewer separately and compute exact customer-only aggregates.
async function branchRatings(db, rid, items, uid) {
  const restaurant = db.doc('restaurants/' + rid);
  const reviews = db.collection('restaurants/' + rid + '/menuItemReviews');
  const fields = ['uid','itemId','rating','authorRestaurantId'];
  const sample = await reviews.select(...fields).limit(51).get();
  const large = sample.size > 50;
  const rows = large ? [] : sample.docs;
  if (large) {
    for (let i = 0; i < items.length; i += 30) {
      const keys = items.slice(i, i + 30).map(item => item.id);
      const mine = await reviews.where('uid','==',uid).where('itemId','in',keys).select(...fields).get();
      rows.push(...mine.docs);
    }
  }
  const ratings = new Map();
  for (const doc of rows) {
    const row = doc.data();
    if (row.authorRestaurantId != null || !row.uid || ![1,2,3,4,5].includes(row.rating)) continue;
    if (!ratings.has(row.itemId)) ratings.set(row.itemId,new Map());
    ratings.get(row.itemId).set(row.uid,row.rating);
  }
  const result = new Map();
  for (let i = 0; i < items.length; i += 5) {
    await Promise.all(items.slice(i,i+5).map(async ({id}) => {
      const values = ratings.get(id) ?? new Map();
      const summary = large
        ? await db.runTransaction(tx => readCustomerItemRating(tx, restaurant, id), {readOnly:true})
        : {count:values.size, average:values.size
            ? [...values.values()].reduce((a,b) => a+b,0) / values.size : null};
      result.set(id, {...summary, tried:values.get(uid)});
    }));
  }
  return result;
}

export function dishPickService(db, taste) {
  return {
    async load(uid, after) {
      const matches = new Set();
      let query = db.collection('publicRestaurants').orderBy(FieldPath.documentId());
      if (after !== undefined) query = query.startAfter(restaurantIdSchema.parse(after));
      const [catalog, viewer, saved] = await Promise.all([
        query.limit(pageSize + 1).get(),
        db.doc(`users/${uid}`).get(),
        savedRef(db, uid).get(),
        taste.matches(uid, undefined, (rid, item) => matches.add(key(rid, item))).catch(error => {
          const missingIndex = error.code === 9 && /requires (?:an|a COLLECTION_GROUP_\w+) index/i.test(error.message);
          if (!missingIndex) throw error;
          // Peer hints are optional. Drop any emitted before the failed lookup.
          matches.clear();
        }),
      ]);
      const page = catalog.docs.slice(0, pageSize);
      const places = page.length ? await db.collection(`users/${uid}/savedRestaurants`)
        .where(FieldPath.documentId(), 'in', page.map(doc => doc.id)).get() : {docs:[]};
      const preferences = new Set(
        (Array.isArray(viewer.get('draft.cuisines')) ? viewer.get('draft.cuisines') : []).map(lower),
      );
      const bookmarks = new Set(places.docs.map((doc) => doc.id));
      const keys = savedKeys(saved);
      const restaurants = [];
      for (const doc of page) {
        const row = doc.data();
        if (!isDiscoverableRestaurant(row) || !row.name) continue;
        const items = customerMenuItems(row);
        if (!items.length) continue;
        const ratings = await branchRatings(db, doc.id, items, uid);
        const menuItems = items.map((item) => {
          const id = key(doc.id, item.id);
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
              ...ratings.get(item.id),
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
      return { restaurants, next: catalog.size > pageSize ? page.at(-1).id : null };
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
