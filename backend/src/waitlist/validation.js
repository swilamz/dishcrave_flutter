import { createHash } from 'node:crypto';
import { z } from 'zod';

/**
 * Email normalization policy:
 * 1. Trim leading/trailing whitespace and strip accidental `mailto:` prefix.
 * 2. Lowercase the entire address (case-insensitive deduplication).
 * 3. Reject control characters, whitespace inside the address, or >254 chars.
 * Note: We intentionally do NOT strip `+tag` or Gmail dots so user-provided
 * routing remains intact while preventing case/whitespace duplicates.
 */
export function normalizeEmail(raw) {
  if (typeof raw !== 'string') return '';
  return raw.trim().replace(/^mailto:/i, '').trim().toLowerCase();
}

export function isValidEmailFormat(email) {
  if (!email || email.length > 254) return false;
  if (/[\s\u0000-\u001F\u007F]/.test(email)) return false;
  const parts = email.split('@');
  if (parts.length !== 2) return false;
  const [local, domain] = parts;
  if (!local || local.length > 64 || local.startsWith('.') || local.endsWith('.') || local.includes('..')) {
    return false;
  }
  if (!domain || domain.length > 253 || !domain.includes('.') || domain.startsWith('.') || domain.endsWith('.') || domain.includes('..')) {
    return false;
  }
  return /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+$/i.test(local) &&
    /^[a-z0-9-]+(\.[a-z0-9-]+)+$/i.test(domain);
}

/**
 * Normalizes and validates Egyptian mobile and landline phone numbers.
 * Accepts:
 * - Mobile: +201[0125]XXXXXXXX, 00201[0125]XXXXXXXX, 01[0125]XXXXXXXX
 * - Landline: +20[23]XXXXXXX(X), 0[23]XXXXXXX(X)
 * Returns E.164 (+20...) or null if invalid.
 */
export function normalizeEgyptianPhone(raw) {
  if (typeof raw !== 'string') return null;
  const cleaned = raw.trim().replace(/[\s\-().]/g, '');
  if (!cleaned) return '';

  let national = cleaned;
  if (national.startsWith('+20')) {
    national = national.slice(3);
  } else if (national.startsWith('0020')) {
    national = national.slice(4);
  } else if (national.startsWith('20') && national.length >= 11) {
    national = national.slice(2);
  } else if (national.startsWith('0')) {
    national = national.slice(1);
  } else {
    return null;
  }

  // Mobile: 10, 11, 12, 15 followed by 8 digits (total 10 digits)
  if (/^1[0125]\d{8}$/.test(national)) {
    return `+20${national}`;
  }
  // Landline (Cairo 2, Alexandria 3, regional 40-97): 8-9 digits
  if (/^(?:[23]\d{7,8}|[45689]\d{7})$/.test(national)) {
    return `+20${national}`;
  }
  return null;
}

export function dedupKeyFor(type, normalizedEmail) {
  return createHash('sha256').update(`${type}:${normalizedEmail}`).digest('hex');
}

export function sha256Hex(value) {
  return createHash('sha256').update(String(value)).digest('hex');
}

const cleanText = (min, max) =>
  z.string().trim().min(min).max(max).refine(
    v => !/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/.test(v),
    'Invalid characters',
  );

const optionalCleanText = max =>
  z.string().trim().max(max).refine(
    v => !/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/.test(v),
    'Invalid characters',
  ).optional().or(z.literal(''));

const emailField = z.string().trim().max(254).transform(normalizeEmail).refine(isValidEmailFormat, {
  message: 'Invalid email address',
});

const localeField = z.enum(['en', 'ar']).default('en');
const platformField = z.enum(['ios', 'android', 'both']);
const businessRoleField = z.enum([
  'owner',
  'co_owner',
  'general_manager',
  'marketing_manager',
  'operations_manager',
  'authorized_rep',
]);

export const consumerRegistrationSchema = z.strictObject({
  email: emailField,
  firstName: optionalCleanText(80),
  city: optionalCleanText(80),
  platform: platformField.optional(),
  locale: localeField,
  marketingConsent: z.boolean().default(false),
  honeypot: z.string().max(200).optional(),
  source: optionalCleanText(64),
});

export const consumerProfileUpdateSchema = z.strictObject({
  followUpToken: z.string().regex(/^[a-f0-9]{64}$/),
  firstName: optionalCleanText(80),
  city: optionalCleanText(80),
  platform: platformField.optional(),
});

export const businessRegistrationSchema = z.strictObject({
  restaurantName: cleanText(2, 140),
  contactName: cleanText(2, 120),
  email: emailField,
  phone: z.string().trim().max(32).optional().or(z.literal('')).transform((val, ctx) => {
    if (!val) return '';
    const normalized = normalizeEgyptianPhone(val);
    if (normalized === null) {
      ctx.addIssue({ code: 'custom', message: 'Invalid Egyptian phone number' });
      return z.NEVER;
    }
    return normalized;
  }),
  city: cleanText(2, 80),
  role: businessRoleField,
  branchCount: z.union([
    z.number().int().min(1).max(500),
    z.string().trim().regex(/^\d{1,3}$/).transform(Number).pipe(z.number().int().min(1).max(500)),
  ]).optional().nullable(),
  websiteOrSocial: z.string().trim().max(300).optional().or(z.literal('')).refine(val => {
    if (!val) return true;
    try {
      const parsed = new URL(val.startsWith('http') ? val : `https://${val}`);
      return (parsed.protocol === 'https:' || parsed.protocol === 'http:') && parsed.hostname.includes('.');
    } catch {
      return false;
    }
  }, 'Invalid website or social URL'),
  locale: localeField,
  marketingConsent: z.boolean().default(false),
  honeypot: z.string().max(200).optional(),
  source: optionalCleanText(64),
});

export const tokenActionSchema = z.strictObject({
  token: z.string().regex(/^[a-f0-9]{64}$/),
});

export const WAITLIST_STATUSES = [
  'pending_confirmation',
  'registered',
  'invited',
  'converted',
  'unsubscribed',
];

export const adminStatusUpdateSchema = z.strictObject({
  entryId: z.string().regex(/^[A-Za-z0-9_-]{8,128}$/),
  status: z.enum(['registered', 'invited', 'converted', 'unsubscribed']),
  adminNote: optionalCleanText(500),
});
