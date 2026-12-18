const TOKEN_KEY = "peyk_access_token";
const USER_KEY = "peyk_session_user";

async function requestJson(baseUrl, path, { method = "GET", token, body, extraHeaders = {} } = {}) {
  const headers = { Accept: "application/json" };
  if (token) headers.Authorization = "Bearer " + token;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  Object.assign(headers, extraHeaders);
  const response = await fetch(baseUrl + path, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
    cache: "no-store"
  });
  let payload;
  try { payload = await response.json(); } catch { payload = {}; }
  if (!response.ok) {
    const message = payload?.error?.message || payload?.error || payload?.message || "ارتباط با سرور برقرار نشد.";
    return { data: null, error: { message: String(message), status: response.status } };
  }
  return { data: payload, error: null };
}

class QueryBuilder {
  constructor(client, table) {
    this.client = client;
    this.table = table;
    this.selection = "*";
    this.filters = [];
    this.sort = [];
    this.maxRows = 100;
    this.action = "select";
    this.values = null;
    this.singleMode = false;
    this.maybeMode = false;
  }
  select(columns = "*") { this.selection = columns || "*"; return this; }
  eq(column, value) { this.filters.push({ column, op: "eq", value }); return this; }
  neq(column, value) { this.filters.push({ column, op: "neq", value }); return this; }
  gt(column, value) { this.filters.push({ column, op: "gt", value }); return this; }
  gte(column, value) { this.filters.push({ column, op: "gte", value }); return this; }
  lt(column, value) { this.filters.push({ column, op: "lt", value }); return this; }
  lte(column, value) { this.filters.push({ column, op: "lte", value }); return this; }
  in(column, value) { this.filters.push({ column, op: "in", value }); return this; }
  inFilter(column, value) { return this.in(column, value); }
  is(column, value) { this.filters.push({ column, op: "is", value }); return this; }
  order(column, options = {}) { this.sort.push({ column, ascending: options.ascending !== false }); return this; }
  limit(value) { this.maxRows = value; return this; }
  maybeSingle() { this.singleMode = true; this.maybeMode = true; return this.execute(); }
  single() { this.singleMode = true; return this.execute(); }
  insert(values) { this.action = "insert"; this.values = values; return this; }
  update(values) { this.action = "update"; this.values = values; return this; }
  upsert(values, options = {}) { this.action = "upsert"; this.values = values; this.options = options; return this; }
  async execute() {
    const token = this.client.token();
    if (!token) return { data: null, error: { message: "نشست معتبر نیست." } };
    const isSelect = this.action === "select";
    const path = isSelect ? "/db/query" : "/db/mutate";
    const body = isSelect
      ? { table: this.table, select: this.selection, filters: this.filters, order: this.sort, limit: this.maxRows, single: this.singleMode, maybe_single: this.maybeMode }
      : { table: this.table, action: this.action, values: this.values, filters: this.filters, on_conflict: this.options?.onConflict };
    const result = await requestJson(this.client.baseUrl, path, { method: "POST", token, body });
    if (result.error) return result;
    return { data: result.data?.data ?? null, error: result.data?.error ?? null };
  }
  then(resolve, reject) { return this.execute().then(resolve, reject); }
}

class Channel {
  constructor(client) { this.client = client; this.handlers = []; this.timer = null; }
  on(event, filter, callback) {
    this.handlers.push({ event, filter: filter || {}, callback });
    return this;
  }
  subscribe(callback) {
    const notify = () => {
      for (const handler of this.handlers) {
        try {
          handler.callback({
            eventType: "POLL",
            new: null,
            old: null,
            table: handler.filter.table || null
          });
        } catch { /* a refresh callback must not stop other subscriptions */ }
      }
    };
    this.timer = window.setInterval(notify, 15000);
    if (typeof callback === "function") callback("SUBSCRIBED");
    return this;
  }
  unsubscribe() { if (this.timer) window.clearInterval(this.timer); this.timer = null; }
}

export function createCloudflareClient(baseUrl) {
  const client = {
    baseUrl: String(baseUrl || "").replace(/\/+$/, ""),
    token() { return localStorage.getItem(TOKEN_KEY) || ""; },
    from(table) { return new QueryBuilder(this, table); },
    channel() { return new Channel(this); },
    async rpc(name, params = {}) {
      const result = await requestJson(this.baseUrl, "/rpc", {
        method: "POST", token: this.token(), body: { name, params }
      });
      if (result.error) return result;
      return { data: result.data?.data ?? null, error: result.data?.error ?? null };
    },
    auth: {
      async getBootstrapStatus() {
        return requestJson(client.baseUrl, "/auth/bootstrap-status");
      },
      async bootstrapManager({ secret, username, phone, display_name, password } = {}) {
        return requestJson(client.baseUrl, "/auth/bootstrap", {
          method: "POST",
          body: { username, phone, display_name, password },
          extraHeaders: { "X-Bootstrap-Secret": secret || "" }
        });
      },
      async signInWithPassword(credentials = {}) {
        const username = credentials.username || credentials.phone || credentials.email || "";
        const result = await requestJson(client.baseUrl, "/auth/login", {
          method: "POST", body: { username, password: credentials.password || "" }
        });
        if (result.error) return result;
        const payload = result.data;
        if (!payload?.access_token) return { data: null, error: { message: "پاسخ ورود از سرور معتبر نیست." } };
        localStorage.setItem(TOKEN_KEY, payload.access_token);
        localStorage.setItem(USER_KEY, JSON.stringify(payload.user || {}));
        return { data: { user: payload.user, session: { access_token: payload.access_token, expires_at: payload.expires_at } }, error: null };
      },
      async getSession() {
        const token = client.token();
        return { data: { session: token ? { access_token: token } : null }, error: null };
      },
      async getUser() {
        if (!client.token()) return { data: { user: null }, error: null };
        const result = await requestJson(client.baseUrl, "/auth/me", { token: client.token() });
        return result.error ? { data: { user: null }, error: result.error } : { data: { user: result.data?.user || null }, error: null };
      },
      async signOut() {
        if (client.token()) await requestJson(client.baseUrl, "/auth/logout", { method: "POST", token: client.token(), body: {} });
        localStorage.removeItem(TOKEN_KEY);
        localStorage.removeItem(USER_KEY);
        return { error: null };
      }
    }
  };
  return client;
}
