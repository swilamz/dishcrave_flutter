import { z } from 'zod';

export const hexToken = /^[a-f0-9]{64}$/;
const tokenField = z.string().regex(hexToken);
const kind = z.enum(['consumer', 'business']);
const locale = z.enum(['en', 'ar']).default('en');
const platform = z.enum(['ios', 'android', 'both']);
const cleanText = (min, max) => z.string().trim().min(min).max(max)
  .refine(value => !/[\u0000-\u001f\u007f]/.test(value));
const optionalText = max => cleanText(0, max).optional();
const turnstile = z.string().min(1).max(2048);

// Keep the legacy policy, including +tags and dots in the local part.
export function normalizeEmail(value) {
  return value.trim().replace(/^mailto:/i, '').trim().toLowerCase();
}

function emailFormat(email) {
  if (email.length > 254) return false;
  const [local, domain, extra] = email.split('@');
  return extra === undefined && !!local && !!domain && local.length <= 64 &&
    !local.startsWith('.') && !local.endsWith('.') && !local.includes('..') &&
    /^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+$/i.test(local) &&
    domain.includes('.') && domain.split('.').every(label =>
      /^(?!-)[a-z0-9-]{1,63}(?<!-)$/i.test(label));
}

const emailField = z.string().max(270).transform(normalizeEmail).refine(emailFormat);

function egyptianPhone(value) {
  let digits = value.replace(/[\s().-]/g, '');
  if (!digits) return '';
  if (digits.startsWith('+20')) digits = digits.slice(3);
  else if (digits.startsWith('0020')) digits = digits.slice(4);
  else if (digits.startsWith('20') && digits.length >= 11) digits = digits.slice(2);
  else if (digits.startsWith('0')) digits = digits.slice(1);
  else return null;
  return /^(?:1[0125]\d{8}|[23]\d{7,8}|[45689]\d{7})$/.test(digits) ? `+20${digits}` : null;
}

const phoneField = cleanText(0, 32).default('').transform((value, context) => {
  const result = egyptianPhone(value);
  if (result === null) {
    context.addIssue({code: 'custom', message: 'Invalid phone number'});
    return z.NEVER;
  }
  return result;
});

const websiteField = optionalText(300).refine(value => {
  if (!value) return true;
  try {
    const url = new URL(/^[a-z]+:/i.test(value) ? value : `https://${value}`);
    return (url.protocol === 'https:' || url.protocol === 'http:') &&
      url.hostname.includes('.') && !url.username && !url.password;
  } catch {
    return false;
  }
});

const campaign = z.enum(['direct','whatsapp','instagram','facebook','restaurant_community',
  'startup_community','other']).default('direct');

export const eventFields = z.strictObject({
  event: z.enum(['landing','cta','consumer_start','business_start','language','preview',
    'share_whatsapp','share_copy','share_native','error_validation','error_network',
    'error_security','error_limit','error_service']),
  locale, campaign,
});

const signupFields = {
  email: emailField,
  locale,
  consent: z.literal(true),
  marketingConsent: z.boolean().default(false),
  turnstileToken: turnstile,
  honeypot: optionalText(200),
  source: z.enum(['website','website_hero','website_closing','website_business']).optional(),
  campaign,
};

const consumerDetails = {firstName: optionalText(80), city: optionalText(80), platform: platform.optional()};
const businessDetails = {
  contactName: cleanText(2, 120).optional(),
  phone: phoneField.optional(),
  role: z.enum(['owner','co_owner','general_manager','marketing_manager','operations_manager','authorized_rep']).optional(),
  branchCount: z.union([
    z.number().int().min(1).max(500),
    z.string().trim().regex(/^\d{1,3}$/).transform(Number).pipe(z.number().int().min(1).max(500)),
  ]).optional().nullable(),
  websiteOrSocial: websiteField,
};

// Older public pages may still post optional fields during the staged rollout.
export const consumerFields = z.strictObject({...signupFields, ...consumerDetails});
export const businessFields = z.strictObject({
  ...signupFields, ...businessDetails, restaurantName: cleanText(2, 140), city: cleanText(2, 80),
});

export const resendFields = z.strictObject({email: emailField, type: kind.default('consumer'), turnstileToken: turnstile});
export const tokenFields = z.strictObject({token: tokenField});
export const confirmationFields = z.strictObject({token: tokenField, marketingConsent: z.boolean().default(false)});
const hasDetails = data => Object.keys(data).some(k => k !== 'followUpToken' && data[k]);
export const profileFields = z.strictObject({followUpToken: tokenField, ...consumerDetails}).refine(hasDetails);
export const businessProfileFields = z.strictObject({
  followUpToken: tokenField, ...businessDetails,
  restaurantName: cleanText(2,140).optional(), city: cleanText(2,80).optional(),
}).refine(hasDetails);
