import { FieldValue } from 'firebase-admin/firestore';
import { z } from 'zod';
import { assertAccountActive } from './account_closure.js';
import { MediaError } from './config.js';

const reserved = new Set(['admin', 'support', 'dishcrave',
  'maya.tastes', 'omar.eats', 'crumbs.by.lina', 'yuki.table']);

export function validHandle(value) {
  return typeof value === 'string' && /^[a-zA-Z0-9_.]{3,24}$/.test(value)
    && !/^__.*__$/.test(value) && !reserved.has(value.toLowerCase());
}

const profileSchema = z.strictObject({
  previous: z.string().max(63),
  handle: z.string().max(24),
  email: z.string().max(319),
  displayName: z.string().max(119),
  provider: z.string().max(39),
  accountKind: z.enum(['reviewer', 'business', 'critic']),
  profileComplete: z.literal(true),
  draft: z.record(z.string(), z.unknown()).refine(v => Object.keys(v).length < 120),
});

async function requireReady(db, reader) {
  const config = await reader.get(db.doc('profileConfig/handles'));
  if (config.get('ready') !== true) {
    throw new MediaError(503, 'Username registration is temporarily unavailable.', 'handles_paused');
  }
}

export async function releaseOwnedHandle(db, tx, uid, handle) {
  if (!validHandle(handle)) return;
  const claim = await tx.get(db.doc('handles/' + handle.toLowerCase()));
  if (claim.get('uid') === uid) tx.delete(claim.ref);
}

export function profileHandles(db) {
  return {
    async available(uid, handle) {
      if (!validHandle(handle)) return { available:false };
      return db.runTransaction(async tx => {
        await assertAccountActive(db, uid, tx);
        await requireReady(db, tx);
        const claim = await tx.get(db.doc('handles/' + handle.toLowerCase()));
        return { available: !claim.exists || claim.get('uid') === uid };
      }, { readOnly:true });
    },

    async save(uid, input) {
      const parsed = profileSchema.safeParse(input);
      if (!parsed.success) throw new MediaError(400, 'Invalid profile.');
      const { previous, ...profile } = parsed.data;
      const business = profile.accountKind === 'business';
      if (business ? profile.handle !== '' : !validHandle(profile.handle)) {
        throw new MediaError(400, 'Choose a valid username.', 'invalid_handle');
      }
      profile.draft.handle = profile.handle;
      delete profile.draft.proposedHandle;
      const next = profile.handle.toLowerCase();
      return db.runTransaction(async tx => {
        await assertAccountActive(db, uid, tx);
        await requireReady(db, tx);
        const user = await tx.get(db.doc('users/' + uid));
        if (user.get('accountKind') === 'business' && !business) {
          throw new MediaError(403, 'Business accounts cannot change roles.');
        }
        const current = user.get('handle') ?? '';
        if (current !== previous) {
          throw new MediaError(409, 'Your profile changed. Reload before editing.', 'profile_changed');
        }
        const claim = next ? await tx.get(db.doc('handles/' + next)) : null;
        if (claim?.exists && claim.get('uid') !== uid) {
          throw new MediaError(409, 'That username is already taken.', 'handle_taken');
        }
        if (current.toLowerCase() !== next) await releaseOwnedHandle(db, tx, uid, current);
        if (claim && !claim.exists) tx.create(claim.ref, { uid, createdAt:FieldValue.serverTimestamp() });
        tx.set(user.ref, { ...profile, updatedAt:FieldValue.serverTimestamp() });
        return { handle:profile.handle };
      });
    },
  };
}
