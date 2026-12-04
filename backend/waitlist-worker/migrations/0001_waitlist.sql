CREATE TABLE waitlist_subscribers (
  id TEXT PRIMARY KEY NOT NULL,
  type TEXT NOT NULL CHECK (type IN ('consumer', 'business')),
  email TEXT NOT NULL CHECK (length(email) BETWEEN 3 AND 254),
  normalized_email TEXT NOT NULL CHECK (length(normalized_email) BETWEEN 3 AND 254),
  status TEXT NOT NULL CHECK (status IN (
    'pending_confirmation', 'registered', 'invited', 'converted', 'unsubscribed', 'suppressed'
  )),
  locale TEXT NOT NULL DEFAULT 'en' CHECK (locale IN ('en', 'ar')),
  first_name TEXT NOT NULL DEFAULT '',
  city TEXT NOT NULL DEFAULT '',
  platform TEXT NOT NULL DEFAULT '' CHECK (platform IN ('', 'ios', 'android', 'both')),
  restaurant_name TEXT NOT NULL DEFAULT '',
  contact_name TEXT NOT NULL DEFAULT '',
  phone TEXT NOT NULL DEFAULT '',
  business_role TEXT NOT NULL DEFAULT '',
  branch_count INTEGER CHECK (branch_count BETWEEN 1 AND 500),
  website_or_social TEXT NOT NULL DEFAULT '',
  source TEXT NOT NULL DEFAULT '',
  campaign TEXT NOT NULL DEFAULT '',
  marketing_consent INTEGER NOT NULL DEFAULT 0 CHECK (marketing_consent IN (0, 1)),
  consent_at INTEGER,
  consent_version TEXT,
  created_at INTEGER NOT NULL CHECK (created_at >= 0),
  updated_at INTEGER NOT NULL CHECK (updated_at >= created_at),
  confirmed_at INTEGER CHECK (confirmed_at >= created_at),
  unsubscribed_at INTEGER CHECK (unsubscribed_at >= created_at),
  confirmation_job_id TEXT,
  confirmation_expires_at INTEGER,
  confirmation_queued_at INTEGER,
  UNIQUE (type, normalized_email),
  CHECK ((consent_at IS NULL) = (consent_version IS NULL)),
  CHECK (consent_at IS NULL OR consent_at >= created_at),
  CHECK (status NOT IN ('registered','invited','converted') OR confirmed_at IS NOT NULL),
  CHECK (status NOT IN ('unsubscribed','suppressed') OR marketing_consent = 0),
  CHECK (status <> 'unsubscribed' OR unsubscribed_at IS NOT NULL),
  CHECK (confirmation_job_id IS NULL OR (
    confirmation_queued_at IS NOT NULL AND confirmation_expires_at > confirmation_queued_at
  ))
) STRICT;

CREATE INDEX waitlist_subscribers_status_recent ON waitlist_subscribers(status, created_at DESC, id DESC);
CREATE INDEX waitlist_subscribers_recent ON waitlist_subscribers(created_at DESC, id DESC);

CREATE TABLE waitlist_tokens (
  hash TEXT PRIMARY KEY NOT NULL CHECK (length(hash) = 64 AND hash NOT GLOB '*[^a-f0-9]*'),
  subscriber_id TEXT NOT NULL REFERENCES waitlist_subscribers(id) ON DELETE CASCADE,
  purpose TEXT NOT NULL CHECK (purpose IN ('confirm', 'unsubscribe', 'profile')),
  job_id TEXT,
  created_at INTEGER NOT NULL CHECK (created_at >= 0),
  expires_at INTEGER,
  used_at INTEGER,
  CHECK (purpose = 'unsubscribe' OR (expires_at IS NOT NULL AND expires_at > created_at)),
  CHECK (used_at IS NULL OR used_at >= created_at)
) STRICT;

CREATE INDEX waitlist_tokens_subscriber ON waitlist_tokens(subscriber_id, purpose);
CREATE INDEX waitlist_tokens_expiry ON waitlist_tokens(expires_at) WHERE expires_at IS NOT NULL;

CREATE TABLE waitlist_rate_limits (
  scope TEXT NOT NULL,
  bucket TEXT NOT NULL,
  starts_at INTEGER NOT NULL,
  expires_at INTEGER NOT NULL,
  hits INTEGER NOT NULL CHECK (hits > 0),
  PRIMARY KEY (scope, bucket, starts_at),
  CHECK (expires_at > starts_at)
) STRICT, WITHOUT ROWID;

CREATE INDEX waitlist_rate_limits_expiry ON waitlist_rate_limits(expires_at);
