import { FieldValue, Timestamp } from 'firebase-admin/firestore';

const day = 24 * 60 * 60 * 1000;

/** Minimize finalized case evidence after the approved review window. */
export function pruneModerationEvidence(db, days, now = Date.now()) {
  const cutoff = Timestamp.fromMillis(now - days * day);
  return db.runTransaction(async transaction => {
    const cases = await transaction.get(db.collection('moderationReports')
      .where('evidenceRetentionAnchor', '<=', cutoff).orderBy('evidenceRetentionAnchor').limit(25));
    for (const record of cases.docs) {
      // Only adjudication creates this anchor. Clear a malformed legacy
      // anchor instead of dropping evidence for an unresolved case.
      const status = record.get('status');
      const reviewed = status === 'dismissed' || status === 'resolved';
      transaction.update(record.ref, {
        evidenceRetentionAnchor: FieldValue.delete(),
        ...(reviewed ? {
          evidence: {}, explanation: '', evidencePrunedAt: FieldValue.serverTimestamp(),
        } : {}),
      });
    }
    return cases.size;
  });
}
