-- Store completed shopping mission fares in the same daily settlement as route earnings.
CREATE TABLE IF NOT EXISTS daily_settlement_mission_items (
  id TEXT PRIMARY KEY,
  settlement_id TEXT NOT NULL REFERENCES daily_settlements(id) ON DELETE CASCADE,
  mission_id TEXT NOT NULL UNIQUE REFERENCES shopping_missions(id) ON DELETE RESTRICT,
  fare_toman INTEGER NOT NULL CHECK (fare_toman > 0),
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  UNIQUE(settlement_id,mission_id)
);
CREATE INDEX IF NOT EXISTS daily_settlement_mission_items_settlement_idx
  ON daily_settlement_mission_items(settlement_id);

CREATE VIEW IF NOT EXISTS daily_settlement_summary AS
SELECT
  ds.*,
  COUNT(mi.id) AS shopping_mission_count,
  COALESCE(SUM(mi.fare_toman),0) AS shopping_mission_total_toman
FROM daily_settlements ds
LEFT JOIN daily_settlement_mission_items mi ON mi.settlement_id=ds.id
GROUP BY ds.id;
