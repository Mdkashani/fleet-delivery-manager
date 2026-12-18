-- Full operational schema for the Cloudflare-only Peyk backend.
-- Additive migration: legacy prototype tables are retained; the temporary external
-- GPS bridge is renamed to a neutral archive after any compatible rows are copied.
ALTER TABLE branches ADD COLUMN code TEXT;
ALTER TABLE branches ADD COLUMN radius_m INTEGER NOT NULL DEFAULT 180 CHECK (radius_m BETWEEN 10 AND 5000);
ALTER TABLE branches ADD COLUMN maps_url TEXT NOT NULL DEFAULT '';
ALTER TABLE branches ADD COLUMN dispatch_enabled INTEGER NOT NULL DEFAULT 0 CHECK (dispatch_enabled IN (0,1));
UPDATE branches SET code=id WHERE code IS NULL;
UPDATE branches SET dispatch_enabled=CASE WHEN id='main' THEN 1 ELSE 0 END;
UPDATE branches SET code='main',name='شعبه اصلی',phone='1899',latitude=35.6939722,longitude=51.4885794,radius_m=180,is_active=1,dispatch_enabled=1 WHERE id='main';
UPDATE branches SET code='tehran-pars',name='شعبه تهران‌پارس',phone='1899',latitude=35.726777,longitude=51.522479,radius_m=180,is_active=1,dispatch_enabled=0 WHERE id='tehran-pars';
CREATE UNIQUE INDEX IF NOT EXISTS branches_code_unique ON branches(code) WHERE code IS NOT NULL;

ALTER TABLE users ADD COLUMN phone TEXT;
ALTER TABLE users ADD COLUMN access_scope TEXT NOT NULL DEFAULT 'branch' CHECK (access_scope IN ('branch','global'));
CREATE UNIQUE INDEX IF NOT EXISTS users_phone_unique ON users(phone) WHERE phone IS NOT NULL AND phone <> '';

ALTER TABLE shifts ADD COLUMN vehicle_id TEXT;
ALTER TABLE shifts ADD COLUMN checkin_lat REAL;
ALTER TABLE shifts ADD COLUMN checkin_lng REAL;
ALTER TABLE shifts ADD COLUMN checkout_lat REAL;
ALTER TABLE shifts ADD COLUMN checkout_lng REAL;
ALTER TABLE shifts ADD COLUMN driver_id TEXT;

CREATE TABLE IF NOT EXISTS drivers (
  id TEXT PRIMARY KEY,
  user_id TEXT UNIQUE REFERENCES users(id) ON DELETE SET NULL,
  full_name TEXT NOT NULL,
  phone TEXT,
  employee_code TEXT UNIQUE,
  notes TEXT,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  operational_status TEXT NOT NULL DEFAULT 'offline'
    CHECK (operational_status IN ('offline','present','available','assigned','delivering','returning','gps_stale')),
  home_branch_id TEXT REFERENCES branches(id) ON DELETE SET NULL,
  dispatch_rank INTEGER NOT NULL DEFAULT 100 CHECK (dispatch_rank > 0),
  last_dispatch_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS drivers_home_branch_status_queue_idx
  ON drivers(home_branch_id, operational_status, dispatch_rank, last_dispatch_at);
CREATE INDEX IF NOT EXISTS drivers_user_id_idx ON drivers(user_id);
UPDATE shifts SET driver_id=(SELECT d.id FROM drivers d WHERE d.user_id=shifts.courier_id) WHERE driver_id IS NULL;
CREATE UNIQUE INDEX IF NOT EXISTS shifts_one_active_per_driver_idx ON shifts(driver_id) WHERE status='active';

CREATE TABLE IF NOT EXISTS vehicles (
  id TEXT PRIMARY KEY,
  driver_id TEXT NOT NULL REFERENCES drivers(id) ON DELETE RESTRICT,
  vehicle_type TEXT NOT NULL CHECK (vehicle_type IN ('motorcycle','pickup','van','other')),
  plate_number TEXT,
  label TEXT,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1))
);
CREATE INDEX IF NOT EXISTS vehicles_driver_active_idx ON vehicles(driver_id,is_active);

CREATE TABLE IF NOT EXISTS customers (
  id TEXT PRIMARY KEY,
  full_name TEXT NOT NULL,
  phone TEXT,
  address TEXT NOT NULL,
  lat REAL,
  lng REAL,
  notes TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  CHECK ((lat IS NULL) = (lng IS NULL)),
  CHECK (lat IS NULL OR lat BETWEEN -90 AND 90),
  CHECK (lng IS NULL OR lng BETWEEN -180 AND 180)
);
CREATE INDEX IF NOT EXISTS customers_name_idx ON customers(full_name);

CREATE TABLE IF NOT EXISTS orders (
  id TEXT PRIMARY KEY,
  order_number TEXT NOT NULL UNIQUE,
  customer_id TEXT NOT NULL REFERENCES customers(id) ON DELETE RESTRICT,
  package_count INTEGER NOT NULL DEFAULT 1 CHECK (package_count > 0),
  delivery_notes TEXT,
  time_window_start TEXT,
  time_window_end TEXT,
  status TEXT NOT NULL DEFAULT 'ready'
    CHECK (status IN ('ready','assigned','in_delivery','delivered','cancelled')),
  serving_branch_id TEXT REFERENCES branches(id) ON DELETE RESTRICT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS orders_branch_status_created_idx ON orders(serving_branch_id,status,created_at DESC);
CREATE INDEX IF NOT EXISTS orders_customer_idx ON orders(customer_id);

CREATE TABLE IF NOT EXISTS assignments (
  id TEXT PRIMARY KEY,
  driver_id TEXT NOT NULL REFERENCES drivers(id) ON DELETE RESTRICT,
  shift_id TEXT REFERENCES shifts(id) ON DELETE RESTRICT,
  vehicle_id TEXT REFERENCES vehicles(id) ON DELETE RESTRICT,
  dispatch_branch_id TEXT REFERENCES branches(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft','offered','accepted','in_progress','returning','completed','cancelled')),
  planned_start_lat REAL,
  planned_start_lng REAL,
  route_distance_m INTEGER,
  route_eta_seconds INTEGER,
  cargo_weight_kg REAL CHECK (cargo_weight_kg IS NULL OR cargo_weight_kg >= 0),
  cargo_volume_l REAL CHECK (cargo_volume_l IS NULL OR cargo_volume_l >= 0),
  cargo_notes TEXT,
  vehicle_change_requested INTEGER NOT NULL DEFAULT 0 CHECK (vehicle_change_requested IN (0,1)),
  vehicle_change_note TEXT,
  accepted_at TEXT,
  started_at TEXT,
  returned_at TEXT,
  completed_at TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS assignments_driver_status_created_idx ON assignments(driver_id,status,created_at DESC);
CREATE INDEX IF NOT EXISTS assignments_branch_status_created_idx ON assignments(dispatch_branch_id,status,created_at DESC);

CREATE TABLE IF NOT EXISTS assignment_stops (
  id TEXT PRIMARY KEY,
  assignment_id TEXT NOT NULL REFERENCES assignments(id) ON DELETE CASCADE,
  order_id TEXT NOT NULL REFERENCES orders(id) ON DELETE RESTRICT,
  stop_order INTEGER NOT NULL CHECK (stop_order > 0),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','arrived','delivered','failed','skipped')),
  arrived_at TEXT,
  delivered_at TEXT,
  delivered_lat REAL,
  delivered_lng REAL,
  failure_reason TEXT,
  driver_note TEXT,
  UNIQUE(assignment_id,stop_order),
  UNIQUE(assignment_id,order_id)
);
CREATE INDEX IF NOT EXISTS assignment_stops_order_idx ON assignment_stops(order_id);

CREATE TABLE IF NOT EXISTS driver_route_rates (
  id TEXT PRIMARY KEY,
  driver_id TEXT NOT NULL REFERENCES drivers(id) ON DELETE RESTRICT,
  route_code TEXT NOT NULL,
  amount_toman INTEGER NOT NULL CHECK (amount_toman >= 0),
  valid_from TEXT NOT NULL,
  valid_until TEXT,
  created_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  CHECK (valid_until IS NULL OR valid_until >= valid_from)
);
CREATE INDEX IF NOT EXISTS driver_route_rates_driver_dates_idx ON driver_route_rates(driver_id,valid_from DESC,valid_until);

CREATE TABLE IF NOT EXISTS route_earnings (
  id TEXT PRIMARY KEY,
  assignment_id TEXT NOT NULL UNIQUE REFERENCES assignments(id) ON DELETE RESTRICT,
  driver_id TEXT NOT NULL REFERENCES drivers(id) ON DELETE RESTRICT,
  route_code TEXT NOT NULL,
  rate_snapshot_toman INTEGER NOT NULL DEFAULT 0 CHECK (rate_snapshot_toman >= 0),
  final_amount_toman INTEGER NOT NULL DEFAULT 0 CHECK (final_amount_toman >= 0),
  tip_toman INTEGER NOT NULL DEFAULT 0 CHECK (tip_toman >= 0),
  approved INTEGER NOT NULL DEFAULT 0 CHECK (approved IN (0,1)),
  adjustment_reason TEXT,
  entered_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  entered_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS route_earnings_driver_time_idx ON route_earnings(driver_id,entered_at DESC);

CREATE TABLE IF NOT EXISTS route_alerts (
  id TEXT PRIMARY KEY,
  assignment_id TEXT NOT NULL REFERENCES assignments(id) ON DELETE RESTRICT,
  driver_id TEXT NOT NULL REFERENCES drivers(id) ON DELETE RESTRICT,
  alert_type TEXT NOT NULL CHECK (alert_type IN ('route_deviation','unexpected_stop','gps_stale')),
  deviation_m INTEGER,
  stopped_seconds INTEGER,
  lat REAL,
  lng REAL,
  details TEXT NOT NULL DEFAULT '{}',
  status TEXT NOT NULL DEFAULT 'open'
    CHECK (status IN ('open','reviewing','dismissed','confirmed','needs_driver_note')),
  reviewer_id TEXT REFERENCES users(id) ON DELETE SET NULL,
  reviewer_note TEXT,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  reviewed_at TEXT
);
CREATE INDEX IF NOT EXISTS route_alerts_status_time_idx ON route_alerts(status,created_at DESC);

CREATE TABLE IF NOT EXISTS audit_events (
  id TEXT PRIMARY KEY,
  actor_id TEXT REFERENCES users(id) ON DELETE SET NULL,
  driver_id TEXT REFERENCES drivers(id) ON DELETE SET NULL,
  assignment_id TEXT REFERENCES assignments(id) ON DELETE SET NULL,
  event_type TEXT NOT NULL,
  event_data_json TEXT NOT NULL DEFAULT '{}',
  lat REAL,
  lng REAL,
  occurred_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);
CREATE INDEX IF NOT EXISTS audit_events_driver_time_idx ON audit_events(driver_id,occurred_at DESC);
CREATE INDEX IF NOT EXISTS audit_events_assignment_time_idx ON audit_events(assignment_id,occurred_at DESC);

CREATE TABLE IF NOT EXISTS branch_manager_members (
  branch_id TEXT NOT NULL REFERENCES branches(id) ON DELETE CASCADE,
  user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0,1)),
  assigned_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  assigned_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  PRIMARY KEY(branch_id,user_id)
);
CREATE INDEX IF NOT EXISTS branch_manager_user_active_idx ON branch_manager_members(user_id,is_active);

CREATE TABLE IF NOT EXISTS branch_support_requests (
  id TEXT PRIMARY KEY,
  source_branch_id TEXT NOT NULL REFERENCES branches(id) ON DELETE RESTRICT,
  target_branch_id TEXT NOT NULL REFERENCES branches(id) ON DELETE RESTRICT,
  order_id TEXT NOT NULL REFERENCES orders(id) ON DELETE RESTRICT,
  requested_driver_count INTEGER NOT NULL DEFAULT 1 CHECK (requested_driver_count BETWEEN 1 AND 20),
  cargo_description TEXT NOT NULL,
  vehicle_type TEXT NOT NULL CHECK (vehicle_type IN ('motorcycle','pickup','van','other')),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','cancelled','fulfilled')),
  review_note TEXT,
  review_reason_code TEXT,
  created_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  reviewed_by TEXT REFERENCES users(id) ON DELETE SET NULL,
  reviewed_at TEXT,
  CHECK (source_branch_id <> target_branch_id)
);
CREATE INDEX IF NOT EXISTS branch_support_target_status_idx ON branch_support_requests(target_branch_id,status,created_at DESC);

CREATE TABLE IF NOT EXISTS branch_support_request_drivers (
  id TEXT PRIMARY KEY,
  request_id TEXT NOT NULL REFERENCES branch_support_requests(id) ON DELETE CASCADE,
  driver_id TEXT NOT NULL REFERENCES drivers(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'invited'
    CHECK (status IN ('invited','accepted','rejected','assigned','cancelled')),
  invited_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  responded_at TEXT,
  response_reason TEXT,
  UNIQUE(request_id,driver_id)
);
CREATE INDEX IF NOT EXISTS branch_support_driver_status_idx ON branch_support_request_drivers(driver_id,status,invited_at DESC);

CREATE TABLE IF NOT EXISTS daily_settlements (
  id TEXT PRIMARY KEY,
  settlement_date TEXT NOT NULL,
  driver_id TEXT NOT NULL REFERENCES drivers(id) ON DELETE RESTRICT,
  assignment_count INTEGER NOT NULL DEFAULT 0,
  stop_count INTEGER NOT NULL DEFAULT 0,
  package_count INTEGER NOT NULL DEFAULT 0,
  fare_total_toman INTEGER NOT NULL DEFAULT 0,
  tip_total_toman INTEGER NOT NULL DEFAULT 0,
  total_toman INTEGER GENERATED ALWAYS AS (fare_total_toman + tip_total_toman) STORED,
  manager_id TEXT NOT NULL REFERENCES users(id) ON DELETE RESTRICT,
  settled_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  UNIQUE(settlement_date,driver_id)
);
CREATE TABLE IF NOT EXISTS daily_settlement_items (
  id TEXT PRIMARY KEY,
  settlement_id TEXT NOT NULL REFERENCES daily_settlements(id) ON DELETE RESTRICT,
  assignment_id TEXT NOT NULL REFERENCES assignments(id) ON DELETE RESTRICT,
  customer_names TEXT NOT NULL DEFAULT '',
  package_count INTEGER NOT NULL DEFAULT 0,
  fare_toman INTEGER NOT NULL DEFAULT 0,
  tip_toman INTEGER NOT NULL DEFAULT 0,
  vehicle_type TEXT,
  UNIQUE(settlement_id,assignment_id)
);
CREATE INDEX IF NOT EXISTS daily_settlements_date_driver_idx ON daily_settlements(settlement_date DESC,driver_id);

ALTER TABLE location_pings ADD COLUMN driver_id TEXT REFERENCES drivers(id) ON DELETE RESTRICT;
ALTER TABLE location_pings ADD COLUMN assignment_id TEXT REFERENCES assignments(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS location_pings_driver_received_idx ON location_pings(driver_id,received_at DESC);

-- Neutral archive for historical GPS records retained during the transition.
CREATE TABLE IF NOT EXISTS legacy_location_pings (
  id TEXT PRIMARY KEY,
  client_ping_id TEXT NOT NULL UNIQUE,
  external_user_id TEXT NOT NULL,
  driver_id TEXT NOT NULL,
  shift_id TEXT NOT NULL,
  branch_id TEXT NOT NULL,
  driver_name TEXT NOT NULL,
  lat REAL NOT NULL,
  lng REAL NOT NULL,
  accuracy_m REAL NOT NULL,
  speed_mps REAL,
  heading_deg REAL,
  recorded_at TEXT NOT NULL,
  received_at TEXT,
  created_at TEXT
);

CREATE VIEW IF NOT EXISTS profiles AS
SELECT id,display_name AS full_name,phone,
       CASE role WHEN 'courier' THEN 'driver' ELSE role END AS role,
       is_active,created_at
FROM users;

CREATE VIEW IF NOT EXISTS assignment_progress AS
SELECT a.id AS assignment_id,
       COUNT(s.id) AS total_stops,
       SUM(CASE WHEN s.status='delivered' THEN 1 ELSE 0 END) AS delivered_stops,
       MAX(COUNT(s.id)-SUM(CASE WHEN s.status='delivered' THEN 1 ELSE 0 END),0) AS remaining_stops
FROM assignments a LEFT JOIN assignment_stops s ON s.assignment_id=a.id
GROUP BY a.id;

CREATE TRIGGER IF NOT EXISTS audit_events_no_update
BEFORE UPDATE ON audit_events BEGIN SELECT RAISE(ABORT,'audit_events_are_immutable'); END;
CREATE TRIGGER IF NOT EXISTS audit_events_no_delete
BEFORE DELETE ON audit_events BEGIN SELECT RAISE(ABORT,'audit_events_are_immutable'); END;
