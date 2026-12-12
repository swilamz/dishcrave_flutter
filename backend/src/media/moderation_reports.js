import { createHash } from 'node:crypto';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { z } from 'zod';
import { canManageRestaurant, isDiscoverableRestaurant } from './business_identity.js';
import { MediaError } from './config.js';

const id = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
const targetSchema = z.discriminatedUnion('type', [
  z.strictObject({ type: z.literal('post'), id }),
  z.strictObject({ type: z.literal('comment'), id, postId: id }),
  z.strictObject({ type: z.literal('profile'), id }),
  z.strictObject({ type: z.literal('restaurant'), id }),
  z.strictObject({ type: z.literal('restaurant_review'), id, restaurantId: id }),
  z.strictObject({ type: z.literal('item_review'), id, restaurantId: id, itemId: id }),
]);
const commonReasons = ['spam', 'privacy', 'other'];
const abusiveReasons = ['harassment', 'hate', 'sexual', 'violence'];
export const restaurantCorrectionReasons = [
  'correction_address', 'correction_pin', 'correction_closed', 'correction_hours',
  'correction_menu', 'correction_price', 'correction_duplicate',
  'correction_branch', 'correction_contact',
];
export const isRestaurantCorrection = reason => restaurantCorrectionReasons.includes(reason);
const reasons = {
  post: [...commonReasons, ...abusiveReasons],
  comment: [...commonReasons, ...abusiveReasons],
  profile: [...commonReasons, ...abusiveReasons, 'impersonation'],
  restaurant: [...commonReasons, 'impersonation', 'misleading_business', ...restaurantCorrectionReasons],
  restaurant_review: [...commonReasons, ...abusiveReasons, 'fake_review'],
  item_review: [...commonReasons, ...abusiveReasons, 'fake_review'],
};
const reportSchema = z.strictObject({
  target: targetSchema,
  reason: z.string().max(40),
  explanation: z.string().trim().max(2000).optional().default(''),
}).refine(report => reasons[report.target.type].includes(report.reason) &&
  (!isRestaurantCorrection(report.reason) || report.explanation.length >= 3));
const windowMs = 24 * 60 * 60 * 1000;
const reportsPerWindow = 10;

export function reportTargetReferences(db, target) {
  switch (target.type) {
    case 'post':
      return { record: db.doc(`posts/${target.id}`) };
    case 'comment': {
      const parent = db.doc(`posts/${target.postId}`);
      return { record: parent.collection('comments').doc(target.id), parent };
    }
    case 'profile':
      return { record: db.doc(`users/${target.id}`) };
    case 'restaurant':
      return { record: db.doc(`restaurants/${target.id}`) };
    case 'restaurant_review':
    case 'item_review': {
      const parent = db.doc(`restaurants/${target.restaurantId}`);
      const collection = target.type === 'item_review' ? 'menuItemReviews' : 'reviews';
      return { record: parent.collection(collection).doc(target.id), parent };
    }
  }
}

const excerpt = (value, maximum) => typeof value === 'string' ? value.slice(0, maximum) : '';

function targetAuthorUid(target, data) {
  switch (target.type) {
    case 'profile': return target.id;
    case 'restaurant': return null;
    case 'post': return data.authorUid;
    // Older personal reviews used the UID as their key. Retained business reviews
    // can instead have an opaque key after their original uploader is detached.
    case 'restaurant_review': return data.uid ?? (data.authorRestaurantId == null ? target.id : null);
    default: return data.uid;
  }
}

function selfReportDenied() {
  return new MediaError(403, "You can't report your own account or content.", 'self_report_not_allowed');
}

// A moderator gets the public-facing fields observed at submission. The
// snapshot never copies ownership documents, account credentials, or bytes.
export function moderationEvidence(type, data) {
  switch (type) {
    case 'post':
      return {
        text: excerpt(data.caption, 2201),
        mediaIds: Array.isArray(data.media) ? data.media.slice(0, 6)
          .map(media => media?.mediaId).filter(value => id.safeParse(value).success) : [],
      };
    case 'profile':
      return {
        name: excerpt(data.displayName, 120),
        handle: excerpt(data.handle, 64),
        text: excerpt(data.draft?.bio, 1000),
      };
    case 'restaurant':
      return {
        name: excerpt(data.name, 120),
        text: excerpt(data.description, 1200),
        address: excerpt(typeof data.address === 'string' && data.address.trim() ? data.address.trim() : data.location, 400),
        hours: excerpt(data.hours, 400),
        ...(Number.isFinite(data.latitude) && Number.isFinite(data.longitude)
          ? { latitude: data.latitude, longitude: data.longitude } : {}),
        ...(['operating', 'temporarily_closed', 'permanently_closed'].includes(data.restaurantAvailability)
          ? { restaurantAvailability: data.restaurantAvailability } : {}),
      };
    default:
      return {
        text: excerpt(data.text, 2000),
        ...(Number.isInteger(data.rating) && data.rating >= 1 && data.rating <= 5
          ? { rating: data.rating } : {}),
      };
  }
}

export function moderationReportService(db, { resolveUser, now = Date.now } = {}) {
  return {
    async submit(uid, input) {
      if (!uid) throw new MediaError(401, 'Sign in to report content.');
      const parsed = reportSchema.safeParse(input);
      if (!parsed.success) throw new MediaError(400, 'Check your report and try again.', 'invalid_report');
      const { target, reason, explanation } = parsed.data;
      const correction = isRestaurantCorrection(reason);
      const { record, parent } = reportTargetReferences(db, target);
      const reportId = createHash('sha256')
        .update(JSON.stringify([uid, target.type, record.path, target.itemId ?? null,
          ...(correction ? [reason, explanation] : [])]))
        .digest('hex');
      const report = db.doc(`moderationReports/${reportId}`);
      const quota = db.doc(`moderationReportLimits/${uid}`);
      return db.runTransaction(async tx => {
        // Return the same acknowledgement after a lost response, even when
        // the subject was removed since the first accepted submission.
        if ((await tx.get(report)).exists) return { received: true };
        if (target.type === 'profile' && target.id === uid) throw selfReportDenied();
        const [subject, context] = await tx.getAll(record, ...(parent ? [parent] : []));
        const data = subject.data();
        const available = data && (
          target.type === 'restaurant' ? isDiscoverableRestaurant(data) :
          parent && target.type !== 'comment' ? isDiscoverableRestaurant(context.data()) :
          !parent || context.exists
        );
        const unavailableProfile = target.type === 'profile' && available &&
          (data.accountKind === 'business' || (resolveUser && (await resolveUser(target.id))?.disabled !== false));
        if (!available || unavailableProfile ||
            (target.type === 'item_review' && data.itemId !== target.itemId)) {
          throw new MediaError(404, 'This content is no longer available.', 'report_target_unavailable');
        }

        const authorUid = targetAuthorUid(target, data);
        if (authorUid === uid) throw selfReportDenied();
        const restaurantId = target.type === 'restaurant' ? target.id :
          target.type === 'profile' ? null : data.authorRestaurantId;
        let identity = id.safeParse(authorUid).success ? { subjectUid: authorUid } : {};
        if (id.safeParse(restaurantId).success) {
          const restaurantPath = `restaurants/${restaurantId}`;
          const restaurant = record.path === restaurantPath ? subject :
            parent?.path === restaurantPath ? context : await tx.get(db.doc(restaurantPath));
          if (!correction && canManageRestaurant(restaurant.data(), uid)) throw selfReportDenied();
          identity = { subjectRestaurantId: restaurantId };
        }

        const time = now();
        const limit = (await tx.get(quota)).data();
        const activeWindow = limit?.expiresAt?.toMillis() > time;
        const count = activeWindow ? limit.count : 0;
        if (count >= reportsPerWindow) {
          throw new MediaError(429, 'The report limit has been reached. Try again later.', 'report_limit');
        }
        tx.create(report, {
          reporterUid: uid,
          target,
          ...identity,
          subjectVersion: subject.updateTime,
          reason,
          explanation,
          status: 'pending',
          revision: 0,
          evidence: moderationEvidence(target.type, data),
          createdAt: FieldValue.serverTimestamp(),
        });
        tx.set(quota, {
          count: count + 1,
          expiresAt: activeWindow ? limit.expiresAt : Timestamp.fromMillis(time + windowMs),
        });
        return { received: true };
      });
    },
  };
}
