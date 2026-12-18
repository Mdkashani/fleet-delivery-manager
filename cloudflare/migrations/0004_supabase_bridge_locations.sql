-- Transitional GPS bridge: validate existing Supabase sessions, store location data in D1.
-- This table intentionally has no FK to the not-yet-migrated D1 user/shift records.
CREATE TABLE IF NOT EXISTS supabase_location_pings (
  id TEXT PRIMARY KEY,
  client_ping_id TEXT NOT NULL UNIQUE,
  supabase_user_id TEXT NOT NULL,
  driver_id TEXT NOT NULL,
  shift_id TEXT NOT NULL,
  branch_id TEXT NOT NULL,
  driver_name TEXT NOT NULL,
  lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng REAL NOT NULL CHECK (lng BETWEEN -180 AND 180),
  accuracy_m REAL NOT NULL CHECK (accuracy_m BETWEEN 0 AND 10000),
  speed_mps REAL CHECK (speed_mps IS NULL OR speed_mps BETWEEN 0 AND 150),
  heading_deg REAL CHECK (heading_deg IS NULL OR heading_deg BETWEEN 0 AND 360),
  recorded_at TEXT NOT NULL,
  received_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS supabase_location_latest_branch_idx
  ON supabase_location_pings(branch_id, received_at DESC);
CREATE INDEX IF NOT EXISTS supabase_location_driver_shift_idx
  ON supabase_location_pings(driver_id, shift_id, recorded_at DESC);
CREATE INDEX IF NOT EXISTS supabase_location_user_idx
  ON supabase_location_pings(supabase_user_id, received_at DESC);
