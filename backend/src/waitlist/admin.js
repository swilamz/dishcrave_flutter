import { FieldValue } from 'firebase-admin/firestore';
import { adminStatusUpdateSchema, WAITLIST_STATUSES } from './validation.js';
import { WaitlistError } from './service.js';

const ENTRIES_COLLECTION = 'waitlistEntries';
const DEDUP_COLLECTION = 'waitlistDeduplication';

/**
 * Neutralizes spreadsheet formula injection (CWE-1236) in CSV cells.
 */
export function sanitizeCsvCell(value) {
  const str = String(value ?? '').replace(/\r?\n/g, ' ');
  const safe = /^[=+\-@\t\r]/.test(str) ? `'${str}` : str;
  if (/[",]/.test(safe)) {
    return `"${safe.replace(/"/g, '""')}"`;
  }
  return safe;
}

export async function getWaitlistStats(db) {
  const col = db.collection(ENTRIES_COLLECTION);

  const [
    totalSnap,
    consumerSnap,
    businessSnap,
    confirmedSnap,
    pendingSnap,
    invitedSnap,
    unsubscribedSnap,
    recentSample,
  ] = await Promise.all([
    col.count().get(),
    col.where('type', '==', 'consumer').count().get(),
    col.where('type', '==', 'business').count().get(),
    col.where('confirmationStatus', '==', 'confirmed').count().get(),
    col.where('confirmationStatus', '==', 'pending').count().get(),
    col.where('status', '==', 'invited').count().get(),
    col.where('status', '==', 'unsubscribed').count().get(),
    col.orderBy('createdAt', 'desc').limit(250).get(),
  ]);

  const byCity = {};
  const byPlatform = { ios: 0, android: 0, both: 0, unspecified: 0 };
  const dailyTrend = {};

  for (const doc of recentSample.docs) {
    const d = doc.data();
    const city = (d.city || '').trim() || 'Unspecified';
    byCity[city] = (byCity[city] || 0) + 1;

    if (d.type === 'consumer') {
      const p = d.platform || 'unspecified';
      byPlatform[p] = (byPlatform[p] || 0) + 1;
    }

    const dt = d.createdAt?.toDate?.();
    if (dt) {
      const day = dt.toISOString().slice(0, 10);
      dailyTrend[day] = (dailyTrend[day] || 0) + 1;
    }
  }

  return {
    totals: {
      all: totalSnap.data().count,
      consumer: consumerSnap.data().count,
      business: businessSnap.data().count,
      confirmed: confirmedSnap.data().count,
      pendingConfirmation: pendingSnap.data().count,
      invited: invitedSnap.data().count,
      unsubscribed: unsubscribedSnap.data().count,
    },
    sampleSize: recentSample.size,
    byCity,
    byPlatform,
    dailyTrend,
  };
}

export async function listWaitlistEntries(db, {
  type = 'all',
  status = 'all',
  confirmationStatus = 'all',
  search = '',
  limit = 25,
  cursor = null,
} = {}) {
  const safeLimit = Math.min(50, Math.max(1, Number(limit) || 25));
  let query = db.collection(ENTRIES_COLLECTION);

  if (type === 'consumer' || type === 'business') {
    query = query.where('type', '==', type);
  }
  if (WAITLIST_STATUSES.includes(status)) {
    query = query.where('status', '==', status);
  }
  if (confirmationStatus === 'confirmed' || confirmationStatus === 'pending') {
    query = query.where('confirmationStatus', '==', confirmationStatus);
  }

  query = query.orderBy('createdAt', 'desc').limit(safeLimit + 1);

  if (cursor) {
    const cursorDoc = await db.collection(ENTRIES_COLLECTION).doc(String(cursor)).get();
    if (cursorDoc.exists) {
      query = query.startAfter(cursorDoc);
    }
  }

  const snap = await query.get();
  const hasMore = snap.docs.length > safeLimit;
  const pageDocs = hasMore ? snap.docs.slice(0, safeLimit) : snap.docs;
  const normalizedSearch = String(search || '').trim().toLowerCase();

  const items = pageDocs
    .map(doc => {
      const d = doc.data();
      return {
        id: doc.id,
        type: d.type,
        email: d.email,
        firstName: d.firstName || '',
        restaurantName: d.restaurantName || '',
        contactName: d.contactName || '',
        phone: d.phone || '',
        city: d.city || '',
        platform: d.platform || '',
        role: d.role || '',
        branchCount: d.branchCount ?? null,
        websiteOrSocial: d.websiteOrSocial || '',
        status: d.status,
        confirmationStatus: d.confirmationStatus,
        locale: d.locale || 'en',
        marketingConsent: Boolean(d.marketingConsent),
        adminNote: d.adminNote || '',
        createdAt: d.createdAt?.toDate?.()?.toISOString() || null,
        confirmedAt: d.confirmedAt?.toDate?.()?.toISOString() || null,
      };
    })
    .filter(item => {
      if (!normalizedSearch) return true;
      return [
        item.email,
        item.firstName,
        item.restaurantName,
        item.contactName,
        item.city,
      ].some(field => String(field).toLowerCase().includes(normalizedSearch));
    });

  return {
    items,
    nextCursor: hasMore && pageDocs.length ? pageDocs[pageDocs.length - 1].id : null,
  };
}

export async function updateWaitlistEntryStatus(db, payload, adminUid) {
  const parsed = adminStatusUpdateSchema.safeParse(payload);
  if (!parsed.success) {
    throw new WaitlistError(400, 'invalid_input', 'Invalid status update request.');
  }
  const { entryId, status, adminNote } = parsed.data;
  const ref = db.collection(ENTRIES_COLLECTION).doc(entryId);

  return db.runTransaction(async tx => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new WaitlistError(404, 'not_found', 'Waitlist entry not found.');
    }
    const updates = {
      status,
      updatedByAdmin: adminUid,
      updatedAt: FieldValue.serverTimestamp(),
    };
    if (status === 'invited') {
      updates.invitationStatus = 'invited';
      updates.invitedAt = FieldValue.serverTimestamp();
    } else if (status === 'converted') {
      updates.invitationStatus = 'converted';
      updates.convertedAt = FieldValue.serverTimestamp();
    } else if (status === 'unsubscribed') {
      updates.marketingConsent = false;
      updates.unsubscribedAt = FieldValue.serverTimestamp();
    }
    if (adminNote !== undefined) {
      updates.adminNote = adminNote;
    }
    tx.update(ref, updates);
    return { updated: true, entryId, status };
  });
}

export async function deleteWaitlistEntry(db, entryId) {
  if (!entryId || !/^[A-Za-z0-9_-]{8,128}$/.test(entryId)) {
    throw new WaitlistError(400, 'invalid_input', 'Invalid entry ID.');
  }
  const ref = db.collection(ENTRIES_COLLECTION).doc(entryId);
  return db.runTransaction(async tx => {
    const snap = await tx.get(ref);
    if (!snap.exists) {
      throw new WaitlistError(404, 'not_found', 'Waitlist entry not found.');
    }
    const dedupKey = snap.data()?.dedupKey;
    tx.delete(ref);
    if (dedupKey) {
      tx.delete(db.collection(DEDUP_COLLECTION).doc(dedupKey));
    }
    return { deleted: true, entryId };
  });
}

export async function exportWaitlistCsv(db, { type = 'all', status = 'all' } = {}) {
  const { items } = await listWaitlistEntries(db, { type, status, limit: 500 });
  const headers = [
    'id',
    'type',
    'email',
    'firstName',
    'restaurantName',
    'contactName',
    'phone',
    'city',
    'platform',
    'role',
    'branchCount',
    'websiteOrSocial',
    'status',
    'confirmationStatus',
    'locale',
    'marketingConsent',
    'createdAt',
  ];
  const lines = [
    headers.join(','),
    ...items.map(row => headers.map(h => sanitizeCsvCell(row[h])).join(',')),
  ];
  return lines.join('\n');
}
