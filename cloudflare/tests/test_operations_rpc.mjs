import test from "node:test";
import assert from "node:assert/strict";
import { isValidSettlementDate } from "../src/operations-rpc.mjs";

test("settlement date accepts valid ISO calendar dates", () => {
  assert.equal(isValidSettlementDate("2026-12-19"), true);
  assert.equal(isValidSettlementDate("2024-02-29"), true);
});

test("settlement date rejects malformed and impossible calendar dates", () => {
  assert.equal(isValidSettlementDate("19-12-2026"), false);
  assert.equal(isValidSettlementDate("2026-02-30"), false);
  assert.equal(isValidSettlementDate("2026/12/19"), false);
});
