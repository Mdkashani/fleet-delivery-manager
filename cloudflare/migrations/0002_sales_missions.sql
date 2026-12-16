-- Sales missions are separate from customer orders but share the driver ledger.
-- All money values are integer Toman. This migration is additive and staging-first.

CREATE TABLE IF NOT EXISTS shopping_missions (
  id TEXT PRIMARY KEY,
  mission_code TEXT NOT NULL UNIQUE,
  branch_id TEXT NOT NULL REFERENCES branches(id) ON DELETE RESTRICT,
  courier_id TEXT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  created_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  destination TEXT NOT NULL CHECK (length(trim(destination)) BETWEEN 2 AND 500),
  description TEXT NOT NULL CHECK (length(trim(description)) BETWEEN 2 AND 1000),
  destination_latitude REAL CHECK (destination_latitude IS NULL OR destination_latitude BETWEEN -90 AND 90),
  destination_longitude REAL CHECK (destination_longitude IS NULL OR destination_longitude BETWEEN -180 AND 180),
  scheduled_at TEXT NOT NULL,
  fare_toman INTEGER CHECK (fare_toman IS NULL OR fare_toman >= 0),
  status TEXT NOT NULL DEFAULT 'awaiting_fare'
    CHECK (status IN ('draft','awaiting_fare','fare_requested','offered','accepted','in_progress','completed','declined','cancelled')),
  fare_requested_at TEXT,
  fare_set_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  fare_set_at TEXT,
  accepted_at TEXT,
  started_at TEXT,
  completed_at TEXT,
  cancelled_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  CHECK ((status IN ('offered','accepted','in_progress','completed') AND fare_toman IS NOT NULL)
      OR status IN ('draft','awaiting_fare','fare_requested','declined','cancelled')),
  CHECK ((destination_latitude IS NULL) = (destination_longitude IS NULL))
);

CREATE INDEX IF NOT EXISTS shopping_missions_courier_status_idx
  ON shopping_missions(courier_id, status, scheduled_at DESC);
CREATE INDEX IF NOT EXISTS shopping_missions_branch_schedule_idx
  ON shopping_missions(branch_id, scheduled_at DESC);
CREATE INDEX IF NOT EXISTS shopping_missions_status_schedule_idx
  ON shopping_missions(status, scheduled_at);

CREATE TABLE IF NOT EXISTS ledger_entries (
  id TEXT PRIMARY KEY,
  courier_id TEXT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  entry_type TEXT NOT NULL CHECK (entry_type IN (
    'delivery_fare','delivery_tip','shopping_mission_fare',
    'payout_to_courier','cash_received_from_courier',
    'adjustment_credit','adjustment_debit','reversal'
  )),
  amount_toman INTEGER NOT NULL CHECK (amount_toman > 0),
  balance_delta_toman INTEGER NOT NULL CHECK (balance_delta_toman <> 0 AND abs(balance_delta_toman) = amount_toman),
  source_type TEXT NOT NULL CHECK (source_type IN ('assignment','shopping_mission','payout','cash_receipt','adjustment','reversal')),
  source_id TEXT NOT NULL,
  description TEXT,
  actor_user_id TEXT REFERENCES users(id) ON DELETE SET NULL,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE(source_type, source_id, entry_type)
);

CREATE INDEX IF NOT EXISTS ledger_entries_courier_time_idx
  ON ledger_entries(courier_id, created_at DESC, id);
CREATE INDEX IF NOT EXISTS ledger_entries_source_idx
  ON ledger_entries(source_type, source_id);

CREATE TABLE IF NOT EXISTS shopping_mission_events (
  id TEXT PRIMARY KEY,
  mission_id TEXT NOT NULL REFERENCES shopping_missions(id) ON DELETE RESTRICT,
  actor_user_id TEXT REFERENCES users(id) ON DELETE SET NULL,
  event_type TEXT NOT NULL CHECK (event_type IN (
    'created','fare_requested','fare_set','fare_changed','accepted','declined',
    'started','completed','cancelled'
  )),
  event_key TEXT NOT NULL UNIQUE,
  event_data_json TEXT NOT NULL DEFAULT '{}'
    CHECK (json_valid(event_data_json) AND json_type(event_data_json)='object'),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

CREATE INDEX IF NOT EXISTS shopping_mission_events_mission_time_idx
  ON shopping_mission_events(mission_id, created_at, id);

-- Prevent changing posted ledger entries. Corrections must be new entries.
CREATE TRIGGER IF NOT EXISTS ledger_entries_no_update
BEFORE UPDATE ON ledger_entries
BEGIN
  SELECT RAISE(ABORT, 'ledger_entries_are_immutable');
END;

CREATE TRIGGER IF NOT EXISTS ledger_entries_no_delete
BEFORE DELETE ON ledger_entries
BEGIN
  SELECT RAISE(ABORT, 'ledger_entries_are_immutable');
END;

-- Mission events are append-only for auditability.
CREATE TRIGGER IF NOT EXISTS shopping_mission_events_no_update
BEFORE UPDATE ON shopping_mission_events
BEGIN
  SELECT RAISE(ABORT, 'shopping_mission_events_are_immutable');
END;

CREATE TRIGGER IF NOT EXISTS shopping_mission_events_no_delete
BEFORE DELETE ON shopping_mission_events
BEGIN
  SELECT RAISE(ABORT, 'shopping_mission_events_are_immutable');
END;
