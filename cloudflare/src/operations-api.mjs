const TABLE_COLUMNS = {
  profiles: ["id","full_name","phone","role","is_active","created_at"],
  drivers: ["id","user_id","full_name","phone","employee_code","notes","is_active","operational_status","home_branch_id","dispatch_rank","last_dispatch_at","created_at"],
  branches: ["id","code","name","address","latitude","longitude","phone","radius_m","maps_url","is_active","dispatch_enabled","created_at"],
  vehicles: ["id","driver_id","vehicle_type","plate_number","label","is_active"],
  shifts: ["id","courier_id","driver_id","vehicle_id","branch_id","started_at","ended_at","checkin_lat","checkin_lng","checkout_lat","checkout_lng","start_latitude","start_longitude","end_latitude","end_longitude","status"],
  customers: ["id","full_name","phone","address","lat","lng","notes","created_at"],
  orders: ["id","order_number","customer_id","package_count","delivery_notes","time_window_start","time_window_end","status","serving_branch_id","created_at"],
  assignments: ["id","driver_id","shift_id","vehicle_id","dispatch_branch_id","status","planned_start_lat","planned_start_lng","route_distance_m","route_eta_seconds","cargo_weight_kg","cargo_volume_l","cargo_notes","vehicle_change_requested","vehicle_change_note","accepted_at","started_at","returned_at","completed_at","created_at"],
  assignment_stops: ["id","assignment_id","order_id","stop_order","status","arrived_at","delivered_at","delivered_lat","delivered_lng","failure_reason","driver_note"],
  location_pings: ["id","client_ping_id","courier_id","driver_id","shift_id","assignment_id","branch_id","lat","lng","accuracy_m","speed_mps","heading_deg","recorded_at","received_at","created_at"],
  driver_route_rates: ["id","driver_id","route_code","amount_toman","valid_from","valid_until","created_by","created_at"],
  route_earnings: ["id","assignment_id","driver_id","route_code","rate_snapshot_toman","final_amount_toman","tip_toman","approved","adjustment_reason","entered_by","entered_at"],
  route_alerts: ["id","assignment_id","driver_id","alert_type","deviation_m","stopped_seconds","lat","lng","details","status","reviewer_id","reviewer_note","created_at","reviewed_at"],
  audit_events: ["id","actor_id","driver_id","assignment_id","event_type","event_data_json","lat","lng","occurred_at"],
  branch_manager_members: ["branch_id","user_id","is_active","assigned_at","assigned_by"],
  branch_support_requests: ["id","source_branch_id","target_branch_id","order_id","requested_driver_count","cargo_description","vehicle_type","status","review_note","review_reason_code","created_by","created_at","reviewed_by","reviewed_at"],
  branch_support_request_drivers: ["id","request_id","driver_id","status","invited_at","responded_at","response_reason"],
  daily_settlements: ["id","settlement_date","driver_id","assignment_count","stop_count","package_count","fare_total_toman","tip_total_toman","total_toman","manager_id","settled_at"],
  daily_settlement_summary: ["id","settlement_date","driver_id","assignment_count","stop_count","package_count","fare_total_toman","tip_total_toman","total_toman","manager_id","settled_at","shopping_mission_count","shopping_mission_total_toman"],
  daily_settlement_mission_items: ["id","settlement_id","mission_id","fare_toman","created_at"],
  daily_settlement_items: ["id","settlement_id","assignment_id","customer_names","package_count","fare_toman","tip_toman","vehicle_type"],
  shopping_missions: ["id","mission_code","branch_id","courier_id","created_by","destination","description","destination_latitude","destination_longitude","scheduled_at","fare_toman","status","fare_requested_at","fare_set_by","fare_set_at","accepted_at","started_at","completed_at","cancelled_at","created_at","updated_at"],
  shopping_mission_events: ["id","mission_id","actor_user_id","event_type","event_key","event_data_json","created_at"],
  ledger_entries: ["id","courier_id","entry_type","amount_toman","balance_delta_toman","source_type","source_id","description","actor_user_id","created_at"]
};

const READ_ONLY_TABLES = new Set(["profiles","assignment_progress","audit_events","ledger_entries","shopping_mission_events","daily_settlement_summary","daily_settlement_mission_items"]);
const WRITE_TABLES = new Set(["drivers","branches","vehicles","customers","orders","driver_route_rates","route_earnings","route_alerts","branch_manager_members"]);
const RELATIONS = {
  drivers: { branches: { table: "branches", local: "home_branch_id", foreign: "id", many: false } },
  branch_manager_members: { branches: { table: "branches", local: "branch_id", foreign: "id", many: false } },
  orders: { customers: { table: "customers", local: "customer_id", foreign: "id", many: false } },
  assignments: {
    drivers: { table: "drivers", local: "driver_id", foreign: "id", many: false },
    vehicles: { table: "vehicles", local: "vehicle_id", foreign: "id", many: false },
    assignment_stops: { table: "assignment_stops", local: "id", foreign: "assignment_id", many: true },
    route_earnings: { table: "route_earnings", local: "id", foreign: "assignment_id", many: false }
  },
  assignment_stops: { orders: { table: "orders", local: "order_id", foreign: "id", many: false } },
  route_alerts: { drivers: { table: "drivers", local: "driver_id", foreign: "id", many: false } },
  daily_settlements: { drivers: { table: "drivers", local: "driver_id", foreign: "id", many: false } },
  daily_settlement_summary: {
    drivers: { table: "drivers", local: "driver_id", foreign: "id", many: false },
    daily_settlement_mission_items: { table: "daily_settlement_mission_items", local: "id", foreign: "settlement_id", many: true }
  },
  daily_settlement_mission_items: { shopping_missions: { table: "shopping_missions", local: "mission_id", foreign: "id", many: false } },
  branch_support_request_drivers: { branch_support_requests: { table: "branch_support_requests", local: "request_id", foreign: "id", many: false } },
  branch_support_requests: { orders: { table: "orders", local: "order_id", foreign: "id", many: false } },
  shifts: { drivers: { table: "drivers", local: "driver_id", foreign: "id", many: false } },
  route_earnings: { assignments: { table: "assignments", local: "assignment_id", foreign: "id", many: false } },
  shopping_missions: { profiles: { table: "profiles", local: "courier_id", foreign: "id", many: false } },
  shopping_mission_events: { shopping_missions: { table: "shopping_missions", local: "mission_id", foreign: "id", many: false } }
};

const IDENTIFIER = /^[a-z_][a-z0-9_]*$/i;
const assertIdentifier = value => {
  if (!IDENTIFIER.test(value)) throw new Error("شناسه فیلد نامعتبر است.");
  return value;
};

function splitTopLevel(input) {
  const parts = [];
  let depth = 0, start = 0;
  for (let i = 0; i < input.length; i++) {
    if (input[i] === "(") depth++;
    else if (input[i] === ")") depth--;
    else if (input[i] === "," && depth === 0) {
      parts.push(input.slice(start, i).trim());
      start = i + 1;
    }
    if (depth < 0) throw new Error("ساختار select نامعتبر است.");
  }
  if (depth !== 0) throw new Error("ساختار select نامعتبر است.");
  const last = input.slice(start).trim();
  if (last) parts.push(last);
  return parts;
}

export function parseSelect(selection = "*") {
  const fields = [], relations = [];
  for (const token of splitTopLevel(String(selection || "*"))) {
    const open = token.indexOf("(");
    if (open < 0) {
      const field = token.trim();
      if (field !== "*") fields.push(assertIdentifier(field));
      else fields.push("*");
      continue;
    }
    if (!token.endsWith(")")) throw new Error("ساختار رابطه در select نامعتبر است.");
    const name = assertIdentifier(token.slice(0, open).trim());
    relations.push({ name, select: parseSelect(token.slice(open + 1, -1)) });
  }
  return { fields, relations };
}

function isGlobal(user) {
  return !!user && (user.role === "admin" || user.access_scope === "global");
}

export function canAccessTable(user, table, action = "select") {
  if (!user || !TABLE_COLUMNS[table]) return false;
  if (table === "users" || table === "sessions" || table === "login_attempts") return false;
  if (action === "select") {
    if (isGlobal(user)) return true;
    if (user.role === "manager") return true;
    return user.role === "courier" && [
      "profiles","drivers","branches","vehicles","shifts","customers","orders",
      "assignments","assignment_stops","location_pings","route_earnings",
      "route_alerts","daily_settlements","daily_settlement_items","daily_settlement_summary","daily_settlement_mission_items",
      "branch_support_requests","branch_support_request_drivers",
      "shopping_missions","shopping_mission_events","ledger_entries"
    ].includes(table);
  }
  if (!isGlobal(user) && user.role !== "manager") return false;
  if (!isGlobal(user) && table === "branches" && action === "insert") return false;
  if (!isGlobal(user) && table === "branch_manager_members") return false;
  return WRITE_TABLES.has(table) && !READ_ONLY_TABLES.has(table);
}

function scopeFor(table, user) {
  if (isGlobal(user)) return { sql: "", params: [] };
  if (user.role === "manager") {
    const branch = user.branch_id;
    if (!branch) return { sql: "0=1", params: [] };
    const scopes = {
      profiles: ["id IN (SELECT user_id FROM drivers WHERE home_branch_id=?) OR id IN (SELECT d.user_id FROM drivers d JOIN branch_support_request_drivers i ON i.driver_id=d.id JOIN branch_support_requests r ON r.id=i.request_id WHERE r.source_branch_id=? AND i.status IN ('accepted','assigned')) OR id IN (SELECT user_id FROM branch_manager_members WHERE branch_id=? AND is_active=1) OR id=?", [branch,branch,branch,user.id]],
      drivers: ["home_branch_id=? OR id IN (SELECT i.driver_id FROM branch_support_request_drivers i JOIN branch_support_requests r ON r.id=i.request_id WHERE r.source_branch_id=? AND i.status IN ('accepted','assigned'))", [branch,branch]],
      branches: ["id=? OR id IN (SELECT CASE WHEN source_branch_id=? THEN target_branch_id ELSE source_branch_id END FROM branch_support_requests WHERE source_branch_id=? OR target_branch_id=?)", [branch,branch,branch,branch]],
      vehicles: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?) OR driver_id IN (SELECT i.driver_id FROM branch_support_request_drivers i JOIN branch_support_requests r ON r.id=i.request_id WHERE r.source_branch_id=? AND i.status IN ('accepted','assigned'))", [branch,branch]],
      shifts: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?) OR driver_id IN (SELECT i.driver_id FROM branch_support_request_drivers i JOIN branch_support_requests r ON r.id=i.request_id WHERE r.source_branch_id=? AND i.status IN ('accepted','assigned'))", [branch,branch]],
      customers: ["id IN (SELECT o.customer_id FROM orders o WHERE o.serving_branch_id=? OR o.id IN (SELECT order_id FROM branch_support_requests WHERE target_branch_id=?))", [branch,branch]],
      orders: ["serving_branch_id=? OR id IN (SELECT order_id FROM branch_support_requests WHERE target_branch_id=?)", [branch,branch]],
      assignments: ["dispatch_branch_id=?", [branch]],
      assignment_stops: ["assignment_id IN (SELECT id FROM assignments WHERE dispatch_branch_id=?)", [branch]],
      location_pings: ["branch_id=? OR driver_id IN (SELECT i.driver_id FROM branch_support_request_drivers i JOIN branch_support_requests r ON r.id=i.request_id WHERE r.source_branch_id=? AND i.status IN ('accepted','assigned')) OR assignment_id IN (SELECT id FROM assignments WHERE dispatch_branch_id=?)", [branch,branch,branch]],
      driver_route_rates: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?)", [branch]],
      route_earnings: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?) OR assignment_id IN (SELECT id FROM assignments WHERE dispatch_branch_id=?)", [branch,branch]],
      route_alerts: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?) OR assignment_id IN (SELECT id FROM assignments WHERE dispatch_branch_id=?)", [branch,branch]],
      audit_events: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?) OR assignment_id IN (SELECT id FROM assignments WHERE dispatch_branch_id=?)", [branch,branch]],
      branch_manager_members: ["branch_id=?", [branch]],
      branch_support_requests: ["source_branch_id=? OR target_branch_id=?", [branch,branch]],
      branch_support_request_drivers: ["request_id IN (SELECT id FROM branch_support_requests WHERE source_branch_id=? OR target_branch_id=?)", [branch,branch]],
      daily_settlements: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?) OR id IN (SELECT dsi.settlement_id FROM daily_settlement_items dsi JOIN assignments a ON a.id=dsi.assignment_id WHERE a.dispatch_branch_id=?) OR id IN (SELECT dsi.settlement_id FROM daily_settlement_mission_items dsi JOIN shopping_missions m ON m.id=dsi.mission_id WHERE m.branch_id=?)", [branch,branch,branch]],
    daily_settlement_summary: ["driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?) OR id IN (SELECT dsi.settlement_id FROM daily_settlement_items dsi JOIN assignments a ON a.id=dsi.assignment_id WHERE a.dispatch_branch_id=?) OR id IN (SELECT dsi.settlement_id FROM daily_settlement_mission_items dsi JOIN shopping_missions m ON m.id=dsi.mission_id WHERE m.branch_id=?)", [branch,branch,branch]],
    daily_settlement_mission_items: ["settlement_id IN (SELECT id FROM daily_settlements WHERE driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?)) OR mission_id IN (SELECT id FROM shopping_missions WHERE branch_id=?)", [branch,branch]],
      daily_settlement_items: ["settlement_id IN (SELECT id FROM daily_settlements WHERE driver_id IN (SELECT id FROM drivers WHERE home_branch_id=?)) OR assignment_id IN (SELECT id FROM assignments WHERE dispatch_branch_id=?)", [branch,branch]],
      shopping_missions: ["branch_id=?", [branch]],
      shopping_mission_events: ["mission_id IN (SELECT id FROM shopping_missions WHERE branch_id=?)", [branch]],
      ledger_entries: ["courier_id IN (SELECT user_id FROM drivers WHERE home_branch_id=?) OR source_id IN (SELECT id FROM shopping_missions WHERE branch_id=?)", [branch,branch]]
    };
    const item = scopes[table];
    return item ? { sql: item[0], params: item[1] } : { sql: "0=1", params: [] };
  }
  if (user.role === "courier") {
    const driver = user.driver_id || "";
    const scopes = {
      profiles: ["id=?", [user.id]],
      drivers: ["user_id=?", [user.id]],
      branches: ["id IN (SELECT home_branch_id FROM drivers WHERE user_id=?) OR id IN (SELECT branch_id FROM shifts WHERE courier_id=? AND status='active')", [user.id,user.id]],
      vehicles: ["driver_id=?", [driver]],
      shifts: ["courier_id=?", [user.id]],
      customers: ["id IN (SELECT o.customer_id FROM orders o JOIN assignment_stops st ON st.order_id=o.id JOIN assignments a ON a.id=st.assignment_id WHERE a.driver_id=?)", [driver]],
      orders: ["id IN (SELECT st.order_id FROM assignment_stops st JOIN assignments a ON a.id=st.assignment_id WHERE a.driver_id=?)", [driver]],
      assignments: ["driver_id=?", [driver]],
      assignment_stops: ["assignment_id IN (SELECT id FROM assignments WHERE driver_id=?)", [driver]],
      location_pings: ["driver_id=? OR courier_id=?", [driver,user.id]],
      route_earnings: ["driver_id=?", [driver]],
      route_alerts: ["driver_id=?", [driver]],
      audit_events: ["driver_id=?", [driver]],
      branch_support_requests: ["id IN (SELECT request_id FROM branch_support_request_drivers WHERE driver_id=?)", [driver]],
      branch_support_request_drivers: ["driver_id=?", [driver]],
      daily_settlements: ["driver_id=?", [driver]],
      daily_settlement_summary: ["driver_id=?", [driver]],
      daily_settlement_mission_items: ["settlement_id IN (SELECT id FROM daily_settlements WHERE driver_id=?)", [driver]],
      daily_settlement_items: ["settlement_id IN (SELECT id FROM daily_settlements WHERE driver_id=?)", [driver]],
      shopping_missions: ["courier_id=?", [user.id]],
      shopping_mission_events: ["mission_id IN (SELECT id FROM shopping_missions WHERE courier_id=?)", [user.id]],
      ledger_entries: ["courier_id=?", [user.id]]
    };
    const item = scopes[table];
    return item ? { sql: item[0], params: item[1] } : { sql: "0=1", params: [] };
  }
  return { sql: "0=1", params: [] };
}

export function buildSelectQuery({ table, select = "*", filters = [], order = [], limit = 100, user }) {
  if (!canAccessTable(user, table, "select")) throw new Error("دسترسی خواندن این داده مجاز نیست.");
  const allowed = TABLE_COLUMNS[table];
  const parsed = parseSelect(select);
  const fields = parsed.fields.length ? parsed.fields : ["*"];
  for (const field of fields) if (field !== "*" && !allowed.includes(field)) throw new Error("فیلد انتخاب‌شده مجاز نیست: " + field);
  const where = [], params = [];
  const scope = scopeFor(table,user);
  if (scope.sql) { where.push("(" + scope.sql + ")"); params.push(...scope.params); }
  const ops = { eq: "=", neq: "!=", gt: ">", gte: ">=", lt: "<", lte: "<=" };
  for (const filter of filters) {
    const column = assertIdentifier(filter.column);
    if (!allowed.includes(column)) throw new Error("فیلتر روی این فیلد مجاز نیست.");
    if (filter.op === "is") {
      if (filter.value !== null && typeof filter.value !== "boolean") throw new Error("فیلتر is نامعتبر است.");
      where.push(column + (filter.value === null ? " IS NULL" : filter.value ? " IS 1" : " IS 0"));
    } else if (filter.op === "in") {
      if (!Array.isArray(filter.value) || filter.value.length > 100) throw new Error("فهرست فیلتر نامعتبر است.");
      if (!filter.value.length) where.push("0=1");
      else { where.push(column + " IN (" + filter.value.map(() => "?").join(",") + ")"); params.push(...filter.value); }
    } else if (ops[filter.op]) {
      if (filter.value === null && filter.op === "eq") where.push(column + " IS NULL");
      else { where.push(column + " " + ops[filter.op] + " ?"); params.push(filter.value); }
    } else throw new Error("نوع فیلتر پشتیبانی نمی‌شود.");
  }
  const sort = order.map(item => {
    const column = assertIdentifier(item.column);
    if (!allowed.includes(column)) throw new Error("مرتب‌سازی روی این فیلد مجاز نیست.");
    return column + (item.ascending === false ? " DESC" : " ASC");
  });
  const safeLimit = Math.max(1, Math.min(Number.isInteger(limit) ? limit : 100, 1000));
  const sql = "SELECT " + fields.join(",") + " FROM " + table +
    (where.length ? " WHERE " + where.join(" AND ") : "") +
    (sort.length ? " ORDER BY " + sort.join(",") : "") +
    " LIMIT " + safeLimit;
  return { sql, params, parsed };
}

export function buildMutationQuery({ table, action, values, filters = [], user }) {
  if (!canAccessTable(user, table, action)) throw new Error("دسترسی تغییر این داده مجاز نیست.");
  const allowed = TABLE_COLUMNS[table];
  const entries = Object.entries(values || {}).filter(([key]) => key !== "id");
  if (!entries.length || entries.some(([key]) => !allowed.includes(key))) throw new Error("فیلدهای تغییر نامعتبر هستند.");
  const params = entries.map(([,value]) => value);
  if (action === "insert") {
    const id = values.id || crypto.randomUUID();
    const columns = ["id", ...entries.map(([key]) => key)];
    return { sql: "INSERT INTO " + table + " (" + columns.join(",") + ") VALUES (" + columns.map(() => "?").join(",") + ") RETURNING *", params: [id,...params] };
  }
  if (action === "update") {
    const where = [], whereParams = [];
    for (const filter of filters) {
      const column = assertIdentifier(filter.column);
      if (!allowed.includes(column) || filter.op !== "eq") throw new Error("شرط تغییر نامعتبر است.");
      where.push(column + "=?"); whereParams.push(filter.value);
    }
    if (!where.length) throw new Error("به‌روزرسانی بدون شرط مجاز نیست.");
    const scope = scopeFor(table,user);
    if (scope.sql) { where.push("(" + scope.sql + ")"); whereParams.push(...scope.params); }
    return { sql: "UPDATE " + table + " SET " + entries.map(([key]) => key + "=?").join(",") + " WHERE " + where.join(" AND ") + " RETURNING *", params: [...params,...whereParams] };
  }
  if (action === "upsert" && table === "route_earnings") {
    const columns = ["id",...entries.map(([key])=>key)];
    const update = entries.filter(([key])=>key !== "assignment_id").map(([key])=>key+"=excluded."+key);
    return { sql: "INSERT INTO route_earnings ("+columns.join(",")+") VALUES ("+columns.map(()=>"?").join(",")+") ON CONFLICT(assignment_id) DO UPDATE SET "+update.join(",")+" RETURNING *", params: [values.id || crypto.randomUUID(),...params] };
  }
  if (action === "upsert" && table === "branch_manager_members") {
    const keys = ["branch_id","user_id"];
    if (!keys.every(key => values[key])) throw new Error("شعبه و مدیر الزامی است.");
    const columns = Object.keys(values);
    const updates = columns.filter(key => !keys.includes(key)).map(key => key+"=excluded."+key);
    return { sql: "INSERT INTO branch_manager_members ("+columns.join(",")+") VALUES ("+columns.map(()=>"?").join(",")+") ON CONFLICT(branch_id,user_id) DO UPDATE SET "+updates.join(",")+" RETURNING *", params: columns.map(key=>values[key]) };
  }
  throw new Error("نوع عملیات نوشتن پشتیبانی نمی‌شود.");
}


async function fetchRows(db, table, select, filters, user, order = [], limit = 100) {
  const built = buildSelectQuery({ table, select, filters, order, limit, user });
  const result = await db.prepare(built.sql).bind(...built.params).all();
  const booleanColumns = new Set(["is_active","dispatch_enabled","approved","vehicle_change_requested"]);
  const rows = (result.results || []).map(source => {
    const row = { ...source };
    for (const column of booleanColumns) if (column in row && row[column] !== null) row[column] = row[column] === 1;
    return row;
  });
  return { rows, parsed: built.parsed };
}

async function hydrateRows(db, table, rows, parsed, user, depth = 0) {
  if (!rows.length || !parsed.relations.length || depth > 4) return rows;
  for (const relation of parsed.relations) {
    const config = RELATIONS[table]?.[relation.name];
    if (!config) throw new Error("رابطه درخواستی تعریف نشده است: " + table + "." + relation.name);
    const childTable = config.table;
    const childColumns = TABLE_COLUMNS[childTable];
    if (!childColumns) throw new Error("جدول رابطه معتبر نیست.");
    const requested = relation.select.fields.length ? relation.select.fields : ["*"];
    for (const field of requested) if (field !== "*" && !childColumns.includes(field)) throw new Error("فیلد رابطه مجاز نیست: " + field);
    const parentValues = [...new Set(rows.map(row => row[config.local]).filter(value => value != null))];
    if (!parentValues.length) {
      for (const row of rows) row[relation.name] = config.many ? [] : null;
      continue;
    }
    const filters = [{ column: config.foreign, op: "in", value: parentValues }];
    const childResult = await fetchRows(db, childTable, requested.join(","), filters, user, [], 1000);
    const children = await hydrateRows(db, childTable, childResult.rows, relation.select, user, depth + 1);
    const grouped = new Map();
    for (const child of children) {
      const key = child[config.foreign];
      if (!grouped.has(key)) grouped.set(key, []);
      grouped.get(key).push(child);
    }
    for (const row of rows) {
      const matches = grouped.get(row[config.local]) || [];
      row[relation.name] = config.many ? matches : (matches[0] || null);
    }
  }
  return rows;
}

export async function validateWriteScope(db, table, action, values, user, filters = []) {
  if (isGlobal(user)) return;
  if (user.role !== "manager" || !user.branch_id) throw new Error("فقط مدیر مجاز به تغییر این داده است.");
  const branch = user.branch_id;
  if (table === "drivers" && ((action === "insert" && values.home_branch_id !== branch) || (values.home_branch_id && values.home_branch_id !== branch))) throw new Error("مدیر شعبه فقط می‌تواند پیک شعبه خود را مدیریت کند.");
  if (table === "branches" && action === "insert") throw new Error("ایجاد شعبه فقط در اختیار مدیر کل است.");
  if (table === "branch_manager_members") throw new Error("مدیریت مسئولان شعب فقط در اختیار مدیر کل است.");
  if (table === "orders" && values.serving_branch_id && values.serving_branch_id !== branch) throw new Error("سفارش خارج از شعبه مجاز است.");
  if (table === "branches" && values.id && values.id !== branch) throw new Error("مدیر شعبه فقط به تنظیمات شعبه خود دسترسی دارد.");
  if (table === "drivers" && ["user_id","operational_status","last_dispatch_at","created_at"].some(key => Object.prototype.hasOwnProperty.call(values,key))) throw new Error("اتصال حساب و وضعیت عملیاتی پیک فقط از مسیرهای مجاز سامانه تغییر می‌کند.");
  if (table === "drivers" && action === "update" && [false,0,"false","0"].includes(values.is_active)) {
    const idFilter = filters.find(filter => filter.column === "id" && filter.op === "eq");
    if (!idFilter) throw new Error("برای غیرفعال‌سازی پیک باید شناسه دقیق پرونده مشخص باشد.");
    const driverId = String(idFilter.value);
    const activeShift = await db.prepare("SELECT id FROM shifts WHERE driver_id=? AND status='active' LIMIT 1").bind(driverId).first();
    const activeAssignment = await db.prepare("SELECT id FROM assignments WHERE driver_id=? AND status IN ('offered','accepted','in_progress','returning') LIMIT 1").bind(driverId).first();
    const activeMission = await db.prepare("SELECT id FROM shopping_missions WHERE courier_id=(SELECT user_id FROM drivers WHERE id=?) AND status IN ('offered','accepted','in_progress') LIMIT 1").bind(driverId).first();
    if (activeShift || activeAssignment || activeMission) throw new Error("پیک دارای شیفت یا مأموریت فعال است و فعلاً نمی‌توان حساب او را غیرفعال کرد.");
  }
  if (values.driver_id) {
    const driver = await db.prepare("SELECT home_branch_id FROM drivers WHERE id=?").bind(values.driver_id).first();
    const support = await db.prepare("SELECT 1 AS ok FROM branch_support_request_drivers i JOIN branch_support_requests r ON r.id=i.request_id WHERE i.driver_id=? AND i.status IN ('accepted','assigned') AND (r.source_branch_id=? OR r.target_branch_id=?) LIMIT 1").bind(values.driver_id,branch,branch).first();
    if ((!driver || driver.home_branch_id !== branch) && !support) throw new Error("پیک خارج از محدوده دسترسی این مدیر است.");
  }
  if (table === "route_earnings" && values.assignment_id) {
    const assignment = await db.prepare("SELECT dispatch_branch_id FROM assignments WHERE id=?").bind(values.assignment_id).first();
    if (!assignment || assignment.dispatch_branch_id !== branch) throw new Error("تسویه مأموریت خارج از شعبه مجاز است.");
  }
}
export async function handleDataApi(request, env, user, path) {
  try {
    const body = await request.json();
    if (path === "/db/query") {
      const table = String(body.table || "");
      const selection = String(body.select || "*");
      const filters = Array.isArray(body.filters) ? body.filters : [];
      const order = Array.isArray(body.order) ? body.order : [];
      const result = await fetchRows(env.DB, table, selection, filters, user, order, body.limit ?? 100);
      const data = await hydrateRows(env.DB, table, result.rows, result.parsed, user);
      if (body.single === true) {
        if (data.length > 1) return Response.json({ data: null, error: { message: "بیش از یک رکورد بازگشت داده شد." } }, { status: 409 });
        if (data.length === 0 && body.maybe_single !== true) return Response.json({ data: null, error: { message: "رکورد موردنظر پیدا نشد." } }, { status: 404 });
        return Response.json({ data: data[0] || null, error: null });
      }
      return Response.json({ data, error: null });
    }
    if (path === "/db/mutate") {
      const table = String(body.table || "");
      const action = String(body.action || "");
      await validateWriteScope(env.DB, table, action, body.values || {}, user, body.filters || []);
      const built = buildMutationQuery({ table, action, values: body.values, filters: body.filters || [], user });
      const result = await env.DB.prepare(built.sql).bind(...built.params).all();
      return Response.json({ data: result.results?.[0] || null, error: null });
    }
    return Response.json({ data: null, error: { message: "مسیر داده پیدا نشد." } }, { status: 404 });
  } catch (error) {
    const message = String(error?.message || "خطای داخلی سرویس.");
    const status = /دسترسی|مجاز نیست|مجاز نمی|فقط مدیر/.test(message) ? 403 : 400;
    return Response.json({ data: null, error: { message } }, { status });
  }
}
