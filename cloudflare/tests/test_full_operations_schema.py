import sqlite3
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MIGRATION = ROOT / "migrations" / "0005_full_operations_schema.sql"
SETTLEMENT_MIGRATION = ROOT / "migrations" / "0006_shopping_mission_settlement.sql"
CLEANUP_MIGRATION = ROOT / "migrations" / "0007_remove_unused_legacy_tables.sql"


class FullOperationsSchemaTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.db.execute("PRAGMA foreign_keys=ON")
        self.db.executescript("""
            CREATE TABLE branches (
              id TEXT PRIMARY KEY, name TEXT NOT NULL, address TEXT, latitude REAL,
              longitude REAL, phone TEXT, is_active INTEGER NOT NULL DEFAULT 1,
              created_at TEXT
            );
            CREATE TABLE users (
              id TEXT PRIMARY KEY, username TEXT NOT NULL UNIQUE COLLATE NOCASE,
              display_name TEXT NOT NULL, password_hash TEXT NOT NULL,
              password_salt TEXT NOT NULL, password_iterations INTEGER NOT NULL DEFAULT 210000,
              role TEXT NOT NULL CHECK(role IN ('admin','manager','courier')),
              branch_id TEXT REFERENCES branches(id), is_active INTEGER NOT NULL DEFAULT 1,
              created_at TEXT, updated_at TEXT
            );
            CREATE TABLE shifts (
              id TEXT PRIMARY KEY, courier_id TEXT NOT NULL REFERENCES users(id),
              branch_id TEXT NOT NULL REFERENCES branches(id), started_at TEXT NOT NULL,
              ended_at TEXT, start_latitude REAL, start_longitude REAL,
              end_latitude REAL, end_longitude REAL,
              status TEXT NOT NULL DEFAULT 'active'
            );
            CREATE TABLE location_pings (
              id TEXT PRIMARY KEY, client_ping_id TEXT NOT NULL UNIQUE,
              courier_id TEXT NOT NULL REFERENCES users(id),
              shift_id TEXT NOT NULL REFERENCES shifts(id),
              branch_id TEXT NOT NULL REFERENCES branches(id),
              lat REAL NOT NULL, lng REAL NOT NULL, accuracy_m REAL NOT NULL,
              speed_mps REAL, heading_deg REAL, recorded_at TEXT NOT NULL,
              received_at TEXT, created_at TEXT
            );
        """)
        self.db.executescript(
            (ROOT / "migrations" / "0002_sales_missions.sql").read_text()
        )
        self.db.executescript("""
            INSERT INTO branches(id,name,is_active) VALUES
              ('b1','Test branch',1),
              ('main','Old main',1),
              ('tehran-pars','Old Tehranpars',1);
        """)
        self.db.execute(
            """INSERT INTO users(id,username,display_name,password_hash,password_salt,role,branch_id)
               VALUES('u1','courier1','Courier','hash','salt','courier','b1')"""
        )

    def tearDown(self):
        self.db.close()

    def test_migration_creates_complete_operational_model(self):
        self.assertTrue(MIGRATION.exists(), "full operations migration must exist")
        self.db.executescript(MIGRATION.read_text())
        self.db.executescript(SETTLEMENT_MIGRATION.read_text())
        self.db.executescript(CLEANUP_MIGRATION.read_text())
        tables = {
            row[0] for row in self.db.execute(
                "SELECT name FROM sqlite_master WHERE type='table'"
            )
        }
        required = {
            "drivers", "vehicles", "customers", "orders", "assignments",
            "assignment_stops", "driver_route_rates", "route_earnings",
            "route_alerts", "audit_events", "branch_manager_members",
            "branch_support_requests", "branch_support_request_drivers",
            "daily_settlements", "daily_settlement_items", "location_pings",
            "shopping_missions", "shopping_mission_events", "ledger_entries",
            "daily_settlement_mission_items",
        }
        self.assertTrue(required.issubset(tables), sorted(required - tables))
        self.assertFalse({"jobs","earnings","job_events","legacy_location_pings"} & tables)
        columns = {
            row[1] for row in self.db.execute("PRAGMA table_info(drivers)")
        }
        self.assertTrue({
            "user_id", "home_branch_id", "operational_status",
            "dispatch_rank", "last_dispatch_at",
        }.issubset(columns))
        branch_columns = {
            row[1] for row in self.db.execute("PRAGMA table_info(branches)")
        }
        self.assertTrue({
            "code", "radius_m", "maps_url", "dispatch_enabled",
        }.issubset(branch_columns))
        shift_columns = {
            row[1] for row in self.db.execute("PRAGMA table_info(shifts)")
        }
        self.assertTrue({
            "vehicle_id", "checkin_lat", "checkin_lng",
            "checkout_lat", "checkout_lng",
        }.issubset(shift_columns))
        views = {
            row[0] for row in self.db.execute(
                "SELECT name FROM sqlite_master WHERE type='view'"
            )
        }
        self.assertIn("profiles", views)
        self.assertIn("daily_settlement_summary", views)
        branch_rows = {
            row[0]: row[1:] for row in self.db.execute(
                "SELECT id,code,latitude,longitude,dispatch_enabled FROM branches"
            )
        }
        self.assertEqual(branch_rows["main"], ("main",35.6939722,51.4885794,1))
        self.assertEqual(branch_rows["tehran-pars"], ("tehran-pars",35.726777,51.522479,0))
        self.assertEqual(
            self.db.execute("SELECT count(*) FROM drivers").fetchone()[0], 0
        )


if __name__ == "__main__":
    unittest.main()
