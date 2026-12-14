import { planRatingChange } from './review_summary.js';
import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { restaurantIdSchema } from './business_identity.js';

const segment = '[A-Za-z0-9_-]{1,128}';
const allowedPaths = [
  [`posts/${segment}`, 'authorUid', 'authorRestaurantId', ['authorName','authorHandle']],
  [`posts/${segment}/comments/${segment}`, 'uid', 'authorRestaurantId', ['name']],
  [`restaurants/${segment}/(?:reviews|menuItemReviews)/${segment}`, 'uid', 'authorRestaurantId', ['name']],
  [`users/${segment}/notifications/${segment}`, 'actorUid', 'actorRestaurantId', ['actorName','actorHandle']],
].map(([path,uidField,restaurantField,oldLabels])=>({
  path:new RegExp(`^${path}$`),uidField,restaurantField,oldLabels,
}));

const manifestSchema=z.object({
  entries:z.array(z.object({
    path:z.string().max(512),
    actorUid:restaurantIdSchema,
    restaurantId:restaurantIdSchema,
    evidence:z.string().trim().min(12).max(1000),
  }).strict()).max(200),
}).strict();

/**
 * The operator supplies reviewed, historically supported attribution. Current
 * membership is intentionally not evidence for an earlier action. The backup
 * callback must complete before any legacy presentation field is removed.
 */
export async function migrateBusinessActors(db,input,{backup}={}) {
  const {entries}=manifestSchema.parse(input);
  if(new Set(entries.map(entry=>entry.path)).size!==entries.length) {
    throw new Error('Each content document may appear only once.');
  }
  const planned=[];
  let unchanged=0;
  for(const entry of entries) {
    const type=allowedPaths.find(type=>type.path.test(entry.path));
    if(!type)throw new Error(`Unsupported content path ${entry.path}`);
    const ref=db.doc(entry.path);
    const [snapshot,restaurant]=await Promise.all([
      ref.get(),db.doc(`restaurants/${entry.restaurantId}`).get(),
    ]);
    const original=snapshot.data();
    if(!original||original[type.uidField]!==entry.actorUid||!restaurant.exists) {
      throw new Error(`Content author or restaurant does not match ${entry.path}`);
    }
    const current=original[type.restaurantField];
    if(current!=null&&current!==entry.restaurantId) {
      throw new Error(`Existing restaurant attribution differs for ${entry.path}`);
    }
    const labels=type.oldLabels.filter(field=>Object.hasOwn(original,field));
    if(current===entry.restaurantId&&labels.length===0) {
      unchanged++;
      continue;
    }
    const prior=Object.fromEntries(labels.map(label=>[label,original[label]]));
    if(Object.hasOwn(original,type.restaurantField))prior[type.restaurantField]=current;
    planned.push({
      entry,ref,prior,snapshot,labels,
      restaurantField:type.restaurantField,
    });
  }
  if(backup&&planned.length) {
    await backup(planned.map(({entry,restaurantField,prior})=>({...entry,restaurantField,prior})));
    const groups = new Map();
    for (const {ref, snapshot} of planned) {
      if (ref.parent.id !== 'reviews') continue;
      const restaurant = ref.parent.parent;
      if (!groups.has(restaurant.id)) groups.set(restaurant.id, { restaurant, reviews: [] });
      groups.get(restaurant.id).reviews.push(snapshot.data());
    }
    await db.runTransaction(async writes => {
      const saveRatings = [];
      for (const { restaurant, reviews } of groups.values()) {
        const listing = await writes.get(restaurant);
        saveRatings.push(await planRatingChange(db, writes, listing, reviews));
      }
      for (const saveRating of saveRatings) saveRating();
      for(const {entry,ref,snapshot,labels,restaurantField} of planned) {
        const fields={
          [restaurantField]:entry.restaurantId,
          ...Object.fromEntries(labels.map(label=>[label,FieldValue.delete()])),
        };
        writes.update(ref,fields,{lastUpdateTime:snapshot.updateTime});
      }
    });
  }
  return {planned:planned.length,unchanged,applied:backup?planned.length:0};
}
