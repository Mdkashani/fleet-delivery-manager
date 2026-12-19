import { handleDataApi } from "./operations-api.mjs";
import { handleRpc } from "./operations-rpc.mjs";
import { validateLocationPing, canSubmitLocation, canReadLocations } from "./location-pings.mjs";
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Bootstrap-Secret",
  "Access-Control-Max-Age": "86400"
};
const enc = new TextEncoder();
const json = (data, status = 200) => new Response(JSON.stringify(data), {
  status, headers: { ...cors, "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" }
});
const withCors = response => {
  const headers = new Headers(response.headers);
  for (const [key,value] of Object.entries(cors)) headers.set(key,value);
  headers.set("Cache-Control","no-store");
  return new Response(response.body,{status:response.status,headers});
};
const hex = (bytes) => [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, "0")).join("");
const b64 = (bytes) => btoa(String.fromCharCode(...new Uint8Array(bytes)));
const fromB64 = (value) => Uint8Array.from(atob(value), (c) => c.charCodeAt(0));
const randomToken = () => {
  const bytes = crypto.getRandomValues(new Uint8Array(32));
  return b64(bytes).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
};
async function sha256(value) { return hex(await crypto.subtle.digest("SHA-256", enc.encode(value))); }
async function hashPassword(password) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const key = await crypto.subtle.importKey("raw", enc.encode(password), "PBKDF2", false, ["deriveBits"]);
  const bits = await crypto.subtle.deriveBits({
    name: "PBKDF2", salt, iterations: 210000, hash: "SHA-256"
  }, key, 256);
  return { password_hash: b64(bits), password_salt: b64(salt), password_iterations: 210000 };
}
async function verifyPassword(password, user) {
  try {
    const key = await crypto.subtle.importKey("raw", enc.encode(password), "PBKDF2", false, ["deriveBits"]);
    const bits = await crypto.subtle.deriveBits({
      name: "PBKDF2", salt: fromB64(user.password_salt),
      iterations: user.password_iterations, hash: "SHA-256"
    }, key, 256);
    const actual = new Uint8Array(bits), expected = fromB64(user.password_hash);
    if (actual.length !== expected.length) return false;
    let diff = 0;
    for (let i = 0; i < actual.length; i++) diff |= actual[i] ^ expected[i];
    return diff === 0;
  } catch { return false; }
}
function bearer(request) {
  const value = request.headers.get("Authorization") || "";
  return value.startsWith("Bearer ") ? value.slice(7).trim() : "";
}
export function normalizeLoginCandidates(username){
 const original=String(username||"").trim();
 const ascii=original
  .replace(/[۰-۹]/g,d=>String(d.charCodeAt(0)-1776))
  .replace(/[٠-٩]/g,d=>String(d.charCodeAt(0)-1632));
 const digits=ascii.replace(/\D/g,"");
 let local="";
 if(digits.startsWith("0098"))local="0"+digits.slice(4);
 else if(digits.startsWith("98"))local="0"+digits.slice(2);
 else if(digits.startsWith("0"))local=digits;
 else if(/^9\d{9}$/.test(digits))local="0"+digits;
 if(!/^09\d{9}$/.test(local))local="";
 const international=local?"+98"+local.slice(1):"";
 return [...new Set([original,ascii,local,international].filter(Boolean))];
}
async function currentUser(request, env) {
  const token = bearer(request);
  if (!token) return null;
  const tokenHash = await sha256(token);
  return await env.DB.prepare(
    "SELECT u.id,u.username,u.display_name,u.phone,u.role,u.access_scope,u.branch_id,b.name AS branch_name,d.id AS driver_id,d.home_branch_id,s.id AS session_id FROM sessions s JOIN users u ON u.id=s.user_id LEFT JOIN branches b ON b.id=u.branch_id LEFT JOIN drivers d ON d.user_id=u.id AND d.is_active=1 WHERE s.token_hash=? AND s.revoked_at IS NULL AND s.expires_at>? AND u.is_active=1 LIMIT 1"
  ).bind(tokenHash, new Date().toISOString()).first();
}
export default {
  async fetch(request, env) {
    if (request.method === "OPTIONS") return new Response(null, {status:204, headers:cors});
    const path = new URL(request.url).pathname.replace(/\/+$/, "") || "/";
    try {
      if (path === "/health" && request.method === "GET") {
        const row = await env.DB.prepare("SELECT 1 AS ok").first();
        return json({ok:row?.ok === 1, service:"peyk-api-staging", database:"connected", timestamp:new Date().toISOString()}, row?.ok === 1 ? 200 : 503);
      }
      if (path === "/auth/bootstrap-status" && request.method === "GET") {
        const existing = await env.DB.prepare("SELECT COUNT(*) AS count FROM users").first();
        return json({available:Number(existing?.count||0)===0 && !!env.BOOTSTRAP_SECRET});
      }
      if (path === "/auth/bootstrap" && request.method === "POST") {
        const supplied = request.headers.get("X-Bootstrap-Secret") || "";
        if (!env.BOOTSTRAP_SECRET || !supplied) return json({error:"راه‌اندازی اولیه در دسترس نیست."},503);
        const expectedHash = await sha256(env.BOOTSTRAP_SECRET);
        const suppliedHash = await sha256(supplied);
        let mismatch = 0;
        for (let i=0;i<expectedHash.length;i++) mismatch |= expectedHash.charCodeAt(i) ^ suppliedHash.charCodeAt(i);
        if (mismatch !== 0) return json({error:"مجوز راه‌اندازی معتبر نیست."},403);
        const existing = await env.DB.prepare("SELECT COUNT(*) AS count FROM users").first();
        if (Number(existing?.count || 0) > 0) return json({error:"مدیر اولیه قبلاً ایجاد شده است؛ bootstrap برای همیشه بسته است."},409);
        let body;
        try { body = await request.json(); } catch { return json({error:"بدنه درخواست نامعتبر است."},400); }
        const phone = typeof body.phone === "string" ? body.phone.trim() : "";
        const displayName = typeof body.display_name === "string" ? body.display_name.trim().replace(/\s+/g," ") : "";
        const username = displayName;
        const password = "7710";
        if (!username || username.length < 3 || username.length > 100 || phone.length > 32 || displayName.length < 3 || displayName.length > 100) {
          return json({error:"نام و نام خانوادگی مدیر یا شماره تماس معتبر نیست."},400);
        }
        const hashed = await hashPassword(password);
        const userId = crypto.randomUUID(), timestamp = new Date().toISOString();
        const inserted = await env.DB.prepare(
          "INSERT INTO users (id,username,display_name,phone,password_hash,password_salt,password_iterations,role,access_scope,branch_id,is_active,created_at,updated_at) SELECT ?,?,?,?,?,?,?, 'admin','global',NULL,1,?,? WHERE NOT EXISTS (SELECT 1 FROM users) RETURNING id"
        ).bind(userId,username,displayName,phone || null,hashed.password_hash,hashed.password_salt,hashed.password_iterations,timestamp,timestamp).all();
        if (!inserted.results?.length) return json({error:"مدیر اولیه هم‌زمان توسط درخواست دیگری ایجاد شد."},409);
        return json({ok:true,user_id:userId,username,phone:phone || null,role:"admin",access_scope:"global"},201);
      }

      if (path === "/auth/login" && request.method === "POST") {
        let body;
        try { body = await request.json(); } catch { return json({error:"درخواست نامعتبر است."},400); }
        const username = typeof body.username === "string" ? body.username.trim() : (typeof body.phone === "string" ? body.phone.trim() : "");
        const password = typeof body.password === "string" ? body.password : "";
        if (!username || !password || username.length > 100 || password.length > 128) return json({error:"شناسه یا رمز عبور نامعتبر است."},400);
        const ip = request.headers.get("CF-Connecting-IP") || "unknown";
        const candidates = normalizeLoginCandidates(username);
        const canonicalUser = candidates.find(value => value.length === 11 && value.startsWith("09")) || candidates[1] || candidates[0];
        const attemptKey = await sha256(ip+"|"+canonicalUser.toLowerCase()), now = new Date(), nowIso = now.toISOString();
        const attempt = await env.DB.prepare("SELECT window_started_at, attempts, blocked_until FROM login_attempts WHERE attempt_key=?").bind(attemptKey).first();
        if (attempt?.blocked_until && Date.parse(attempt.blocked_until) > now.getTime()) return json({error:"تلاش‌های ورود بیش از حد بوده است. ۱۵ دقیقه دیگر دوباره امتحان کنید."},429);
        const placeholders = candidates.map(()=>"?").join(",");
        const user = await env.DB.prepare(
          "SELECT id,username,display_name,phone,password_hash,password_salt,password_iterations,role,access_scope,branch_id,is_active FROM users WHERE lower(username) IN ("+placeholders+") OR phone IN ("+placeholders+") LIMIT 1"
        ).bind(...candidates.map(x=>x.toLowerCase()),...candidates).first();
        const valid = !!user && user.is_active === 1 && await verifyPassword(password,user);
        if (!valid) {
          const within = attempt && now.getTime() - Date.parse(attempt.window_started_at) < 900000;
          const count = within ? Number(attempt.attempts || 0) + 1 : 1;
          const blocked = count >= 5 ? new Date(now.getTime()+900000).toISOString() : null;
          await env.DB.prepare(
            "INSERT INTO login_attempts (attempt_key,window_started_at,attempts,blocked_until) VALUES (?,?,?,?) ON CONFLICT(attempt_key) DO UPDATE SET window_started_at=excluded.window_started_at,attempts=excluded.attempts,blocked_until=excluded.blocked_until"
          ).bind(attemptKey,within ? attempt.window_started_at : nowIso,count,blocked).run();
          return json({error:"شناسه یا رمز عبور اشتباه است."},401);
        }
        await env.DB.prepare("DELETE FROM login_attempts WHERE attempt_key=?").bind(attemptKey).run();
        const token = randomToken(), tokenHash = await sha256(token);
        const sessionId = crypto.randomUUID(), expiresAt = new Date(now.getTime()+604800000).toISOString();
        await env.DB.prepare("INSERT INTO sessions (id,user_id,token_hash,expires_at) VALUES (?,?,?,?)").bind(sessionId,user.id,tokenHash,expiresAt).run();
        return json({access_token:token,token_type:"Bearer",expires_at:expiresAt,user:{id:user.id,username:user.username,phone:user.phone,display_name:user.display_name,role:user.role,access_scope:user.access_scope,branch_id:user.branch_id,app_metadata:{role:user.role==="courier"?"courier":"manager",access_scope:user.access_scope || "branch"}}});
      }
      if (path === "/auth/me" && request.method === "GET") {
        const user = await currentUser(request,env);
        if (!user) return json({error:"نشست معتبر نیست یا منقضی شده است."},401);
        return json({user:{id:user.id,username:user.username,phone:user.phone,display_name:user.display_name,role:user.role,access_scope:user.access_scope,branch_id:user.branch_id,branch_name:user.branch_name,driver_id:user.driver_id,home_branch_id:user.home_branch_id,app_metadata:{role:user.role==="courier"?"courier":"manager",access_scope:user.access_scope || "branch"}}});
      }
      if (path === "/auth/logout" && request.method === "POST") {
        const user = await currentUser(request,env);
        if (!user) return json({ok:true});
        await env.DB.prepare("UPDATE sessions SET revoked_at=? WHERE id=?").bind(new Date().toISOString(),user.session_id).run();
        return json({ok:true});
      }

      if ((path === "/db/query" || path === "/db/mutate") && request.method === "POST") {
        const user = await currentUser(request,env);
        if (!user) return json({error:"نشست معتبر نیست یا منقضی شده است."},401);
        return withCors(await handleDataApi(request,env,user,path));
      }

      if (path === "/rpc" && request.method === "POST") {
        const user = await currentUser(request,env);
        if (!user) return json({error:"نشست معتبر نیست یا منقضی شده است."},401);
        return withCors(await handleRpc(request,env,user));
      }

      if (path === "/locations/ping" && request.method === "POST") {
        const user = await currentUser(request,env);
        if (!user) return json({error:"نشست معتبر نیست یا منقضی شده است."},401);
        if (!canSubmitLocation(user) || !user.driver_id) return json({error:"فقط حساب پیک مجاز به ارسال موقعیت است."},403);
        let body;
        try { body = await request.json(); } catch { return json({error:"بدنه درخواست نامعتبر است."},400); }
        const validation = validateLocationPing(body);
        if (!validation.ok) return json({error:validation.error},400);
        const {clientPingId,shiftId,lat,lng,accuracy,speed,heading,recordedAt} = validation.data;
        const shift = await env.DB.prepare(
          "SELECT id,courier_id,driver_id,branch_id,status,ended_at FROM shifts WHERE id=? LIMIT 1"
        ).bind(shiftId).first();
        if (!shift || shift.courier_id !== user.id || shift.driver_id !== user.driver_id || shift.status !== "active" || shift.ended_at !== null) {
          return json({error:"شیفت فعال متعلق به این حساب پیدا نشد."},403);
        }
        await env.DB.prepare(
          "INSERT INTO location_pings (id,client_ping_id,courier_id,driver_id,shift_id,branch_id,lat,lng,accuracy_m,speed_mps,heading_deg,recorded_at) VALUES (?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(client_ping_id) DO NOTHING"
        ).bind(crypto.randomUUID(),clientPingId,user.id,user.driver_id,shiftId,shift.branch_id,lat,lng,accuracy,speed,heading,recordedAt).run();
        const saved = await env.DB.prepare("SELECT received_at FROM location_pings WHERE client_ping_id=?").bind(clientPingId).first();
        return json({ok:true,received_at:saved?.received_at || new Date().toISOString(),storage:"d1"});
      }

      if ((path === "/locations/latest" || path === "/locations/history") && request.method === "GET") {
        const user = await currentUser(request,env);
        if (!user) return json({error:"نشست معتبر نیست یا منقضی شده است."},401);
        const params = new URL(request.url).searchParams;
        const requestedBranch = params.get("branch_id");
        if (!canReadLocations(user,requestedBranch)) return json({error:"دسترسی مشاهده موقعیت این شعبه را ندارید."},403);
        const branchId = user.role === "manager" && user.access_scope !== "global" ? user.branch_id : requestedBranch;
        if (path === "/locations/latest") {
          const rows = await env.DB.prepare(
            "SELECT p.id,p.courier_id,p.driver_id,p.shift_id,p.branch_id,d.full_name AS courier_name,b.name AS branch_name,p.lat,p.lng,p.accuracy_m,p.speed_mps,p.heading_deg,p.recorded_at,p.received_at FROM location_pings p JOIN shifts s ON s.id=p.shift_id JOIN drivers d ON d.id=p.driver_id JOIN branches b ON b.id=p.branch_id WHERE s.status='active' AND s.ended_at IS NULL AND (? IS NULL OR p.branch_id=?) AND p.received_at=(SELECT MAX(p2.received_at) FROM location_pings p2 WHERE p2.shift_id=p.shift_id) ORDER BY p.received_at DESC LIMIT 500"
          ).bind(branchId,branchId).all();
          return json({locations:rows.results || []});
        }
        const driverId = params.get("driver_id"), from = params.get("from"), to = params.get("to");
        if (from && !Number.isFinite(Date.parse(from))) return json({error:"زمان شروع نامعتبر است."},400);
        if (to && !Number.isFinite(Date.parse(to))) return json({error:"زمان پایان نامعتبر است."},400);
        const rows = await env.DB.prepare(
          "SELECT p.id,p.courier_id,p.driver_id,p.shift_id,p.branch_id,d.full_name AS courier_name,p.lat,p.lng,p.accuracy_m,p.speed_mps,p.heading_deg,p.recorded_at,p.received_at FROM location_pings p JOIN drivers d ON d.id=p.driver_id WHERE (? IS NULL OR p.branch_id=?) AND (? IS NULL OR p.driver_id=?) AND (? IS NULL OR p.recorded_at>=?) AND (? IS NULL OR p.recorded_at<=?) ORDER BY p.recorded_at DESC LIMIT 2000"
        ).bind(branchId,branchId,driverId,driverId,from,from,to,to).all();
        return json({locations:rows.results || []});
      }

      return json({error:"مسیر موردنظر پیدا نشد."},404);
    } catch { return json({error:"خطای داخلی سرویس."},500); }
  }
};