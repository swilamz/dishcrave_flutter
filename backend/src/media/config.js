import os from 'node:os';
import path from 'node:path';
export function config(env = process.env) {
  const number = (key, fallback, max) => {
    const value = Number(env[key] ?? fallback);
    if (!Number.isInteger(value) || value < 1 || value > max) throw new Error(`Invalid ${key}`);
    return value;
  };
  const root = env.MEDIA_STORAGE_ROOT || path.join(os.homedir(), 'DishcraveMedia');
  if (!path.isAbsolute(root)) throw new Error('MEDIA_STORAGE_ROOT must be an absolute path');
  return {
    root, host: env.HOST || '0.0.0.0', port: number('PORT', 8080, 65535),
    trustLoopbackProxy: env.MEDIA_TRUST_LOOPBACK_PROXY === 'true',
    publicDiscoveryEnabled: env.PUBLIC_DISCOVERY_ENABLED === 'true',
    accountClosureEnabled: env.ACCOUNT_CLOSURE_ENABLED === 'true',
    accountClosureAcceptRequests: env.ACCOUNT_CLOSURE_ACCEPT_REQUESTS !== 'false',
    moderationEvidenceRetentionDays: env.MODERATION_EVIDENCE_RETENTION_DAYS === undefined
      ? null : number('MODERATION_EVIDENCE_RETENTION_DAYS', null, 3650),
    imageBytes: number('MAX_IMAGE_MB', 15, 30) * 1024 ** 2,
    videoBytes: number('MAX_VIDEO_MB', 100, 250) * 1024 ** 2,
    attachments: number('MAX_ATTACHMENTS_PER_POST', 6, 6),
    concurrency: number('MAX_CONCURRENT_UPLOADS', 2, 4),
    timeout: number('UPLOAD_TIMEOUT_SECONDS', 120, 600) * 1000,
    minFree: number('MIN_FREE_MB', 1024, 1048576) * 1024 ** 2,
    retention: number('DRAFT_RETENTION_HOURS', 168, 8760) * 3600000,
  };
}
export class MediaError extends Error {
  constructor(status, message, errorCode) { super(message); this.status = status; this.errorCode = errorCode; }
}
export const validId = value => typeof value === 'string' && /^[A-Za-z0-9_-]{8,100}$/.test(value);
