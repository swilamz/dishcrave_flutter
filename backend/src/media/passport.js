import {createHash} from 'node:crypto';
import {FieldPath} from 'firebase-admin/firestore';
import {z} from 'zod';
import {assertAccountActive} from './account_closure.js';
import {restaurantIdSchema as id} from './business_identity.js';
import {authenticatedRestaurant} from './public_discovery.js';
import {MediaError} from './config.js';

const page = z.strictObject({
  group:z.enum(['reviews','menuItemReviews','visits']),
  after:z.string().max(1500).optional(),
});
const venues = z.strictObject({ids:z.array(id).min(1).max(25)});
const visit = z.strictObject({
  id, date:z.iso.date(), dish:z.string().trim().max(200),
  rating:z.number().int().min(1).max(5).nullable(),
  cents:z.number().int().min(0).max(9999999999).nullable(),
  area:z.string().trim().max(200), cuisine:z.string().trim().max(200),
});
const size = 80;
const visitPath = uid => 'users/'+uid+'/passportVisits';

export function passportService(db) {
  return {
    async history(uid, input) {
      const {group,after} = page.parse(input);
      const manual = group === 'visits';
      const path = manual ? visitPath(uid) : null;
      let q = manual ? db.collection(path) : db.collectionGroup(group)
        .where('uid','==',uid).select('uid','authorRestaurantId','itemId','createdAt','rating','paid');
      q = q.orderBy(FieldPath.documentId());
      if (after !== undefined) {
        const parts = after.split('/');
        if (parts.length !== 4 || !parts[3] || (manual
          ? parts.slice(0,3).join('/') !== path
          : parts[0] !== 'restaurants' || !parts[1] || parts[2] !== group)) {
          throw new MediaError(400,'Invalid cursor.');
        }
        q = q.startAfter(db.doc(after));
      }
      const {docs} = await q.limit(size).get();
      const rows = [];
      for (const doc of docs) {
        const data = doc.data();
        if (manual) {
          rows.push(visit.parse(data));
          continue;
        }
        const [root,rid,kind,,extra] = doc.ref.path.split('/');
        if (root !== 'restaurants' || kind !== group || extra !== undefined ||
            !id.safeParse(rid).success || data.uid !== uid || data.authorRestaurantId != null) continue;
        rows.push({rid, itemId:group === 'menuItemReviews' ? data.itemId ?? null : null,
          createdAt:data.createdAt?.toDate?.().toISOString() ?? null,
          rating:data.rating ?? null, paid:data.paid ?? null});
      }
      return {rows,after:docs.length === size ? docs.at(-1).ref.path : null};
    },
    async venues(input) {
      const {ids} = venues.parse(input);
      const docs = await db.getAll(...[...new Set(ids)].map(rid=>db.doc('restaurants/'+rid)));
      return {venues:docs.flatMap(doc=>{
        const r = doc.exists && authenticatedRestaurant(doc.id,doc.data());
        if (!r) return [];
        const fields = ['name','nameAr','branch','city','neighborhood','neighbourhood','district',
          'address','location','category','cuisine','verificationStatus','latitude','longitude',
          'locationEvidenceVerified','locationEvidence','coverId'];
        return [{id:doc.id,...Object.fromEntries(fields.filter(k=>r[k]!=null).map(k=>[k,r[k]])),
          menuItems:r.menuItems.map(({id,name})=>({id,name}))}];
      })};
    },
    async stamp(uid,input) {
      const row = visit.parse(input);
      const key = createHash('sha256').update(JSON.stringify([row.id,row.date,row.dish.toLowerCase()])).digest('hex');
      await db.runTransaction(async tx=>{
        await assertAccountActive(db,uid,tx);
        const listing = await tx.get(db.doc('restaurants/'+row.id));
        if (!listing.exists || !authenticatedRestaurant(row.id,listing.data())) throw new MediaError(404,'Unavailable.');
        tx.set(db.doc(visitPath(uid)+'/'+key),row);
      });
      return {saved:true};
    },
  };
}
