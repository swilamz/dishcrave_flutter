-- The existing UNIQUE(type, normalized_email) is the role membership key.
-- Only independently confirmed interests participate in the identity view.
CREATE INDEX waitlist_identity_status ON waitlist_subscribers(normalized_email,status);
ALTER TABLE waitlist_tokens ADD COLUMN preferences_hash TEXT;
ALTER TABLE waitlist_tokens ADD COLUMN preferences_until INTEGER;
CREATE UNIQUE INDEX waitlist_preferences ON waitlist_tokens(preferences_hash) WHERE preferences_hash IS NOT NULL;
ALTER TABLE waitlist_email_outbox ADD COLUMN template_version INTEGER NOT NULL DEFAULT 1;

-- Append snapshots during genuine transitions. No subscriber backfill or deletion.
CREATE TABLE waitlist_consent_history (
  subscriber_id TEXT NOT NULL REFERENCES waitlist_subscribers(id),
  event TEXT NOT NULL CHECK(event IN ('pending_confirmation','registered','unsubscribed')),
  occurred_at INTEGER NOT NULL,
  consent_version TEXT,
  consent_at INTEGER,
  marketing_consent INTEGER NOT NULL CHECK(marketing_consent IN (0,1)),
  PRIMARY KEY(subscriber_id,event,occurred_at)
) STRICT, WITHOUT ROWID;

CREATE TABLE waitlist_metrics (
  day TEXT NOT NULL,
  event TEXT NOT NULL,
  locale TEXT NOT NULL CHECK(locale IN ('ar','en')),
  campaign TEXT NOT NULL,
  hits INTEGER NOT NULL CHECK(hits > 0),
  PRIMARY KEY(day,event,locale,campaign)
) STRICT, WITHOUT ROWID;

-- Private D1 views. Never expose the database or arbitrary SQL over HTTP.
CREATE VIEW waitlist_verified_interests AS
 SELECT s.id, s.normalized_email, s.type, s.marketing_consent
 FROM waitlist_subscribers s
 WHERE s.status IN ('registered','invited','converted') AND s.confirmed_at IS NOT NULL
   AND lower(trim(s.campaign)) NOT GLOB 'internal_release_test_*'
   AND NOT EXISTS (SELECT 1 FROM waitlist_subscribers other
     WHERE other.normalized_email=s.normalized_email AND other.status='suppressed');

CREATE VIEW waitlist_owner_overview AS
 SELECT count(*) AS submitted_interests,
   count(DISTINCT normalized_email) AS submitted_identities,
   (SELECT count(DISTINCT normalized_email) FROM waitlist_verified_interests) AS confirmed_identities,
   (SELECT count(*) FROM waitlist_verified_interests WHERE type='consumer') AS confirmed_consumers,
   (SELECT count(*) FROM waitlist_verified_interests WHERE type='business') AS confirmed_businesses,
   count(*) FILTER (WHERE status='pending_confirmation') AS pending,
   count(*) FILTER (WHERE status='unsubscribed') AS unsubscribed,
   count(DISTINCT normalized_email) FILTER (WHERE status='suppressed') AS suppressed_identities
 FROM waitlist_subscribers WHERE lower(trim(campaign)) NOT GLOB 'internal_release_test_*';

CREATE VIEW waitlist_owner_delivery AS
 SELECT o.status, o.last_error, count(*) AS jobs, min(o.created_at) AS oldest_created_ms,
    count(*) FILTER (WHERE o.status IN ('queued','sending','retry')
       AND o.created_at < (unixepoch()-900)*1000) AS delayed_over_15m
 FROM waitlist_email_outbox o JOIN waitlist_subscribers s ON s.id=o.subscriber_id
 WHERE lower(trim(s.campaign)) NOT GLOB 'internal_release_test_*'
 GROUP BY o.status, o.last_error;

-- No client-provided event can change a conversion count. One first
-- registration and one first confirmation per role even after re-enrollment.
CREATE VIEW waitlist_owner_conversions AS
 WITH interests AS (
   SELECT s.type, s.locale, s.created_at,
      COALESCE((SELECT min(h.occurred_at) FROM waitlist_consent_history h
           WHERE h.subscriber_id=s.id AND h.event='registered'),s.confirmed_at) AS confirmed,
      CASE WHEN s.campaign IN ('whatsapp','instagram','facebook','restaurant_community',
           'startup_community','direct','other') THEN s.campaign ELSE 'other' END AS source
   FROM waitlist_subscribers s WHERE lower(trim(s.campaign)) NOT GLOB 'internal_release_test_*'
 )
 SELECT date(created_at/1000,'unixepoch') AS day, type, locale, source, 'accepted' AS event, count(*) AS hits
 FROM interests GROUP BY 1,2,3,4
 UNION ALL
 SELECT date(confirmed/1000,'unixepoch'), type, locale, source, 'confirmed', count(*)
 FROM interests WHERE confirmed IS NOT NULL GROUP BY 1,2,3,4;
