import test from "node:test";
import assert from "node:assert/strict";
import { parseSelect, canAccessTable, buildSelectQuery, validateWriteScope } from "../src/operations-api.mjs";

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
  assert.equal((result.sql.match(/\?/g) || []).length, result.params.length);
  assert.deepEqual(result.params, ["main", "main", "main", "main"]);
});


test("all branch-manager scoped table queries have matching SQL bindings", () => {
  const tables = [
    "profiles", "drivers", "branches", "vehicles", "shifts", "customers", "orders",
    "assignments", "assignment_stops", "location_pings", "driver_route_rates",
    "route_earnings", "route_alerts", "audit_events", "branch_manager_members",
    "branch_support_requests", "branch_support_request_drivers", "daily_settlements",
    "daily_settlement_summary", "daily_settlement_mission_items", "daily_settlement_items",
    "shopping_missions", "shopping_mission_events", "ledger_entries"
  ];
  const user = { id: "manager-1", role: "manager", branch_id: "main" };
  for (const table of tables) {
    const query = buildSelectQuery({ table, select: "*", user });
    assert.equal((query.sql.match(/\?/g) || []).length, query.params.length, table);
  }
});


test("branch managers cannot create branches or change manager memberships", () => {
  const manager = { id: "manager-1", role: "manager", branch_id: "main" };
  const admin = { id: "admin-1", role: "admin", access_scope: "global" };
  assert.equal(canAccessTable(manager, "branches", "update"), true);
  assert.equal(canAccessTable(manager, "branches", "insert"), false);
  assert.equal(canAccessTable(manager, "branch_manager_members", "insert"), false);
  assert.equal(canAccessTable(manager, "branch_manager_members", "upsert"), false);
  assert.equal(canAccessTable(admin, "branch_manager_members", "upsert"), true);
});


test("branch managers cannot relink courier accounts or overwrite operational status", async () => {
  const manager = { id: "manager-1", role: "manager", branch_id: "main" };
  await assert.rejects(() => validateWriteScope({}, "drivers", "update", { user_id: "other-user" }, manager), /اتصال حساب/);
  await assert.rejects(() => validateWriteScope({}, "drivers", "update", { operational_status: "available" }, manager), /اتصال حساب/);
});

test("a courier with active work cannot be deactivated by a branch manager", async () => {
  const manager = { id: "manager-1", role: "manager", branch_id: "main" };
  const db = {
    prepare(sql) {
      return {
        bind() { return this; },
        async first() {
          if (sql.includes("FROM shifts")) return { id: "shift-1" };
          return null;
        }
      };
    }
  };
  await assert.rejects(
    () => validateWriteScope(db, "drivers", "update", { is_active: false }, manager, [{ column: "id", op: "eq", value: "driver-1" }]),
    /شیفت یا مأموریت فعال/
  );
});
