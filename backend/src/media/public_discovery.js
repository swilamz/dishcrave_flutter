import { FieldPath } from 'firebase-admin/firestore';
import { checkedCustomerRating } from './customer_rating.js';
import { z } from 'zod';
import { isDiscoverableRestaurant } from './business_identity.js';
import { MediaError } from './config.js';
import { checkedBranchCoordinates, checkedBranchPlaceId, publicSourceUrl } from './restaurant_location_evidence.js';

const id = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
const pageQuery = z.strictObject({ after: id.optional() });
const pageSize = 24;
const maximumMenuItems = 60;
const text = (value, limit) => typeof value === 'string' ? value.trim().slice(0, limit) : '';
const isoDay = /^\d{4}-\d{2}-\d{2}$/;
const scheduleDays = ['mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun'];
const scheduleClock = /^(\d{2}):(\d{2})$/;
const diningOptions = new Set(['dine_in', 'takeaway']);
const dietaryOptions = new Set(['vegan', 'vegetarian', 'halal', 'gluten_free']);
const restaurantTextFields = {
  name: 120, nameAr: 120, brand: 120, branch: 120, city: 100, neighborhood: 100,
  address: 400, addressAr: 400, location: 400, category: 80, cuisine: 80,
};

function publicDate(value) {
  const today = new Date().toISOString().slice(0, 10);
  if (typeof value === 'string') {
    if (!isoDay.test(value)) return null;
    const parsed = new Date(`${value}T00:00:00Z`);
    return Number.isFinite(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value && value <= today
      ? value : null;
  }
  const date = value instanceof Date ? value : value && typeof value.toDate === 'function'
    ? value.toDate() : null;
  if (!(date instanceof Date) || !Number.isFinite(date.getTime())) return null;
  const day = date.toISOString().slice(0, 10);
  return day <= today ? day : null;
}

function publicEvidence(record, key, field, value) {
  const evidence = record[key];
  const sourceUrl = publicSourceUrl(evidence?.sourceUrl);
  const checkedAt = publicDate(evidence?.checkedAt);
  if (!value || evidence?.[field] !== value || !sourceUrl || !checkedAt) return null;
  return { [field]: value, sourceUrl, checkedAt };
}

function publicOptionsEvidence(record, key, location, allowed) {
  const evidence = record[key];
  const sourceUrl = publicSourceUrl(evidence?.sourceUrl);
  const checkedAt = publicDate(evidence?.checkedAt);
  const options = Array.isArray(evidence?.options)
    ? [...new Set(evidence.options.filter(value => allowed.has(value)))].slice(0, 12) : [];
  if (!location || evidence?.address !== location || !sourceUrl || !checkedAt || !options.length) return null;
  return { address: location, options, sourceUrl, checkedAt };
}

function validScheduleDay(value) {
  if (typeof value !== 'string' || !isoDay.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00Z`);
  return Number.isFinite(parsed.getTime()) && parsed.toISOString().slice(0, 10) === value;
}

function scheduleMinutes(value, closing = false) {
  const match = typeof value === 'string' ? scheduleClock.exec(value) : null;
  if (!match) return null;
  const hour = Number(match[1]), minute = Number(match[2]);
  if (hour === 24 && minute === 0 && closing) return 1440;
  return hour < 24 && minute < 60 ? hour * 60 + minute : null;
}

function publicScheduleWindows(value) {
  if (!Array.isArray(value) || value.length > 8) return null;
  const windows = [];
  for (const entry of value) {
    if (!entry || typeof entry !== 'object' || Array.isArray(entry)) return null;
    const start = scheduleMinutes(entry.start);
    const end = scheduleMinutes(entry.end, true);
    if (start === null || end === null || start === end) return null;
    // Rebuild each interval so internal metadata can never cross the guest boundary.
    windows.push({ start: entry.start, end: entry.end });
  }
  return windows;
}

export function publicSchedule(record) {
  const schedule = record.openingSchedule;
  const address = text(record.address, 400) || text(record.location, 400);
  const sourceUrl = publicSourceUrl(schedule?.sourceUrl);
  const checkedAt = publicDate(schedule?.checkedAt);
  const week = schedule?.week;
  const exceptions = schedule?.exceptions ?? {};
  if (!address || schedule?.address !== address || !sourceUrl || !checkedAt ||
      typeof schedule.timezone !== 'string' || !week || typeof week !== 'object' || Array.isArray(week) ||
      Object.keys(week).length !== scheduleDays.length ||
      !scheduleDays.every(day => Object.hasOwn(week, day)) ||
      !exceptions || typeof exceptions !== 'object' || Array.isArray(exceptions) ||
      Object.keys(exceptions).length > 100) return null;
  try {
    new Intl.DateTimeFormat('en', { timeZone: schedule.timezone });
  } catch {
    return null;
  }
  const publicWeek = {};
  for (const day of scheduleDays) {
    const windows = publicScheduleWindows(week[day]);
    if (windows === null) return null;
    publicWeek[day] = windows;
  }
  const publicExceptions = {};
  for (const [day, value] of Object.entries(exceptions)) {
    if (!validScheduleDay(day)) return null;
    const windows = publicScheduleWindows(value);
    if (windows === null) return null;
    publicExceptions[day] = windows;
  }
  return {
    timezone: schedule.timezone,
    week: publicWeek,
    exceptions: publicExceptions,
    address,
    sourceUrl,
    checkedAt,
  };
}

function publicResearch(record) {
  const research = record.research;
  const researchedAt = publicDate(research?.researchedAt);
  const sources = Array.isArray(research?.sources)
    ? research.sources.map(source => publicSourceUrl(source?.url)).filter(Boolean).slice(0, 8) : [];
  return researchedAt && sources.length
    ? { researchedAt, sources: sources.map(url => ({ url })) }
    : null;
}

function selectedFields(record, fields) {
  const result = {};
  for (const [key, maximum] of Object.entries(fields)) {
    const value = text(record[key], maximum);
    if (value) result[key] = value;
  }
  return result;
}

// An enrichment can cite a different menu for a subset of dishes. The
// original source belongs only to untouched items. A later manager revision
// replaces the menu and invalidates every previous per-dish citation.
function menuEvidence(record) {
  if (record.menuUpdatedBy || !Array.isArray(record.menuItemEvidence) ||
      !record.menuItemEvidence.length) return null;
  return new Map(record.menuItemEvidence.slice(0, 100).map(entry => [entry?.id, entry]));
}

function itemSource(record, evidence, item) {
  if (!evidence) return {};
  const source = evidence.get(item.id) ?? record;
  const menuSourceUrl = publicSourceUrl(source.menuSourceUrl);
  const menuVerifiedAt = publicDate(source.menuVerifiedAt);
  if (!menuSourceUrl || !menuVerifiedAt) return {};
  return {
    menuSourceUrl, menuVerifiedAt,
    ...(['branch', 'brand'].includes(source.menuScope) ? { menuScope: source.menuScope } : {}),
  };
}

function menuItems(record, includeDetails) {
  const evidence = includeDetails ? menuEvidence(record) : null;
  if (!Array.isArray(record.menuItems)) return [];
  return record.menuItems.filter(item => item && id.safeParse(item.id).success &&
    text(item.name, 120) && (item.reviewStatus == null || item.reviewStatus === 'approved'))
    .slice(0, maximumMenuItems).map(item => ({
      id: item.id,
      ...itemSource(record, evidence, item),
      ...selectedFields(item, { name: 120, originalName: 120, category: 80 }),
      priceCents: includeDetails && Number.isSafeInteger(item.priceCents) &&
        item.priceCents >= 0 && item.priceCents <= 100_000_000 ? item.priceCents : null,
      ...(includeDetails && ['EGP', 'USD', 'EUR', 'GBP', 'SAR', 'AED'].includes(item.currency)
        ? { currency: item.currency } : {}),
    }));
}

// Shared allowlist for both audiences. The caller chooses visibility and the
// extra fields appropriate to that audience; no canonical object is copied.
function discoveryFields(record, { hoursLimit = 400 } = {}) {
  const location = text(record.address, 400) || text(record.location, 400);
  const coordinates = record.locationEvidence?.address === location ? checkedBranchCoordinates(record) : null;
  const splitSources = menuEvidence(record) !== null;
  const menuSourceUrl = splitSources ? null : publicSourceUrl(record.menuSourceUrl);
  const menuVerifiedAt = splitSources ? null : publicDate(record.menuVerifiedAt);
  const menuUpdatedAt = publicDate(record.menuUpdatedAt);
  const availability = text(record.restaurantAvailability, 32);
  const availabilityEvidence = publicEvidence(record, 'availabilityEvidence', 'availability', availability);
  const hoursEvidence = publicEvidence(record, 'hoursEvidence', 'hours', text(record.hours, hoursLimit));
  const openingSchedule = publicSchedule(record);
  const diningEvidence = publicOptionsEvidence(record, 'diningEvidence', location, diningOptions);
  const dietaryEvidence = publicOptionsEvidence(record, 'dietaryEvidence', location, dietaryOptions);
  const research = publicResearch(record);
  const customerRating = checkedCustomerRating(record.customerRating);
  return {
    ...selectedFields(record, restaurantTextFields),
    ...(customerRating ? { customerRating } : {}),
    ...(coordinates ? {
      ...coordinates,
      locationEvidenceVerified: true,
      locationEvidence: {
        precision: 'branch',
        address: text(record.locationEvidence.address, 400),
        latitude: coordinates.latitude,
        longitude: coordinates.longitude,
        sourceUrl: publicSourceUrl(record.locationEvidence.sourceUrl),
        checkedAt: text(record.locationEvidence.checkedAt, 10),
        sourceType: record.locationEvidence.sourceType,
        confidence: record.locationEvidence.confidence,
      },
    } : {}),
    verificationStatus: record.verificationStatus === 'approved' ? 'approved' : 'unclaimed',
    ...(availabilityEvidence ? { restaurantAvailability: availability, availabilityEvidence } : {}),
    ...(record.menuCoverage === 'complete' || record.menuCoverage === 'partial'
      ? { menuCoverage: record.menuCoverage } : {}),
    ...(['branch', 'brand'].includes(record.menuScope) ? { menuScope: record.menuScope } : {}),
    ...(menuSourceUrl ? { menuSourceUrl } : {}),
    ...(menuVerifiedAt ? { menuVerifiedAt } : {}),
    ...(menuUpdatedAt ? { menuUpdatedAt } : {}),
    ...(hoursEvidence ? { hoursEvidence } : {}),
    ...(openingSchedule ? { openingSchedule } : {}),
    ...(diningEvidence ? { diningEvidence } : {}),
    ...(dietaryEvidence ? { dietaryEvidence } : {}),
    ...(research ? { research } : {}),
    categories: Array.isArray(record.categories) ? record.categories.slice(0, 12)
      .map(value => text(value, 80)).filter(Boolean) : [],
  };
}

export function publicRestaurant(id, record, { detail = false } = {}) {
  if (record?.publicDiscovery !== true || !isDiscoverableRestaurant(record) || !text(record.name, 120) ||
      !['approved', 'unclaimed'].includes(record.verificationStatus)) return null;
  return {
    id,
    ...discoveryFields(record),
    menuItems: menuItems(record, detail),
    ...(detail ? selectedFields(record, { description: 1200, hours: 400 }) : {}),
  };
}

const safePrice = value => Number.isSafeInteger(value) && value >= 0 && value <= 100_000_000 ? value : null;
const safeCount = value => Number.isSafeInteger(value) && value >= 0 ? value : 0;
const currencies = new Set(['EGP', 'USD', 'EUR', 'GBP', 'SAR', 'AED']);

function customerMenuOptions(value) {
  return Array.isArray(value) ? value.filter(option => text(option?.name, 120)).slice(0, 20).map(option => ({
    name: text(option.name, 120),
    priceCents: safePrice(option.priceCents),
    ...selectedFields(option, { appliesTo: 200 }),
  })) : [];
}

export function customerMenuItems(record) {
  const evidence = menuEvidence(record);
  if (!Array.isArray(record.menuItems)) return [];
  const seen = new Set();
  return record.menuItems.filter(item => {
    if (!item || !id.safeParse(item.id).success || !text(item.name, 120) ||
        ![null, undefined, 1, 2].includes(item.schemaVersion) ||
        (item.reviewStatus !== 'approved' && (item.reviewStatus != null || item.schemaVersion === 2)) ||
        seen.has(item.id)) return false;
    seen.add(item.id);
    return true;
  }).slice(0, 100).map(item => ({
    id: item.id,
    ...itemSource(record, evidence, item),
    ...selectedFields(item, { name: 120, originalName: 120, category: 80, description: 1000 }),
    priceCents: safePrice(item.priceCents),
    currency: currencies.has(item.currency) ? item.currency : null,
    schemaVersion: item.schemaVersion === 2 ? 2 : 1,
    reviewStatus: 'approved',
    variants: customerMenuOptions(item.variants),
    modifiers: customerMenuOptions(item.modifiers),
  }));
}

function mediaIds(value) {
  return Array.isArray(value) ? [...new Set(value.filter(value => id.safeParse(value).success))].slice(0, 6) : [];
}

// Match the existing canonical claim eligibility and leave the actual claim
// authorization (including the private recovery review) to the trusted API.
function claimable(record) {
  return record.ownerUid == null && Array.isArray(record.managerUids) && record.managerUids.length === 0 &&
    ((record.listingKind === 'unclaimed' && record.verificationStatus === 'unclaimed') ||
      (record.verificationStatus === 'approved' && record.managementReviewRequired === true));
}

/** Server-owned signed-in customer projection. Legacy discoverable records
 * remain visible, without granting them an approval badge or claim rights. */
export function authenticatedRestaurant(restaurantId, record) {
  if (!id.safeParse(restaurantId).success || !isDiscoverableRestaurant(record) || !text(record.name, 120)) return null;
  const fields = discoveryFields(record, { hoursLimit: 1000 });
  const location = fields.address || fields.location;
  const placeId = record.placeIdEvidence?.address === location ? checkedBranchPlaceId(record) : null;
  const publicEmail = text(record.publicEmail, 200);
  const publicPhone = text(record.publicPhone, 32);
  const itemReviewCount = safeCount(record.itemReviewCount);
  const itemRatingAverage = record.itemRatingAverage;
  const officialWebsite = publicSourceUrl(record.officialWebsite);
  return {
    ...fields,
    ...selectedFields(record, { description: 2000, hours: 1000, district: 100, neighbourhood: 100, country: 10 }),
    ...(officialWebsite ? { officialWebsite } : {}),
    ...(['managed', 'unclaimed'].includes(record.listingKind) ? { listingKind: record.listingKind } : {}),
    claimable: claimable(record),
    locationEvidenceVerified: fields.locationEvidenceVerified === true,
    placeIdEvidenceVerified: placeId !== null,
    ...(placeId ? {
      googlePlaceId: placeId,
      placeIdEvidence: {
        precision: 'branch', address: location, placeId,
        sourceUrl: publicSourceUrl(record.placeIdEvidence.sourceUrl),
        checkedAt: record.placeIdEvidence.checkedAt,
        sourceType: record.placeIdEvidence.sourceType,
        confidence: record.placeIdEvidence.confidence,
      },
    } : {}),
    ...(z.email().safeParse(publicEmail).success ? { publicEmail } : {}),
    ...(/^\+?[0-9(). -]{6,31}$/.test(publicPhone) && publicPhone.replace(/\D/g, '').length >= 6 ? { publicPhone } : {}),
    ...(id.safeParse(record.logoId).success ? { logoId: record.logoId } : {}),
    ...(id.safeParse(record.coverId).success ? { coverId: record.coverId } : {}),
    menuIds: mediaIds(record.menuIds),
    photoIds: mediaIds(record.photoIds),
    followerCount: safeCount(record.followerCount),
    itemReviewCount,
    itemRatingAverage: itemReviewCount > 0 && Number.isFinite(itemRatingAverage) && itemRatingAverage >= 1 && itemRatingAverage <= 5
      ? itemRatingAverage : null,
    menuItems: customerMenuItems(record),
  };
}

export function publicDiscoveryService(db) {
  const restaurants = db.collection('restaurants');
  return {
    async page(input) {
      const parsed = pageQuery.safeParse(input);
      if (!parsed.success) throw new MediaError(400, 'Invalid discovery cursor.', 'invalid_discovery_cursor');
      let eligible = restaurants.where('publicDiscovery', '==', true).orderBy(FieldPath.documentId());
      if (parsed.data.after) eligible = eligible.startAfter(parsed.data.after);
      const { docs } = await eligible.limit(pageSize + 1).get();
      const rows = docs.slice(0, pageSize);
      return {
        restaurants: rows.map(row => publicRestaurant(row.id, row.data())).filter(Boolean),
        next: docs.length > pageSize ? rows.at(-1).id : null,
      };
    },
    async detail(restaurantId) {
      const parsed = id.safeParse(restaurantId);
      if (!parsed.success) throw new MediaError(404, 'Restaurant unavailable.', 'restaurant_unavailable');
      const snapshot = await restaurants.doc(parsed.data).get();
      const restaurant = publicRestaurant(snapshot.id, snapshot.data(), { detail: true });
      if (!restaurant) throw new MediaError(404, 'Restaurant unavailable.', 'restaurant_unavailable');
      const approved = await snapshot.ref.collection('reviews')
        .where('publicDiscovery', '==', true).orderBy('createdAt', 'desc').limit(32).get();
      const reviews = approved.docs.map(row => row.data()).filter(review =>
        review.authorRestaurantId == null && Number.isInteger(review.rating) && review.rating >= 1 &&
        review.rating <= 5 && text(review.text, 2000) && publicDate(review.createdAt))
        .slice(0, 8)
        .map(review => ({ rating: review.rating, text: text(review.text, 2000), createdAt: publicDate(review.createdAt) }));
      return { restaurant, reviews };
    },
  };
}
