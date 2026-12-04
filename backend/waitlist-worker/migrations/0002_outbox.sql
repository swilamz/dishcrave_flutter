CREATE TABLE waitlist_email_outbox (
  id TEXT PRIMARY KEY NOT NULL,
  subscriber_id TEXT NOT NULL REFERENCES waitlist_subscribers(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('consumer', 'business')),
  locale TEXT NOT NULL CHECK (locale IN ('en', 'ar')),
  recipient_email TEXT NOT NULL,
  recipient_name TEXT NOT NULL DEFAULT '',
  restaurant_name TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'queued'
    CHECK (status IN ('queued', 'retry', 'sending', 'sent', 'failed', 'cancelled')),
  attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  created_at INTEGER NOT NULL,
  next_attempt_at INTEGER NOT NULL,
  last_attempt_at INTEGER,
  -- Earliest unresolved attempt that may have reached Resend.
  uncertain_since INTEGER,
  lease_id TEXT,
  lease_until INTEGER,
  payload_hash TEXT,
  provider_id TEXT,
  sent_at INTEGER,
  last_error TEXT
) STRICT;

CREATE INDEX waitlist_outbox_due ON waitlist_email_outbox (next_attempt_at, id)
  WHERE status IN ('queued', 'retry', 'sending');
CREATE INDEX waitlist_outbox_subscriber ON waitlist_email_outbox (subscriber_id, status);

CREATE TABLE waitlist_email_quota (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  day TEXT NOT NULL,
  month TEXT NOT NULL,
  day_attempts INTEGER NOT NULL CHECK (day_attempts >= 0),
  month_attempts INTEGER NOT NULL CHECK (month_attempts >= 0),
  paused_until INTEGER NOT NULL DEFAULT 0
) STRICT;
