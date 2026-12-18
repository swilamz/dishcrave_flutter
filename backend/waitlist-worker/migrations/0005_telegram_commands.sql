CREATE TABLE waitlist_telegram_webhook (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  binding_hash TEXT NOT NULL,
  registered_at INTEGER NOT NULL
) STRICT;
