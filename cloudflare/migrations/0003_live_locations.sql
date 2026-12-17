-- Append-only location history for courier live tracking.
-- All timestamps are UTC ISO-8601; received_at is assigned by D1.
CREATE TABLE IF NOT EXISTS location_pings (
  id TEXT PRIMARY KEY,
  client_ping_id TEXT NOT NULL UNIQUE,
  courier_id TEXT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  shift_id TEXT NOT NULL REFERENCES shifts(id) ON DELETE RESTRICT,
  branch_id TEXT NOT NULL REFERENCES branches(id) ON DELETE RESTRICT,
  lat REAL NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng REAL NOT NULL CHECK (lng BETWEEN -180 AND 180),
  accuracy_m REAL NOT NULL CHECK (accuracy_m BETWEEN 0 AND 10000),
  speed_mps REAL CHECK (speed_mps IS NULL OR speed_mps >= 0),
  heading_deg REAL CHECK (heading_deg IS NULL OR heading_deg BETWEEN 0 AND 360),
  recorded_at TEXT NOT NULL,
  received_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS location_pings_branch_received_idx
  ON location_pings(branch_id, received_at DESC);
CREATE INDEX IF NOT EXISTS location_pings_courier_shift_recorded_idx
  ON location_pings(courier_id, shift_id, recorded_at DESC);
CREATE INDEX IF NOT EXISTS location_pings_shift_received_idx
  ON location_pings(shift_id, received_at DESC);
