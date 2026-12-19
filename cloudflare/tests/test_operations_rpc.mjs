import test from "node:test";
import assert from "node:assert/strict";
import { isValidSettlementDate, isApprovedEarning } from "../src/operations-rpc.mjs";

test("settlement date accepts valid ISO calendar dates", () => {
  assert.equal(isValidSettlementDate("2026-12-19"), true);
  assert.equal(isValidSettlementDate("2024-02-29"), true);
});

test("settlement date rejects malformed and impossible calendar dates", () => {
  assert.equal(isValidSettlementDate("19-12-2026"), false);
  assert.equal(isValidSettlementDate("2026-02-30"), false);
  assert.equal(isValidSettlementDate("2026/12/19"), false);
});

test("a courier cannot end a shift while a shopping mission remains open", async () => {
  let batches = 0;
  const DB = {
    prepare(sql) {
      return {
        bind() { return this; },
        async first() {
          if (sql.includes("FROM drivers WHERE id=?")) return { id: "driver-1", home_branch_id: "main", is_active: 1 };
          if (sql.includes("FROM shifts WHERE id=?")) return { id: "shift-1" };
          if (sql.includes("FROM shopping_missions WHERE courier_id=?")) return { id: "mission-1" };
          return null;
        },
        async run() { return { success: true }; }
      };
    },
    async batch() { batches++; return []; }
  };
  const { executeRpc } = await import("../src/operations-rpc.mjs");
  await assert.rejects(
    () => executeRpc({ DB }, { id: "courier-user", role: "courier", driver_id: "driver-1" }, "driver_finish_shift", {
      p_shift_id: "shift-1", p_lat: 35.69, p_lng: 51.48
    }),
    /سفرهای فروشگاهی باز/
  );
  assert.equal(batches, 0);
});

test("daily settlement accepts only explicitly approved route earnings", () => {
  assert.equal(isApprovedEarning(1), true);
  assert.equal(isApprovedEarning(true), true);
  assert.equal(isApprovedEarning("1"), true);
  assert.equal(isApprovedEarning(0), false);
  assert.equal(isApprovedEarning(false), false);
  assert.equal(isApprovedEarning(null), false);
});


test("manual dispatch validates the selected branch and creates an assignment", async () => {
  const branchBindings = [];
  const DB = {
    prepare(sql) {
      let params = [];
      return {
        bind(...values) { params = values; if (sql.includes("FROM branches WHERE id=?")) branchBindings.push(values[0]); return this; },
        async first() {
          if (sql.includes("FROM branches WHERE id=?")) return params[0] === "main" ? { id: "main", dispatch_enabled: 1 } : null;
          if (sql.includes("FROM shopping_missions")) return null;
          if (sql.includes("FROM drivers WHERE id=?")) return params[0] === "driver-1" ? { id: "driver-1", home_branch_id: "main", is_active: 1, operational_status: "present" } : null;
          if (sql.includes("FROM shifts WHERE driver_id=?")) return { id: "shift-1" };
          if (sql.includes("FROM vehicles WHERE id=?")) return { id: "vehicle-1" };
          if (sql.includes("SELECT COUNT(*) AS n FROM orders")) return { n: 1 };
          return null;
        },
        async run() { return { meta: { changes: 1 } }; }
      };
    },
    async batch(statements) { return statements.map(() => ({ meta: { changes: 1 } })); }
  };
  const { executeRpc } = await import("../src/operations-rpc.mjs");
  const assignmentId = await executeRpc(
    { DB },
    { id: "manager-1", role: "manager", branch_id: "main" },
    "manager_create_manual_assignment",
    { p_dispatch_branch_id: "main", p_driver_id: "driver-1", p_vehicle_id: "vehicle-1", p_order_ids: ["order-1"] }
  );
  assert.ok(assignmentId);
  assert.ok(branchBindings.includes("main"));
});


test("shopping mission creation synchronizes courier availability with active work", async () => {
  const updates = [];
  const DB = {
    prepare(sql) {
      let params = [];
      return {
        bind(...values) { params = values; return this; },
        async first() {
          if (sql.includes("FROM drivers WHERE user_id=? AND is_active=1")) {
            return { id: "driver-1", home_branch_id: "main", is_active: 1 };
          }
          return null;
        },
        async run() { updates.push({ sql, params }); return { meta: { changes: 1 } }; }
      };
    },
    async batch(statements) { return statements.map(() => ({ meta: { changes: 1 } })); }
  };
  const { executeRpc } = await import("../src/operations-rpc.mjs");
  const missionId = await executeRpc(
    { DB },
    { id: "manager-1", role: "manager", branch_id: "main" },
    "manager_create_shopping_mission",
    {
      p_courier_id: "courier-user",
      p_branch_id: "main",
      p_destination: "بازار تهران",
      p_description: "خرید اقلام فروشگاه",
      p_scheduled_at: "2026-12-20T08:00:00+03:30"
    }
  );
  assert.ok(missionId);
  const sync = updates.find(x => x.sql.includes("UPDATE drivers SET operational_status=CASE"));
  assert.ok(sync);
  assert.equal(sync.params.length, 7);
  assert.match(sync.sql, /shopping_missions/);
});
