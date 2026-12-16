import sqlite3
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MIGRATION = ROOT / "migrations" / "0002_sales_missions.sql"

class SalesMissionSchemaTests(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.db.execute("PRAGMA foreign_keys=ON")
        self.db.executescript("""
          CREATE TABLE branches(id TEXT PRIMARY KEY, name TEXT NOT NULL);
          CREATE TABLE users(id TEXT PRIMARY KEY, username TEXT NOT NULL UNIQUE,
            role TEXT NOT NULL, branch_id TEXT REFERENCES branches(id));
          INSERT INTO branches VALUES ('b1','Main');
          INSERT INTO users VALUES ('admin','admin','admin',NULL);
          INSERT INTO users VALUES ('manager','manager','manager','b1');
          INSERT INTO users VALUES ('courier','courier','courier','b1');
        """)
        self.db.executescript(MIGRATION.read_text(encoding="utf-8"))

    def tearDown(self):
        self.db.close()

    def mission(self, status="awaiting_fare", fare=None):
        self.db.execute("""INSERT INTO shopping_missions
          (id, mission_code, branch_id, courier_id, created_by, destination,
           description, scheduled_at, fare_toman, status)
          VALUES ('m1','SM-0001','b1','courier','manager','بازار تهران',
           'خرید اقلام فروشگاه','2026-12-20T08:00:00Z',?,?)""", (fare, status))

    def test_mission_requires_destination_and_valid_status(self):
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("""INSERT INTO shopping_missions
              (id,mission_code,branch_id,courier_id,created_by,destination,description,scheduled_at,status)
              VALUES ('m1','SM-1','b1','courier','manager','','خرید','2026-12-20T08:00:00Z','awaiting_fare')""")
        with self.assertRaises(sqlite3.IntegrityError):
            self.mission(status="unknown")

    def test_fare_is_nullable_until_manager_sets_it_and_cannot_be_negative(self):
        self.mission()
        self.assertIsNone(self.db.execute("SELECT fare_toman FROM shopping_missions WHERE id='m1'").fetchone()[0])
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("UPDATE shopping_missions SET fare_toman=-1 WHERE id='m1'")

    def test_each_completed_mission_has_at_most_one_earning(self):
        self.mission(status="completed", fare=250000)
        entry = ("le1", "courier", "shopping_mission_fare", 250000, 250000,
                 "shopping_mission", "m1", "کرایه سفر فروشگاهی", "manager")
        sql = """INSERT INTO ledger_entries
          (id,courier_id,entry_type,amount_toman,balance_delta_toman,source_type,source_id,description,actor_user_id)
          VALUES (?,?,?,?,?,?,?,?,?)"""
        self.db.execute(sql, entry)
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(sql, ("le2", *entry[1:]))

    def test_ledger_rejects_zero_or_mismatched_amount(self):
        self.mission(status="completed", fare=250000)
        sql = """INSERT INTO ledger_entries
          (id,courier_id,entry_type,amount_toman,balance_delta_toman,source_type,source_id,actor_user_id)
          VALUES (?,?,?,?,?,?,?,?)"""
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(sql, ("le0", "courier", "shopping_mission_fare", 0, 0, "shopping_mission", "m1", "manager"))
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(sql, ("le1", "courier", "shopping_mission_fare", 250000, 100000, "shopping_mission", "m1", "manager"))

    def test_posted_ledger_entries_are_immutable(self):
        self.mission(status="completed", fare=250000)
        self.db.execute("""INSERT INTO ledger_entries
          (id,courier_id,entry_type,amount_toman,balance_delta_toman,source_type,source_id,actor_user_id)
          VALUES ('le1','courier','shopping_mission_fare',250000,250000,'shopping_mission','m1','manager')""")
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("UPDATE ledger_entries SET amount_toman=300000 WHERE id='le1'")
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("DELETE FROM ledger_entries WHERE id='le1'")

    def test_posted_mission_events_are_immutable(self):
        self.mission()
        self.db.execute("""INSERT INTO shopping_mission_events
          (id,mission_id,actor_user_id,event_type,event_key)
          VALUES ('e1','m1','courier','fare_requested','fare-request:m1')""")
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("UPDATE shopping_mission_events SET event_type='started' WHERE id='e1'")
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute("DELETE FROM shopping_mission_events WHERE id='e1'")

    def test_offer_requires_a_fare(self):
        with self.assertRaises(sqlite3.IntegrityError):
            self.mission(status="offered", fare=None)

    def test_event_idempotency_key_is_unique(self):
        self.mission()
        sql = """INSERT INTO shopping_mission_events
          (id,mission_id,actor_user_id,event_type,event_key)
          VALUES (?,?,?,?,?)"""
        self.db.execute(sql, ("e1", "m1", "courier", "fare_requested", "fare-request:m1"))
        with self.assertRaises(sqlite3.IntegrityError):
            self.db.execute(sql, ("e2", "m1", "courier", "fare_requested", "fare-request:m1"))

if __name__ == "__main__":
    unittest.main(verbosity=2)
