import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test, { after, before, beforeEach } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { deleteApp, initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { collection, doc, getDoc, getDocs, limit, query, updateDoc, where } from 'firebase/firestore';
import { accountClosureSocialSteps } from '../src/media/account_closure_social.js';
import { socialServices } from '../src/media/social.js';
import { backfillRestaurantProjections } from '../src/media/restaurant_projection.js';
import { eventIdFor, jobIdFor } from '../src/media/verification_emails.js';
import { emailTypes } from '../src/media/verification_templates.js';

const projectId = 'demo-dishcrave-closure-social';
const uid = 'departing-user';
let env, admin, db, steps;

before(async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST ?? '', /^(127\.0\.0\.1|localhost|\[::1\]):\d+$/);
  env = await initializeTestEnvironment({
    projectId,
    firestore: { rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
  admin = initializeApp({ projectId }, projectId);
  db = getFirestore(admin);
  steps = accountClosureSocialSteps(db);
});

beforeEach(() => env.clearFirestore());
after(async () => {
  await env?.cleanup();
  if (admin) await deleteApp(admin);
});

async function seed(documents) {
  const batch = db.batch();
  for (const [path, data] of Object.entries(documents)) batch.set(db.doc(path), data);
  await batch.commit();
}

const get = path => db.doc(path).get();
async function exhaust(name, limit = 40) {
  for (let step = 1; step <= limit; step++) {
    if (await steps[name](uid)) return step;
  }
  assert.fail(`Cleanup step ${name} did not finish`);
}

test('both personal follow directions and restaurant follows clean up bounded pages and preserve exact peer counters', async () => {
  const documents = {
    'users/active-cafe': { displayName: 'Member' },
    'restaurants/cafe': { name: 'Shared restaurant', followerCount: 2 },
    'restaurants/cafe/followers/staying-member': {},
    [`restaurants/cafe/followers/${uid}`]: { actorRestaurantId: 'brand' },
    [`users/${uid}/followingRestaurants/cafe`]: { actorRestaurantId: 'brand' },
    [`users/${uid}/following/only-forward`]: {},
    'publicProfiles/only-forward': { followerCount: 1 },
    [`users/${uid}/followers/only-reverse`]: {},
    'publicProfiles/only-reverse': { followingCount: 6 },
  };
  for (let n = 0; n < 53; n++) {
    const peer = `peer-${n}`;
    documents[`users/${uid}/following/${peer}`] = {};
    documents[`users/${peer}/followers/${uid}`] = {};
    documents[`users/${uid}/followers/${peer}`] = {};
    documents[`users/${peer}/following/${uid}`] = {};
    documents[`publicProfiles/${peer}`] = { followerCount: 5, followingCount: 2 };
  }
  await seed(documents);
  assert.equal(await steps.personalFollows(uid), false);
  assert.equal((await db.collection(`users/${uid}/following`).get()).size, 30);
  assert.ok(await exhaust('personalFollows') >= 5);
  await exhaust('restaurantFollows');
  await exhaust('personalFollows');
  await exhaust('restaurantFollows');
  for (const peer of ['peer-0', 'peer-25', 'peer-51']) {
    assert.equal((await get(`users/${peer}/following/${uid}`)).exists, false);
    assert.equal((await get(`users/${peer}/followers/${uid}`)).exists, false);
    assert.deepEqual((await get(`publicProfiles/${peer}`)).data(), { followerCount: 4, followingCount: 1 });
  }
  assert.equal((await get('publicProfiles/only-forward')).get('followerCount'), 0);
  assert.equal((await get('publicProfiles/only-reverse')).get('followingCount'), 6);
  assert.equal((await get('restaurants/cafe')).get('followerCount'), 1);
  assert.equal((await get(`restaurants/cafe/followers/${uid}`)).exists, false);
  assert.equal((await get('restaurants/cafe/followers/staying-member')).exists, true);
});

test('a concurrent peer unfollow and closure update the peer counter only once', async () => {
  await seed({
    'users/staying-member': { displayName: 'Member' },
    [`users/${uid}`]: { displayName: 'Departing' },
    'publicProfiles/staying-member': { followingCount: 4 },
    [`publicProfiles/${uid}`]: { followerCount: 1 },
    [`users/staying-member/following/${uid}`]: {},
    [`users/${uid}/followers/staying-member`]: {},
  });
  await Promise.all([
    exhaust('personalFollows'),
    socialServices(db).follow('staying-member', 'user', uid, false),
  ]);
  assert.equal((await get('publicProfiles/staying-member')).get('followingCount'), 3);
  assert.equal((await get(`users/staying-member/following/${uid}`)).exists, false);
});

test('verified listings survive owner and last-manager closure without appointing a successor', async () => {
  await seed({
    'restaurants/shared': {
      name: 'Shared restaurant', ownerUid: uid, managerUids: [uid, 'staying-manager'],
      verificationStatus: 'approved', logoId: 'image-id', menuItems: [{ id: 'coffee' }],
      menuUpdatedBy: uid, lastMenuRequest: { id: 'personal-request' },
    },
    'restaurants/sole': {
      name: 'Sole restaurant', ownerUid: uid, managerUids: [uid],
      verificationStatus: 'approved', publicEmail: 'listing@example.test',
    },
    'restaurants/member': {
      name: 'Unchanged ownership', ownerUid: 'current-owner', managerUids: ['current-owner', uid],
      verificationStatus: 'approved', menuUpdatedBy: 'current-owner',
    },
    'restaurants/editor': {
      name: 'Unchanged management', ownerUid: 'current-owner', managerUids: ['current-owner'],
      verificationStatus: 'approved', menuUpdatedBy: uid,
    },
    'restaurants/draft': {
      verificationStatus: 'draft', ownerUid: uid, managerUids: [],
      applicant: 'Personal contact', phone: '0123456', evidence: 'private evidence',
    },
  });
  await exhaust('restaurantMemberships');
  await exhaust('restaurantMemberships');
  assert.deepEqual((await get('restaurants/shared')).data(), {
    name: 'Shared restaurant', managerUids: ['staying-manager'], verificationStatus: 'approved',
    logoId: 'image-id', menuItems: [{ id: 'coffee' }],
  });
  assert.deepEqual((await get('restaurants/sole')).data(), {
    name: 'Sole restaurant', managerUids: [], verificationStatus: 'approved', publicEmail: 'listing@example.test',
    managementReviewRequired: true,
  });
  assert.equal((await get('restaurants/member')).get('ownerUid'), 'current-owner');
  assert.deepEqual((await get('restaurants/member')).get('managerUids'), ['current-owner']);
  assert.equal((await get('restaurants/editor')).get('menuUpdatedBy'), undefined);
  assert.deepEqual((await get('restaurants/draft')).data(), { verificationStatus: 'draft', managerUids: [] });
  assert.equal((await get('restaurantManagementReviews/shared')).get('accountClosure.reason'), 'owner_closed');
  assert.equal((await get('restaurantManagementReviews/sole')).get('accountClosure.reason'), 'last_manager_closed');
  assert.match((await get('restaurantManagementReviews/sole')).get('accountClosure.reviewId'), /^[0-9a-f-]{36}$/);
  assert.equal((await get('restaurantManagementReviews/member')).exists, false);
  for (const peer of [env.authenticatedContext(uid), env.authenticatedContext('staying-manager')]) {
    await assertFails(getDoc(doc(peer.firestore(), 'restaurantManagementReviews/shared')));
  }
});

const claim = {
  restaurantId: 'recovery-cafe', applicant: 'Applicant Name', evidence: 'Business registration and authorization letter',
};
const reviewer = { uid: 'reviewer', admin: true };

test('a protected last-manager claim keeps verified public data and permits only one independent approval', async () => {
  const catalog = { name: 'Recovery Café', logoId: 'shared-logo', followerCount: 4,
    menuItems: [{ id: 'coffee' }], verificationStatus: 'approved', listingKind: 'managed' };
  await seed({
    'restaurants/recovery-cafe': { ...catalog, ownerUid: uid, managerUids: [uid] },
    'restaurants/recovery-cafe/reviews/customer': { uid: 'customer', rating: 5 },
    'restaurants/available-directory-cafe': { name: 'Directory', listingKind: 'unclaimed', verificationStatus: 'unclaimed', managerUids: [] },
    'restaurants/public-marker-only': { name: 'Marker', verificationStatus: 'approved', managementReviewRequired: true, managerUids: [] },
    'restaurants/active-owner': { name: 'Managed', verificationStatus: 'approved', managementReviewRequired: true, ownerUid: 'owner', managerUids: [] },
    'restaurantManagementReviews/active-owner': { restaurantId: 'active-owner', accountClosure: {
      status: 'pending', reason: 'last_manager_closed', reviewId: 'fixture-only',
    } },
    'users/applicant-one': { accountKind: 'business' },
    'users/applicant-two': { accountKind: 'business' },
    'users/declined': { accountKind: 'business' },
    'users/closing-applicant': { accountKind: 'business' },
  });
  await exhaust('restaurantMemberships');
  const client = env.authenticatedContext('applicant-one').firestore();
  await backfillRestaurantProjections(db, { apply: true });
  const rows = (await assertSucceeds(getDocs(query(collection(client, 'publicRestaurants'),
    where('claimable', '==', true), limit(30))))).docs;
  assert.ok(rows.some(row => row.id === claim.restaurantId && row.get('verificationStatus') === 'approved'));
  assert.ok(rows.some(row => row.id === 'available-directory-cafe'));
  await assertFails(updateDoc(doc(client, `restaurants/${claim.restaurantId}`), { managerUids: ['applicant-one'] }));
  await assertFails(getDoc(doc(client, `restaurantManagementReviews/${claim.restaurantId}`)));

  const api = socialServices(db);
  const closedListing = { ...catalog, managerUids: [], managementReviewRequired: true };
  await assert.rejects(api.claimRestaurant('applicant-one', { ...claim, restaurantId: 'public-marker-only' }), { status: 409 });
  await assert.rejects(api.claimRestaurant('applicant-one', { ...claim, restaurantId: 'active-owner' }), { status: 409 });
  await api.claimRestaurant('declined', claim);
  await api.decide(reviewer, 'declined', 'rejected', { publicReason: 'Provide valid business registration.' });
  assert.deepEqual((await get(`restaurants/${claim.restaurantId}`)).data(), closedListing);
  await api.claimRestaurant('closing-applicant', claim);
  await seed({ 'accountClosureJobs/closing-applicant': { state: 'requested' } });
  await assert.rejects(api.decide(reviewer, 'closing-applicant', 'approved', {}), { errorCode: 'account_closing' });
  assert.deepEqual((await get(`restaurants/${claim.restaurantId}`)).data(), closedListing);
  await api.claimRestaurant('applicant-one', claim);
  await api.claimRestaurant('applicant-one', claim);
  await api.claimRestaurant('applicant-two', claim);
  await assert.rejects(api.decide({ uid: 'applicant-one', admin: true }, 'applicant-one', 'approved', {}), { status: 403 });
  await assert.rejects(api.editRestaurant('applicant-one', claim.restaurantId, { description: 'Not yet approved' }), { status: 403 });
  assert.deepEqual((await get(`restaurants/${claim.restaurantId}`)).data(), closedListing);

  const outcomes = await Promise.allSettled(['applicant-one', 'applicant-two'].map(applicant =>
    api.decide(reviewer, applicant, 'approved', { expectedRevision: 1 })));
  assert.equal(outcomes.filter(outcome => outcome.status === 'fulfilled').length, 1);
  assert.equal(outcomes.find(outcome => outcome.status === 'rejected').reason.status, 409);
  const listing = await get(`restaurants/${claim.restaurantId}`);
  const winner = listing.get('ownerUid');
  assert.ok(['applicant-one', 'applicant-two'].includes(winner));
  assert.deepEqual(listing.get('managerUids'), [winner]);
  assert.equal(listing.get('managementReviewRequired'), undefined);
  for (const [key, value] of Object.entries(catalog)) assert.deepEqual(listing.get(key), value);
  assert.equal((await get('restaurants/recovery-cafe/reviews/customer')).get('rating'), 5);
  const review = await get(`restaurantManagementReviews/${claim.restaurantId}`);
  assert.equal(review.get('accountClosure.status'), 'resolved');
  assert.ok(review.get('accountClosure.resolvedAt'));
  await api.editRestaurant(winner, claim.restaurantId, { description: 'Approved manager working' });
});

test('a later vacancy requires a new review generation and fresh independent approval', async () => {
  await seed({
    'restaurants/recovery-cafe': { name: 'Recovery Café', verificationStatus: 'approved', ownerUid: uid, managerUids: [uid] },
    'users/first-successor': { accountKind: 'business' },
    'users/next-applicant': { accountKind: 'business' },
  });
  await exhaust('restaurantMemberships');
  const api = socialServices(db);
  await api.claimRestaurant('first-successor', claim);
  await api.claimRestaurant('next-applicant', claim);
  const oldApplication = await get('businessApplications/next-applicant');
  await api.decide(reviewer, 'first-successor', 'approved', { expectedRevision: 1 });
  assert.equal(await steps.restaurantMemberships('first-successor'), true);
  const nextReview = await get(`restaurantManagementReviews/${claim.restaurantId}`);
  assert.equal(nextReview.get('accountClosure.status'), 'pending');
  assert.equal(nextReview.get('accountClosure.resolvedAt'), undefined);
  assert.notEqual(nextReview.get('accountClosure.reviewId'), oldApplication.get('managementReviewId'));
  await assert.rejects(api.decide(reviewer, 'next-applicant', 'approved', { expectedRevision: 1 }), { status: 409 });
  await api.claimRestaurant('next-applicant', { ...claim, evidence: 'Newly submitted business registration documents' });
  const replacement = await get('businessApplications/next-applicant');
  assert.equal(replacement.get('revision'), 2);
  assert.equal(replacement.get('managementReviewId'), nextReview.get('accountClosure.reviewId'));
  await api.decide(reviewer, 'next-applicant', 'approved', { expectedRevision: 2 });
  assert.equal((await get(`restaurants/${claim.restaurantId}`)).get('ownerUid'), 'next-applicant');
});

test('notification cleanup removes personal records, reconciles unread, and preserves restaurant activity without private IDs', async () => {
  const existingDate = new Date('2026-11-01T00:00:00Z');
  await seed({
    'users/peer/socialCounters/notifications': { unread: 3 },
    'users/peer/notifications/closed-personal': { actorUid: uid, read: false, type: 'followers' },
    'users/peer/notifications/closed-read': { actorUid: uid, read: true, type: 'followers' },
    [`users/peer/notifications/review_cafe_${uid}`]: {
      actorUid: uid, actorRestaurantId: 'independent-brand', actorName: 'Private name',
      actorHandle: 'private-handle', read: false, type: 'reviews', targetType: 'restaurant',
      targetId: 'original-cafe', relatedFollowId: `users/${uid}/followingRestaurants/original-cafe`,
      recipientUid: 'peer', targetRestaurantId: 'original-cafe', createdAt: existingDate,
    },
    'users/peer/notifications/unrelated': { actorUid: 'remaining-member', read: false },
    [`users/${uid}/notifications/own`]: { actorUid: uid, read: false, type: 'reviews', actorRestaurantId: 'brand' },
  });
  await exhaust('authoredNotifications');
  await exhaust('authoredNotifications');
  assert.equal((await get('users/peer/socialCounters/notifications')).get('unread'), 2);
  assert.equal((await get('users/peer/notifications/unrelated')).exists, true);
  assert.equal((await get(`users/${uid}/notifications/own`)).exists, false);
  const remaining = (await db.collection('users/peer/notifications').get()).docs;
  assert.equal(remaining.length, 2);
  const business = remaining.find(record => record.get('actorRestaurantId') === 'independent-brand');
  assert.ok(business);
  assert.doesNotMatch(business.id, new RegExp(uid));
  for (const field of ['actorUid', 'actorName', 'actorHandle', 'relatedFollowId']) {
    assert.equal(business.get(field), undefined);
  }
  assert.equal(business.get('targetId'), 'original-cafe');
  assert.equal(business.get('createdAt').toDate().toISOString(), existingDate.toISOString());
});

test('legacy incoming blocks resume after a persisted checkpoint and preserve unrelated pairs and quotas', async () => {
  const documents = {
    'users/z-last/safetyState/blocks': { count: 2 },
    [`users/z-last/blockedUsers/${uid}`]: { name: 'Personal data' },
    'users/z-last/blockedUsers/remaining': { name: 'Still blocked' },
    [`users/${uid}/blockedUsers/outbound`]: {},
    'blockNotificationCleanup/closed': { pair: [uid, 'z-last'] },
    'blockNotificationCleanup/unchanged': { pair: ['a', 'b'] },
  };
  for (let n = 0; n < 32; n++) documents[`users/a-peer-${n}/blockedUsers/other-member`] = {};
  await seed(documents);
  assert.equal(await steps.blockRelationships(uid), false);
  const checkpoint = `accountClosureJobs/${uid}/scans/blockRelationships`;
  assert.equal((await get(checkpoint)).exists, true);
  steps = accountClosureSocialSteps(db); // New worker, same durable cursor.
  await exhaust('blockRelationships');
  await exhaust('blockRelationships');
  await exhaust('blockNotificationJobs');
  await exhaust('ownProfile');
  assert.equal((await get(checkpoint)).exists, false);
  assert.equal((await get(`users/z-last/blockedUsers/${uid}`)).exists, false);
  assert.equal((await get(`users/${uid}/blockedUsers/outbound`)).exists, false);
  assert.equal((await get('users/z-last/safetyState/blocks')).get('count'), 1);
  assert.equal((await get('users/z-last/blockedUsers/remaining')).exists, true);
  assert.equal((await get('blockNotificationCleanup/closed')).exists, false);
  assert.equal((await get('blockNotificationCleanup/unchanged')).exists, true);
});

test('restaurant metrics retain anonymous history while the profile cleanup removes orphaned private subcollections', async () => {
  const documents = {
    [`publicProfiles/${uid}`]: { avatarId: 'own-avatar', followerCount: 3 },
    [`users/${uid}/preferences/notifications`]: { likes: true },
    [`users/${uid}/savedRestaurants/cafe`]: {},
    [`users/${uid}/devices/device`]: { token: 'private-device-token' },
    'users/peer/devices/device': { token: 'other-device-token' },
    'restaurants/cafe/metricEvents/peer-event': { uid: 'peer', kind: 'views' },
    'restaurants/cafe/metricEvents/own-event': { uid, kind: 'views' },
    'restaurants/cafe/dailyMetrics/2026-11-20': { views: 2 },
  };
  for (let n = 0; n < 35; n++) documents[`users/${uid}/notifications/owned-${n}`] = { read: false };
  await seed(documents);
  assert.equal((await get(`users/${uid}`)).exists, false);
  await exhaust('restaurantMetricEvents');
  assert.ok(await exhaust('ownProfile') >= 5);
  await exhaust('ownProfile');
  for (const path of Object.keys(documents).filter(path => path.includes(uid))) {
    assert.equal((await get(path)).exists, false, path);
  }
  assert.equal((await get('restaurants/cafe/metricEvents/own-event')).exists, false);
  assert.equal((await get('restaurants/cafe/metricEvents/peer-event')).exists, true);
  assert.equal((await get('restaurants/cafe/dailyMetrics/2026-11-20')).get('views'), 2);
  assert.equal((await get('users/peer/devices/device')).exists, true);
});

test('verification cleanup cancels owned deliveries, removes evidence, and minimizes staff audit records', async () => {
  const claim = 'shared-restaurant';
  const current = eventIdFor(uid, 3, 'pending');
  const old = eventIdFor(uid, 1, 'pending');
  const other = eventIdFor('other-owner', 7, 'pending');
  const oldJob = jobIdFor(old, emailTypes.pending[0]);
  const privateAudit = 'old-closure-owned-audit-id';
  const decidedAt = new Date('2026-11-10T00:00:00Z');
  await seed({
    [`businessApplications/${uid}`]: { claimRestaurantId: claim, revision: 3, ownerUid: uid, applicant: 'Private person', evidence: 'Sensitive' },
    [`businessApplications/${uid}/decisions/old`]: { status: 'rejected', note: 'Private decision' },
    'businessApplications/other-owner': { ownerUid: 'other-owner', adminUid: uid, status: 'approved' },
    'businessApplications/other-owner/decisions/other': { status: 'approved', adminUid: uid },
    'businessEmailOutbox/own-in-flight': { applicationId: uid, payload: { to: ['private@example.test'] }, leaseId: 'in-progress' },
    'businessEmailOutbox/older-own-by-owner': { ownerUid: uid, payload: {} },
    [`businessEmailOutbox/${oldJob}`]: { applicationId: uid, ownerUid: uid, payload: {}, status: 'sent' },
    'businessEmailOutbox/other': { applicationId: 'other-owner', ownerUid: 'other-owner', status: 'queued' },
    'users/admin/socialCounters/notifications': { unread: 3 },
    [`users/admin/notifications/verification_${current}`]: { targetId: claim, type: 'verification_admin', read: false },
    [`users/admin/notifications/verification_${old}`]: { targetId: claim, type: 'verification_admin', read: false },
    [`users/admin/notifications/verification_${other}`]: { targetId: claim, type: 'verification_admin', read: false },
    [`businessVerificationAudit/${privateAudit}`]: {
      applicationId: uid, adminUid: 'other-reviewer', status: 'rejected', revision: 1,
      decidedAt, internalNotes: 'Private note', publicReason: 'Personal details',
    },
    'businessVerificationAudit/other': { applicationId: 'other-owner', adminUid: uid, status: 'approved' },
    'restaurantImportAudit/import': { operatorUid: uid, created: 10 },
  });
  for (const name of ['businessVerificationNotifications', 'businessApplication', 'businessEmailOutbox',
    'businessEmailByOwner', 'businessVerificationAudit', 'businessAuditStaff', 'businessApplicationStaff',
    'businessDecisionStaff', 'restaurantImportStaff']) await exhaust(name);
  assert.equal((await get(`businessApplications/${uid}`)).exists, false);
  assert.equal((await get(`businessApplications/${uid}/decisions/old`)).exists, false);
  assert.equal((await get('businessEmailOutbox/own-in-flight')).exists, false);
  assert.equal((await get('businessEmailOutbox/older-own-by-owner')).exists, false);
  assert.equal((await get(`businessEmailOutbox/${oldJob}`)).exists, false);
  assert.equal((await get('businessEmailOutbox/other')).exists, true);
  assert.equal((await get(`users/admin/notifications/verification_${current}`)).exists, false);
  assert.equal((await get(`users/admin/notifications/verification_${old}`)).exists, false);
  assert.equal((await get(`users/admin/notifications/verification_${other}`)).exists, true);
  assert.equal((await get('users/admin/socialCounters/notifications')).get('unread'), 1);
  assert.equal((await get(`businessVerificationAudit/${privateAudit}`)).exists, false);
  const anonymous = (await db.collection('businessVerificationAudit').where('sourceAccountClosed', '==', true).get()).docs[0];
  assert.deepEqual(Object.keys(anonymous.data()).sort(), ['decidedAt', 'revision', 'sourceAccountClosed', 'status']);
  assert.equal(anonymous.get('decidedAt').toDate().toISOString(), decidedAt.toISOString());
  assert.deepEqual((await get('businessVerificationAudit/other')).data(), { applicationId: 'other-owner', status: 'approved' });
  assert.equal((await get('businessApplications/other-owner')).get('adminUid'), undefined);
  assert.deepEqual((await get('businessApplications/other-owner/decisions/other')).data(), { status: 'approved' });
  assert.deepEqual((await get('restaurantImportAudit/import')).data(), { created: 10 });
});
