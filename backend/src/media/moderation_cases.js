import { FieldPath, FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { canManageRestaurant, isDiscoverableRestaurant } from './business_identity.js';
import { isAccountClosing } from './account_closure.js';
import { MediaError } from './config.js';
import { updateItemRating } from './item_reviews.js';
import { isRestaurantCorrection, moderationEvidence, reportTargetReferences, restaurantCorrectionReasons } from './moderation_reports.js';
import { deletedContentMarker, moderationArchive } from './moderation_state.js';
import { readEngagement, updateEngagement } from './post_engagement.js';

const caseId = z.string().regex(/^[a-f0-9]{64}$/);
const day = z.string().regex(/^\d{4}-\d{2}-\d{2}$/).refine(value => {
  const parsed = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
});
const statuses = ['pending', 'dismissed', 'resolved'];
const hideable = new Set(['post', 'comment', 'restaurant_review', 'item_review']);
const caseQuery = z.strictObject({
  status: z.enum(statuses).optional(),
  type: z.enum(['post', 'comment', 'profile', 'restaurant', 'restaurant_review', 'item_review']).optional(),
  reason: z.enum([
    'spam', 'privacy', 'other', 'harassment', 'hate', 'sexual', 'violence',
    'impersonation', 'misleading_business', 'fake_review', ...restaurantCorrectionReasons,
  ]).optional(),
  from: day.optional(),
  through: day.optional(),
  after: caseId.optional(),
}).refine(({ from, through }) => !from || !through || from <= through);
const decisionSchema = z.strictObject({
  action: z.enum(['dismiss', 'resolve', 'hide', 'restore', 'approve_correction', 'reject_correction']),
  reason: z.string().trim().min(3).max(600),
  requestId: z.string().regex(/^[A-Za-z0-9_-]{16,80}$/),
  revision: z.number().int().min(0),
  subjectVersion: z.string().regex(/^[0-9]+:[0-9]+$/).optional(),
}).refine(data => (['hide', 'approve_correction'].includes(data.action)) === (data.subjectVersion != null));
const pageSize = 25;
const version = snapshot => snapshot.exists
  ? `${snapshot.updateTime.seconds}:${snapshot.updateTime.nanoseconds}` : null;
const timestamp = value => value?.toMillis() ?? null;

function requireStaff(actor) {
  if (!actor?.uid || (actor.admin !== true && actor.moderator !== true)) {
    throw new MediaError(403, 'Moderator access required.', 'moderation_access_denied');
  }
}

function parse(schema, body) {
  const parsed = schema.safeParse(body);
  if (!parsed.success) throw new MediaError(400, 'Check the moderation request.');
  return parsed.data;
}

function summary(doc) {
  const data = doc.data();
  return {
    id: doc.id, target: data.target, reason: data.reason, status: data.status,
    revision: data.revision, createdAt: timestamp(data.createdAt),
    reviewedAt: timestamp(data.reviewedAt),
  };
}

function conflict(message = 'This case changed. Reload it before deciding.') {
  return new MediaError(409, message, 'moderation_stale');
}

async function assertIndependent(db, tx, actor, report, content) {
  const author = content?.authorUid ?? content?.uid ?? report.subjectUid;
  if (actor.uid === report.reporterUid || actor.uid === author) {
    throw new MediaError(403, 'An independent moderator must decide this case.');
  }
  const restaurantId = content?.authorRestaurantId ?? report.subjectRestaurantId ??
    (['restaurant_review', 'item_review'].includes(report.target?.type)
      ? report.target.restaurantId : null);
  if (restaurantId && canManageRestaurant((await tx.get(db.doc(`restaurants/${restaurantId}`))).data(), actor.uid)) {
    throw new MediaError(403, 'An independent moderator must decide this case.');
  }
}

async function changeVisibility(db, tx, reportRef, report, input, actor) {
  const { target } = report;
  if (!hideable.has(target.type)) throw conflict('This target requires a separate review process.');
  const hiding = input.action === 'hide';
  const { record, parent } = reportTargetReferences(db, target);
  const archive = moderationArchive(db, record);
  const [active, archived, container] = await tx.getAll(record, archive, ...(parent ? [parent] : []));
  if ((await tx.get(deletedContentMarker(db, record))).exists) throw conflict('This content was deleted.');
  if (hiding && (!active.exists || archived.exists || version(active) !== input.subjectVersion)) {
    throw conflict('The current content changed. Review it again before hiding it.');
  }
  if (!hiding && (active.exists || archived.data()?.caseId !== reportRef.id)) {
    throw conflict('This case does not hold the current hidden content.');
  }
  const data = hiding ? active.data() : archived.get('data');
  const uid = data.authorUid ?? data.uid;
  if (uid && await isAccountClosing(db, uid, tx)) {
    throw conflict('The subject is being processed for account closure.');
  }
  await assertIndependent(db, tx, actor, report, data);
  if (parent && (!container.exists ||
      (target.type !== 'comment' && !isDiscoverableRestaurant(container.data())))) {
    throw conflict('The parent content is unavailable.');
  }
  let restoreData = data;
  if (target.type === 'comment') {
    if (!hiding && data.parentId && !(await tx.get(parent.collection('comments').doc(data.parentId))).exists) {
      const { parentId, ...rootComment } = data;
      restoreData = rootComment;
    }
    const totals = parent.collection('engagement').doc('summary');
    const state = await readEngagement(db, tx, parent, await tx.get(totals));
    updateEngagement(tx, totals, state, 'comments', hiding ? -1 : 1);
  } else if (target.type === 'item_review') {
    if (data.itemId !== target.itemId ||
        !Number.isInteger(data.rating) || data.rating < 1 || data.rating > 5 ||
        (!hiding && !(container.get('menuItems') || []).some(item => item.id === target.itemId))) {
      throw conflict('The item review needs a separate review.');
    }
    const stats = await tx.get(parent.collection('menuItemStats').doc(target.itemId));
    if (hiding && (!((stats.get('count') ?? 0) >= 1) ||
        !((stats.get('sum') ?? 0) >= data.rating) || !((container.get('itemReviewCount') ?? 0) >= 1) ||
        !((container.get('itemRatingSum') ?? 0) >= data.rating))) {
      throw conflict('The menu item rating totals need reconciliation.');
    }
    updateItemRating(tx, container, stats, target.itemId,
      hiding ? data.rating : null, hiding ? null : data.rating);
  }
  if (hiding) {
    tx.create(archive, { caseId: reportRef.id, target, data, heldAt: FieldValue.serverTimestamp() });
    tx.delete(record);
  } else {
    tx.create(record, restoreData);
    tx.delete(archive);
  }
}

export function moderationCases(db) {
  const cases = db.collection('moderationReports');
  return {
    async search(actor, input) {
      requireStaff(actor);
      const filters = parse(caseQuery, input);
      let query = cases.orderBy('createdAt', 'desc').orderBy(FieldPath.documentId(), 'desc');
      for (const [key, field] of [['status', 'status'], ['type', 'target.type'], ['reason', 'reason']]) {
        if (filters[key]) query = query.where(field, '==', filters[key]);
      }
      if (filters.from) query = query.where('createdAt', '>=', new Date(`${filters.from}T00:00:00Z`));
      if (filters.through) {
        const end = new Date(`${filters.through}T00:00:00Z`);
        end.setUTCDate(end.getUTCDate() + 1);
        query = query.where('createdAt', '<', end);
      }
      if (filters.after) {
        const cursor = await cases.doc(filters.after).get();
        if (!cursor.exists) throw conflict('The queue cursor expired. Refresh the list.');
        query = query.startAfter(cursor);
      }
      const rows = (await query.limit(pageSize + 1).get()).docs;
      return { cases: rows.slice(0, pageSize).map(summary),
        next: rows.length > pageSize ? rows[pageSize - 1].id : null };
    },
    async detail(actor, id) {
      requireStaff(actor);
      const doc = await cases.doc(parse(caseId, id)).get();
      if (!doc.exists) throw new MediaError(404, 'This case is unavailable.');
      const data = doc.data();
      const { record, parent } = reportTargetReferences(db, data.target);
      const [active, archived, ...container] = await db.getAll(
        record, moderationArchive(db, record), ...(parent ? [parent] : []),
      );
      const history = await doc.ref.collection('decisions').orderBy('createdAt', 'desc').limit(20).get();
      const live = active.exists && (!parent || (data.target.type === 'comment'
        ? container[0].exists : isDiscoverableRestaurant(container[0].data())));
      const correction = isRestaurantCorrection(data.reason);
      return {
        ...summary(doc),
        explanation: data.explanation, evidence: data.evidence,
        currentEvidence: live ? moderationEvidence(data.target.type, active.data()) : null,
        subjectVersion: live ? version(active) : null,
        contentState: archived.exists ? 'hidden' : live ? 'active' : 'unavailable',
        actions: correction
          ? data.status === 'pending' && actor.admin === true && actor.uid !== data.reporterUid
            && !canManageRestaurant(active.data(), actor.uid)
            ? [...(live && isDiscoverableRestaurant(active.data()) ? ['approve_correction'] : []), 'reject_correction'] : []
          : data.status === 'pending'
          ? ['dismiss', 'resolve', ...(hideable.has(data.target.type) && live && !archived.exists ? ['hide'] : [])]
          : archived.data()?.caseId === id ? ['restore'] : [],
        history: history.docs.map(item => ({
          id: item.id, action: item.get('action'), reason: item.get('reason'),
          createdAt: timestamp(item.get('createdAt')), actorUid: item.get('actorUid'),
          previous: item.get('previous'), next: item.get('next'), visibility: item.get('visibility') ?? null,
        })),
      };
    },
    async evidencePost(actor, id, mediaId) {
      requireStaff(actor);
      const data = (await cases.doc(parse(caseId, id)).get()).data();
      if (data?.target.type !== 'post' || !data.evidence?.mediaIds?.includes(mediaId)) {
        throw new MediaError(404, 'This evidence is unavailable.');
      }
      return data.target.id;
    },
    async decide(actor, id, body) {
      requireStaff(actor);
      const ref = cases.doc(parse(caseId, id));
      const input = parse(decisionSchema, body);
      const receipt = ref.collection('decisions').doc(input.requestId);
      return db.runTransaction(async tx => {
        const [report, prior] = await tx.getAll(ref, receipt);
        if (!report.exists) throw new MediaError(404, 'This case is unavailable.');
        const record = report.data();
        const correction = isRestaurantCorrection(record.reason);
        const correctionAction = ['approve_correction', 'reject_correction'].includes(input.action);
        if (correction && actor.admin !== true) {
          throw new MediaError(403, 'Administrator access required.', 'moderation_access_denied');
        }
        if (correction !== correctionAction) throw conflict('Choose an action for this case type.');
        if (prior.exists) {
          const data = prior.data();
          if (data.actorUid !== actor.uid || data.action !== input.action ||
              data.reason !== input.reason || data.previous.revision !== input.revision ||
              (data.subjectVersion ?? null) !== (input.subjectVersion ?? null)) throw conflict();
          return data.next;
        }
        const restoring = input.action === 'restore';
        if (record.revision !== input.revision ||
            (restoring ? record.status !== 'resolved' || record.action !== 'hide' : record.status !== 'pending')) {
          throw conflict();
        }
        if (input.action === 'hide' || restoring) {
          await changeVisibility(db, tx, ref, record, input, actor);
        } else {
          const { record: subject } = reportTargetReferences(db, record.target);
          const current = await tx.get(subject);
          if (input.action === 'approve_correction' &&
              (!isDiscoverableRestaurant(current.data()) || version(current) !== input.subjectVersion)) {
            throw conflict('The listing changed. Review it again before approving the correction.');
          }
          await assertIndependent(db, tx, actor, record, current.data());
        }
        const previous = { status: record.status, revision: record.revision };
        const next = { status: ['dismiss', 'reject_correction'].includes(input.action) ? 'dismissed' : 'resolved',
          revision: record.revision + 1 };
        const visibility = input.action === 'hide' ? { before: 'active', after: 'hidden' } :
          restoring ? { before: 'hidden', after: 'active' } : null;
        tx.create(receipt, { actorUid: actor.uid, action: input.action, reason: input.reason,
          target: record.target, caseId: ref.id, subjectVersion: input.subjectVersion ?? null,
          previous, next, visibility, createdAt: FieldValue.serverTimestamp() });
        tx.update(ref, {
          ...next, action: input.action, reviewedAt: FieldValue.serverTimestamp(),
          ...(!record.evidencePrunedAt ? { evidenceRetentionAnchor: FieldValue.serverTimestamp() } : {}),
        });
        return next;
      });
    },
  };
}
