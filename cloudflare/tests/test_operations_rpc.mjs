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
