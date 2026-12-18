-- One private alert per confirmed interest. No contact details or tokens here.
CREATE TABLE waitlist_owner_alerts (
  subscriber_id TEXT PRIMARY KEY NOT NULL REFERENCES waitlist_subscribers(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('consumer','business')),
  created_at INTEGER NOT NULL,
  due_at INTEGER NOT NULL,
  state TEXT NOT NULL DEFAULT 'pending' CHECK (state IN ('pending','sending','sent','failed')),
  attempts INTEGER NOT NULL DEFAULT 0,
  lease TEXT,
  sent_at INTEGER,
  last_error TEXT
) STRICT, WITHOUT ROWID;

CREATE INDEX waitlist_owner_alerts_due ON waitlist_owner_alerts(due_at, subscriber_id)
  WHERE state IN ('pending','sending');
