import test from "node:test";
import assert from "node:assert/strict";
import { parseSelect, canAccessTable, buildSelectQuery } from "../src/operations-api.mjs";

test("parses nested relation selections without losing nested fields", () => {
  assert.deepEqual(parseSelect("id,status,assignment_stops(id,orders(order_number,customers(full_name)))"), {
    fields: ["id", "status"],
    relations: [{
      name: "assignment_stops",
      select: {
        fields: ["id"],
        relations: [{
          name: "orders",
          select: {
            fields: ["order_number"],
            relations: [{ name: "customers", select: { fields: ["full_name"], relations: [] } }]
          }
        }]
      }
    }]
  });
});

test("courier reads are limited to owned operational tables", () => {
  const courier = { id: "u1", role: "courier", driver_id: "d1", branch_id: "b1" };
  assert.equal(canAccessTable(courier, "assignments", "select"), true);
  assert.equal(canAccessTable(courier, "drivers", "select"), true);
  assert.equal(canAccessTable(courier, "users", "select"), false);
  assert.equal(canAccessTable(courier, "orders", "insert"), false);
});

test("global admin can read and write manager tables", () => {
  const admin = { id: "u0", role: "admin", access_scope: "global" };
  assert.equal(canAccessTable(admin, "drivers", "select"), true);
  assert.equal(canAccessTable(admin, "orders", "insert"), true);
  assert.equal(canAccessTable(admin, "ledger_entries", "update"), false);
});

test("select query binds user input and adds courier ownership scope", () => {
  const result = buildSelectQuery({
    table: "assignments",
    select: "id,status",
    filters: [{ column: "status", op: "eq", value: "offered" }],
    order: [{ column: "created_at", ascending: false }],
    limit: 25,
    user: { id: "u1", role: "courier", driver_id: "d1", branch_id: "b1" }
  });
  assert.match(result.sql, /driver_id\s*=\s*\?/);
  assert.match(result.sql, /status\s*=\s*\?/);
  assert.deepEqual(result.params, ["d1", "offered"]);
  assert.match(result.sql, /ORDER BY created_at DESC LIMIT 25$/);
});

test("unknown tables, columns and operators are rejected", () => {
  assert.throws(() => buildSelectQuery({ table: "users", select: "*", filters: [], order: [], limit: 10, user: { role: "admin", access_scope: "global" } }));
  assert.throws(() => buildSelectQuery({ table: "drivers", select: "password_hash", filters: [], order: [], limit: 10, user: { role: "admin", access_scope: "global" } }));
  assert.throws(() => buildSelectQuery({ table: "drivers", select: "id", filters: [{ column: "id", op: "raw", value: "1=1" }], order: [], limit: 10, user: { role: "admin", access_scope: "global" } }));
});


test("branch manager scoped queries bind exactly the required branch parameters", () => {
  const result = buildSelectQuery({
    table: "branches",
    select: "id,name",
    user: { id: "manager-1", role: "manager", branch_id: "main" }
  });
  assert.equal((result.sql.match(/\\?/g) || []).length, result.params.length);
  assert.deepEqual(result.params, ["main", "main", "main", "main"]);
});
