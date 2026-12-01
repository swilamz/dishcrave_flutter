import { z } from 'zod';

const id = z.string().regex(/^[A-Za-z0-9_-]{1,128}$/);
const placeId = z.string().regex(/^[A-Za-z0-9_-]{1,256}$/);
const checkedDay = z.iso.date();
const maxMercatorLatitude = 85.05112878;
const sourceTypes = new Set(['official_locator', 'owner_details', 'licensed_map', 'field_check']);

function locationOf(record) {
  return [record.address, record.location]
    .find(value => typeof value === 'string' && value.trim())?.trim() || '';
}

function trustedSourceUrl(value) {
  const source = typeof value === 'string' && value.length <= 1000 ? URL.parse(value) : null;
  return source?.protocol === 'https:' && !source.username && !source.password;
}

export function publicSourceUrl(value) {
  if (!trustedSourceUrl(value)) return null;
  const source = URL.parse(value);
  source.search = '';
  source.hash = '';
  return source.toString();
}

function reviewedBranchEvidence(evidence, { address, field, value, today }) {
  return !!address && evidence?.precision === 'branch' && evidence.address === address &&
    evidence[field] === value && trustedSourceUrl(evidence.sourceUrl) &&
    checkedDay.safeParse(evidence.checkedAt).success && evidence.checkedAt <= today &&
    sourceTypes.has(evidence.sourceType) && ['high', 'medium'].includes(evidence.confidence) &&
    typeof evidence.method === 'string' && evidence.method.trim().length >= 4 &&
    evidence.method.length <= 200 && typeof evidence.reviewer === 'string' &&
    evidence.reviewer.trim().length >= 2 && evidence.reviewer.length <= 120;
}

export function checkedBranchCoordinates(record, { today = new Date().toISOString().slice(0, 10) } = {}) {
  const { latitude, longitude, locationEvidence } = record;
  const address = locationOf(record);
  if (!reviewedBranchEvidence(locationEvidence, { address, field: 'latitude', value: latitude, today }) ||
      locationEvidence.longitude !== longitude ||
      !Number.isFinite(latitude) || !Number.isFinite(longitude) ||
      Math.abs(latitude) > maxMercatorLatitude || Math.abs(longitude) > 180 ||
      (latitude === 0 && longitude === 0)) return null;
  const region = [record.city, address].join(' ').toLowerCase();
  if (/alexandria|الإسكندرية|الاسكندرية/.test(region) &&
      (latitude < 30.7 || latitude > 31.6 || longitude < 29.2 || longitude > 30.5)) return null;
  return { latitude, longitude };
}

export function checkedBranchPlaceId(record, { today = new Date().toISOString().slice(0, 10) } = {}) {
  const value = record.googlePlaceId;
  const address = locationOf(record);
  return placeId.safeParse(value).success &&
      reviewedBranchEvidence(record.placeIdEvidence, { address, field: 'placeId', value, today })
    ? value : null;
}

const evidenceSchema = z.strictObject({
  restaurantId: id,
  address: z.string().trim().min(1).max(400),
  latitude: z.number(), longitude: z.number(),
  precision: z.literal('branch'), checkedAt: checkedDay,
  sourceUrl: z.string().trim().refine(trustedSourceUrl),
  sourceType: z.enum(['official_locator', 'owner_details', 'licensed_map', 'field_check']),
  confidence: z.enum(['high', 'medium']),
  method: z.string().trim().min(4).max(200),
  reviewer: z.string().trim().min(2).max(120),
});

const placeEvidenceSchema = z.strictObject({
  restaurantId: id,
  address: z.string().trim().min(1).max(400),
  placeId,
  precision: z.literal('branch'),
  checkedAt: checkedDay,
  sourceUrl: z.string().trim().refine(trustedSourceUrl),
  sourceType: z.enum(['official_locator', 'owner_details', 'licensed_map', 'field_check']),
  confidence: z.enum(['high', 'medium']),
  method: z.string().trim().min(4).max(200),
  reviewer: z.string().trim().min(2).max(120),
});

// Planning accepts reviewed evidence and a local export only. Publication uses
// an independently authorized migration that compares each before snapshot.
export function planRestaurantLocations(catalog, evidence, { today = new Date().toISOString().slice(0, 10) } = {}) {
  const records = z.array(z.looseObject({ id })).parse(catalog);
  const byId = new Map(records.map(row => [row.id, row]));
  if (byId.size !== records.length) throw new Error('The catalog contains duplicate restaurant IDs.');
  const reviewed = z.array(evidenceSchema).max(1000).parse(evidence);
  const ids = new Set();
  return reviewed.map(({ restaurantId, ...locationEvidence }) => {
    if (ids.has(restaurantId)) throw new Error(`Duplicate review for ${restaurantId}.`);
    ids.add(restaurantId);
    const current = byId.get(restaurantId);
    if (!current) throw new Error(`No canonical listing for ${restaurantId}.`);
    if (locationEvidence.checkedAt > today) throw new Error(`Future verification date for ${restaurantId}.`);
    const { latitude, longitude } = locationEvidence;
    const coords = checkedBranchCoordinates({ ...current, latitude, longitude, locationEvidence });
    if (!coords) throw new Error(`Coordinates or branch evidence failed validation for ${restaurantId}.`);
    return {
      restaurantId,
      before: {
        address: locationOf(current), latitude: current.latitude ?? null,
        longitude: current.longitude ?? null, locationEvidence: current.locationEvidence ?? null,
      },
      after: { ...coords, locationEvidence },
    };
  });
}

export function planRestaurantPlaceIds(catalog, evidence, { today = new Date().toISOString().slice(0, 10) } = {}) {
  const records = z.array(z.looseObject({ id })).parse(catalog);
  const byId = new Map(records.map(row => [row.id, row]));
  if (byId.size !== records.length) throw new Error('The catalog contains duplicate restaurant IDs.');
  const reviewed = z.array(placeEvidenceSchema).max(1000).parse(evidence);
  const ids = new Set();
  return reviewed.map(({ restaurantId, placeId: googlePlaceId, ...placeIdEvidence }) => {
    if (ids.has(restaurantId)) throw new Error(`Duplicate review for ${restaurantId}.`);
    ids.add(restaurantId);
    const current = byId.get(restaurantId);
    if (!current) throw new Error(`No canonical listing for ${restaurantId}.`);
    if (placeIdEvidence.checkedAt > today) throw new Error(`Future verification date for ${restaurantId}.`);
    const after = { googlePlaceId, placeIdEvidence: { ...placeIdEvidence, placeId: googlePlaceId } };
    if (!checkedBranchPlaceId({ ...current, ...after }, { today })) {
      throw new Error(`Place ID or branch evidence failed validation for ${restaurantId}.`);
    }
    return {
      restaurantId,
      before: {
        address: locationOf(current), googlePlaceId: current.googlePlaceId ?? null,
        placeIdEvidence: current.placeIdEvidence ?? null,
      },
      after,
    };
  });
}
