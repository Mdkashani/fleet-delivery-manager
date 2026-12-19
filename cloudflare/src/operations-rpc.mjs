import { executeShoppingMissionRpc } from "./shopping-mission-rpc.mjs";
const nowIso=()=>new Date().toISOString();
export function isApprovedEarning(value){return value===true||value===1||value==="1";}
export function isValidSettlementDate(value){
 if(typeof value!=="string"||! /^\d{4}-\d{2}-\d{2}$/.test(value))return false;
 const parsed=new Date(value+"T00:00:00.000Z");
 return Number.isFinite(parsed.getTime())&&parsed.toISOString().slice(0,10)===value;
}

const id=()=>crypto.randomUUID();
const fail=message=>{throw new Error(message);};
const one=(db,sql,...p)=>db.prepare(sql).bind(...p).first();
const run=(db,sql,...p)=>db.prepare(sql).bind(...p).run();
const all=async(db,sql,...p)=>(await db.prepare(sql).bind(...p).all()).results||[];
const batch=(db,items)=>db.batch(items.map(([sql,...p])=>db.prepare(sql).bind(...p)));
const isGlobal=u=>u?.role==="admin"||u?.access_scope==="global";
const isManager=u=>!!u&&(u.role==="manager"||u.role==="admin");
async function canManageBranch(db,u,b){
 if(!isManager(u)||!b)return false;
 if(isGlobal(u)||u.branch_id===b)return true;
 return !!(await one(db,"SELECT 1 AS ok FROM branch_manager_members WHERE user_id=? AND branch_id=? AND is_active=1 LIMIT 1",u.id,b));
}
async function requireManager(u){if(!isManager(u))fail("فقط مدیر مجاز به اجرای این عملیات است.");}

function normalizeIranMobile(value){
 const normalized=String(value||"")
  .replace(/[۰-۹]/g,d=>String(d.charCodeAt(0)-1776))
  .replace(/[٠-٩]/g,d=>String(d.charCodeAt(0)-1632));
 const digits=normalized.replace(/\D/g,"");
 const local=digits.startsWith("0098")?"0"+digits.slice(4):digits.startsWith("98")?"0"+digits.slice(2):digits.startsWith("0")?digits:"0"+digits;
 if(!/^09\d{9}$/.test(local))fail("شماره موبایل باید به شکل ۰۹۱۲۳۴۵۶۷۸۹ وارد شود.");
 return local;
}
async function hashInitialPassword(password){
 const salt=crypto.getRandomValues(new Uint8Array(16));
 const key=await crypto.subtle.importKey("raw",new TextEncoder().encode(password),"PBKDF2",false,["deriveBits"]);
 const bits=await crypto.subtle.deriveBits({name:"PBKDF2",salt,iterations:210000,hash:"SHA-256"},key,256);
 return {password_hash:btoa(String.fromCharCode(...new Uint8Array(bits))),password_salt:btoa(String.fromCharCode(...salt)),password_iterations:210000};
}
async function createBranchManagerAccount(db,u,p){
 if(!isGlobal(u))fail("فقط مدیر کل می‌تواند حساب مسئول شعبه ایجاد کند.");
 const fullName=String(p.full_name||"").trim().replace(/\s+/g," ");
 const username=fullName;
 const branchId=String(p.branch_id||"").trim();
 if(fullName.length<3||fullName.length>100)fail("نام و نام خانوادگی مسئول را کامل وارد کنید.");
 if(!branchId)fail("شعبه مسئول را انتخاب کنید.");
 const branch=await one(db,"SELECT id FROM branches WHERE id=? AND is_active=1 LIMIT 1",branchId);
 if(!branch)fail("شعبه انتخاب‌شده فعال نیست.");
 const duplicate=await one(db,"SELECT id FROM users WHERE lower(username)=lower(?) LIMIT 1",username);
 if(duplicate)fail("برای این نام کاربری قبلاً حساب ساخته شده است.");
 const userId=id(),timestamp=nowIso(),initialPassword="1077";
 const hashed=await hashInitialPassword(initialPassword);
 await batch(db,[
  ["INSERT INTO users (id,username,display_name,password_hash,password_salt,password_iterations,role,access_scope,branch_id,is_active,created_at,updated_at) VALUES (?,?,?,?,?,?, 'manager','branch',?,1,?,?)",userId,username,fullName,hashed.password_hash,hashed.password_salt,hashed.password_iterations,branchId,timestamp,timestamp],
  ["INSERT INTO branch_manager_members (branch_id,user_id,is_active,assigned_at,assigned_by) VALUES (?,?,1,?,?)",branchId,userId,timestamp,u.id]
 ]);
 await audit(db,u,null,null,"branch_manager_account_created",{username,branch_id:branchId});
 return {user_id:userId,username,initial_password:initialPassword,branch_id:branchId,display_name:fullName,credential_delivery:"show_once"};
}
async function createCourierAccount(db,u,p){
 await requireManager(u);
 const fullName=String(p.full_name||"").trim();
 const phone=normalizeIranMobile(p.phone);
 const branchId=String(p.branch_id||"").trim();
 const employeeCode=String(p.employee_code||"").trim()||null;
 if(fullName.length<3||fullName.length>100)fail("نام و نام خانوادگی پیک را کامل وارد کنید.");
 if(!branchId)fail("شعبه اصلی پیک را انتخاب کنید.");
 if(!await canManageBranch(db,u,branchId))fail("اجازه ساخت حساب پیک در این شعبه را ندارید.");
 const branch=await one(db,"SELECT id FROM branches WHERE id=? AND is_active=1 LIMIT 1",branchId);
 if(!branch)fail("شعبه انتخاب‌شده فعال نیست.");
 const duplicate=await one(db,"SELECT id FROM users WHERE phone=? OR lower(username)=lower(?) LIMIT 1",phone,phone);
 if(duplicate)fail("برای این شماره موبایل قبلاً حساب ساخته شده است.");
 const driverDuplicate=await one(db,"SELECT id,user_id FROM drivers WHERE phone=? LIMIT 1",phone);
 if(driverDuplicate?.user_id)fail("برای این شماره موبایل حساب پیک قبلاً ساخته شده است.");
 const userId=id(),newDriverId=id(),timestamp=nowIso();
 const driverId=driverDuplicate?.id||newDriverId;
 const hashed=await hashInitialPassword(phone);
 await batch(db,[
  ["INSERT INTO users (id,username,display_name,phone,password_hash,password_salt,password_iterations,role,access_scope,branch_id,is_active,created_at,updated_at) VALUES (?,?,?,?,?,?,?,'courier','branch',?,1,?,?)",userId,phone,fullName,phone,hashed.password_hash,hashed.password_salt,hashed.password_iterations,branchId,timestamp,timestamp],
  driverDuplicate
   ? ["UPDATE drivers SET user_id=?,full_name=?,phone=?,employee_code=COALESCE(?,employee_code),home_branch_id=?,is_active=1 WHERE id=? AND user_id IS NULL",userId,fullName,phone,employeeCode,branchId,driverDuplicate.id]
   : ["INSERT INTO drivers (id,user_id,full_name,phone,employee_code,home_branch_id,is_active,operational_status,created_at) VALUES (?,?,?,?,?,?,1,'offline',?)",driverId,userId,fullName,phone,employeeCode,branchId,timestamp]
 ]);
 await audit(db,u,driverId,null,"courier_account_created",{username:phone,branch_id:branchId});
 return {driver_id:driverDuplicate?.id||driverId,user_id:userId,username:phone,initial_password:phone,branch_id:branchId,display_name:fullName,credential_delivery:"show_once"};
}
async function requireCourier(u){if(!u||u.role!=="courier"||!u.driver_id)fail("این عملیات فقط برای حساب فعال پیک مجاز است.");}
async function driverRow(db,u){await requireCourier(u);const d=await one(db,"SELECT * FROM drivers WHERE id=? AND user_id=? AND is_active=1 LIMIT 1",u.driver_id,u.id);if(!d)fail("پرونده فعال پیک پیدا نشد.");return d;}
async function audit(db,u,d,a,t,data={},lat=null,lng=null){return run(db,"INSERT INTO audit_events (id,actor_id,driver_id,assignment_id,event_type,event_data_json,lat,lng,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)",id(),u?.id||null,d||null,a||null,t,JSON.stringify(data),lat,lng,nowIso());}
async function syncDriverStatus(db,d){
 const sql="UPDATE drivers SET operational_status=CASE WHEN EXISTS(SELECT 1 FROM assignments WHERE driver_id=? AND status='returning') THEN 'returning' WHEN EXISTS(SELECT 1 FROM shopping_missions m JOIN drivers x ON x.user_id=m.courier_id WHERE x.id=? AND m.status='in_progress') THEN 'delivering' WHEN EXISTS(SELECT 1 FROM shopping_missions m JOIN drivers x ON x.user_id=m.courier_id WHERE x.id=? AND m.status='accepted') THEN 'assigned' WHEN EXISTS(SELECT 1 FROM assignments WHERE driver_id=? AND status IN ('accepted','in_progress')) THEN 'delivering' WHEN EXISTS(SELECT 1 FROM assignments WHERE driver_id=? AND status='offered') THEN 'assigned' WHEN EXISTS(SELECT 1 FROM shifts WHERE driver_id=? AND status='active') THEN 'available' ELSE 'offline' END WHERE id=?";
 await run(db,sql,d,d,d,d,d,d,d);
}
const rad=x=>x*Math.PI/180;
function distanceMeters(a,b,c,d){const x=rad(c-a),y=rad(d-b),z=Math.sin(x/2)**2+Math.cos(rad(a))*Math.cos(rad(c))*Math.sin(y/2)**2;return 6371000*2*Math.asin(Math.sqrt(z));}

async function startShift(db,u,p){
 const d=await driverRow(db,u),lat=Number(p.p_lat),lng=Number(p.p_lng),branchId=String(p.p_branch_id||"");
 if(!Number.isFinite(lat)||lat < -90||lat>90||!Number.isFinite(lng)||lng < -180||lng>180)fail("مختصات شروع شیفت معتبر نیست.");
 if(!branchId||branchId!==d.home_branch_id)fail("شروع شیفت فقط در شعبه اصلی پیک مجاز است.");
 const b=await one(db,"SELECT id,latitude,longitude,radius_m,is_active FROM branches WHERE id=?",branchId);
 if(!b||b.is_active!==1)fail("شعبه فعال پیدا نشد.");
 if(b.latitude==null||b.longitude==null)fail("مختصات محدوده شعبه تنظیم نشده است.");
 if(distanceMeters(lat,lng,b.latitude,b.longitude)>Number(b.radius_m||180))fail("خارج از محدوده مجاز حضور شعبه هستید.");
 const vehicle=p.p_vehicle_id||null;
 if(vehicle&&!await one(db,"SELECT id FROM vehicles WHERE id=? AND driver_id=? AND is_active=1",vehicle,d.id))fail("وسیله انتخابی به این پیک تعلق ندارد یا غیرفعال است.");
 if(await one(db,"SELECT id FROM shifts WHERE driver_id=? AND status='active' LIMIT 1",d.id))fail("برای این پیک شیفت فعال دیگری ثبت شده است.");
 const sid=id(),ts=nowIso();
 const r=await batch(db,[
 ["INSERT INTO shifts (id,courier_id,driver_id,vehicle_id,branch_id,started_at,checkin_lat,checkin_lng,start_latitude,start_longitude,status) VALUES (?,?,?,?,?,?,?,?,?,?,'active')",sid,u.id,d.id,vehicle,branchId,ts,lat,lng,lat,lng],
 ["UPDATE drivers SET operational_status='present' WHERE id=?",d.id],
 ["INSERT INTO audit_events (id,actor_id,driver_id,event_type,event_data_json,lat,lng,occurred_at) VALUES (?,?,?,?,?,?,?,?)",id(),u.id,d.id,"shift_started",JSON.stringify({shift_id:sid,vehicle_id:vehicle,branch_id:branchId}),lat,lng,ts]
 ]);
 if(r[0]?.meta?.changes!==1)fail("ثبت شیفت انجام نشد.");
 await syncDriverStatus(db,d.id);
 return sid;
}
async function finishShift(db,u,p){
 const d=await driverRow(db,u),sid=String(p.p_shift_id||"");
 const lat=p.p_lat==null?null:Number(p.p_lat),lng=p.p_lng==null?null:Number(p.p_lng);
 if((lat===null)!==(lng===null)||(lat!==null&&(!Number.isFinite(lat)||lat < -90||lat>90||!Number.isFinite(lng)||lng < -180||lng>180)))fail("مختصات پایان شیفت معتبر نیست.");
 if(!await one(db,"SELECT id FROM shifts WHERE id=? AND driver_id=? AND courier_id=? AND status='active'",sid,d.id,u.id))fail("شیفت فعال متعلق به این پیک پیدا نشد.");
 if(await one(db,"SELECT id FROM assignments WHERE driver_id=? AND status IN ('offered','accepted','in_progress','returning') LIMIT 1",d.id))fail("تا تعیین تکلیف مأموریت‌های باز امکان پایان شیفت وجود ندارد.");
 if(await one(db,"SELECT id FROM shopping_missions WHERE courier_id=? AND status IN ('offered','accepted','in_progress') LIMIT 1",u.id))fail("ابتدا باید سفرهای فروشگاهی باز را تعیین تکلیف کنید.");
 const ts=nowIso(),r=await batch(db,[
 ["UPDATE shifts SET status='ended',ended_at=?,checkout_lat=?,checkout_lng=?,end_latitude=?,end_longitude=? WHERE id=? AND driver_id=? AND status='active'",ts,lat,lng,lat,lng,sid,d.id],
 ["UPDATE drivers SET operational_status='offline' WHERE id=?",d.id],
 ["INSERT INTO audit_events (id,actor_id,driver_id,event_type,event_data_json,lat,lng,occurred_at) VALUES (?,?,?,?,?,?,?,?)",id(),u.id,d.id,"shift_ended",JSON.stringify({shift_id:sid}),lat,lng,ts]
 ]);
 if(r[0]?.meta?.changes!==1)fail("پایان شیفت ثبت نشد.");return null;
}
async function respondAssignment(db,u,p){
 const d=await driverRow(db,u),aid=String(p.p_assignment_id||""),accept=p.p_accept===true,reason=String(p.p_reason||"").trim();
 const a=await one(db,"SELECT id,status FROM assignments WHERE id=? AND driver_id=?",aid,d.id);
 if(!a)fail("مأموریت متعلق به این پیک پیدا نشد.");if(a.status!=="offered")fail("این مأموریت دیگر در وضعیت انتظار پاسخ نیست.");
 if(accept&&!await one(db,"SELECT id FROM shifts WHERE driver_id=? AND status='active' LIMIT 1",d.id))fail("برای پذیرش مأموریت ابتدا باید شیفت فعال داشته باشید.");
 if(!accept&&!reason)fail("برای رد مأموریت ثبت علت الزامی است.");
 const ts=nowIso(),r=await batch(db,[
 [accept?"UPDATE assignments SET status='accepted',accepted_at=? WHERE id=? AND driver_id=? AND status='offered'":"UPDATE assignments SET status='cancelled' WHERE id=? AND driver_id=? AND status='offered'",...(accept?[ts,aid,d.id]:[aid,d.id])],
 ["UPDATE orders SET status='ready' WHERE id IN (SELECT order_id FROM assignment_stops WHERE assignment_id=?) AND status='assigned' AND ?=0",aid,accept?1:0],
 ["INSERT INTO audit_events (id,actor_id,driver_id,assignment_id,event_type,event_data_json,occurred_at) VALUES (?,?,?,?,?,?,?)",id(),u.id,d.id,aid,accept?"assignment_accepted":"assignment_declined",JSON.stringify({reason:reason||null}),ts]
 ]);
 if(r[0]?.meta?.changes!==1)fail("پاسخ مأموریت ثبت نشد؛ وضعیت مأموریت تغییر کرده است.");await syncDriverStatus(db,d.id);return null;
}
async function updateStop(db,u,p){
 const d=await driverRow(db,u),sid=String(p.p_stop_id||""),status=String(p.p_status||""),reason=String(p.p_reason||"").trim(),note=String(p.p_driver_note||"").trim();
 const lat=p.p_lat==null?null:Number(p.p_lat),lng=p.p_lng==null?null:Number(p.p_lng);
 if(!["arrived","delivered","failed"].includes(status))fail("وضعیت توقف معتبر نیست.");
 const s=await one(db,"SELECT s.id,s.assignment_id,s.order_id,s.stop_order,s.status FROM assignment_stops s JOIN assignments a ON a.id=s.assignment_id WHERE s.id=? AND a.driver_id=? AND a.status IN ('accepted','in_progress')",sid,d.id);
 if(!s)fail("توقف فعال متعلق به این پیک پیدا نشد.");
 if(await one(db,"SELECT id FROM assignment_stops WHERE assignment_id=? AND stop_order<? AND status NOT IN ('delivered','failed','skipped') LIMIT 1",s.assignment_id,s.stop_order))fail("ابتدا باید توقف قبلی را تعیین تکلیف کنید.");
 if(status==="arrived"&&s.status!=="pending")fail("ثبت رسیدن فقط برای توقف در انتظار مجاز است.");
 if((status==="delivered"||status==="failed")&&s.status!=="arrived")fail("ابتدا رسیدن به مقصد را ثبت کنید.");
 if(status==="failed"&&!reason)fail("برای عدم تحویل ثبت علت الزامی است.");
 if(status==="delivered"&&(lat===null||lng===null||!Number.isFinite(lat)||lat < -90||lat>90||!Number.isFinite(lng)||lng < -180||lng>180))fail("برای ثبت تحویل، GPS معتبر الزامی است.");
 const ts=nowIso(),r=await batch(db,[
 ["UPDATE assignment_stops SET status=?,arrived_at=CASE WHEN ?='arrived' THEN ? ELSE arrived_at END,delivered_at=CASE WHEN ?='delivered' THEN ? ELSE delivered_at END,delivered_lat=CASE WHEN ?='delivered' THEN ? ELSE delivered_lat END,delivered_lng=CASE WHEN ?='delivered' THEN ? ELSE delivered_lng END,failure_reason=CASE WHEN ?='failed' THEN ? ELSE failure_reason END,driver_note=COALESCE(NULLIF(?,''),driver_note) WHERE id=?",status,status,ts,status,ts,status,lat,status,lng,status,reason,note,sid],
 ["UPDATE orders SET status=CASE WHEN ?='delivered' THEN 'delivered' WHEN ?='failed' THEN 'ready' ELSE 'in_delivery' END WHERE id=?",status,status,s.order_id],
 ["UPDATE assignments SET status='in_progress' WHERE id=? AND status='accepted'",s.assignment_id],
 ["INSERT INTO audit_events (id,actor_id,driver_id,assignment_id,event_type,event_data_json,lat,lng,occurred_at) VALUES (?,?,?,?,?,?,?,?,?)",id(),u.id,d.id,s.assignment_id,"stop_"+status,JSON.stringify({stop_id:sid,order_id:s.order_id,reason:reason||null}),lat,lng,ts]
 ]);
 if(r[0]?.meta?.changes!==1)fail("ثبت وضعیت توقف انجام نشد.");await syncDriverStatus(db,d.id);return null;
}
async function startReturn(db,u,p){
 const d=await driverRow(db,u),aid=String(p.p_assignment_id||"");
 if(!await one(db,"SELECT id FROM assignments WHERE id=? AND driver_id=? AND status IN ('accepted','in_progress')",aid,d.id))fail("مأموریت فعال برای شروع بازگشت پیدا نشد.");
 if(await one(db,"SELECT id FROM assignment_stops WHERE assignment_id=? AND status NOT IN ('delivered','failed','skipped') LIMIT 1",aid))fail("ابتدا همه توقف‌ها را تعیین تکلیف کنید.");
 const r=await run(db,"UPDATE assignments SET status='returning',returned_at=? WHERE id=? AND driver_id=? AND status IN ('accepted','in_progress')",nowIso(),aid,d.id);
 if(r.meta?.changes!==1)fail("شروع بازگشت ثبت نشد.");await syncDriverStatus(db,d.id);await audit(db,u,d.id,aid,"return_started");return null;
}
async function finishAssignment(db,u,p){
 const d=await driverRow(db,u),aid=String(p.p_assignment_id||""),lat=Number(p.p_lat),lng=Number(p.p_lng);
 if(!Number.isFinite(lat)||lat < -90||lat>90||!Number.isFinite(lng)||lng < -180||lng>180)fail("برای پایان مأموریت GPS معتبر الزامی است.");
 const r=await run(db,"UPDATE assignments SET status='completed',completed_at=? WHERE id=? AND driver_id=? AND status='returning'",nowIso(),aid,d.id);
 if(r.meta?.changes!==1)fail("فقط مأموریت در حال بازگشت قابل پایان است.");await syncDriverStatus(db,d.id);await audit(db,u,d.id,aid,"assignment_completed",{},lat,lng);return null;
}
async function requestVehicleChange(db,u,p){
 const d=await driverRow(db,u),aid=String(p.p_assignment_id||""),reason=String(p.p_reason||"").trim();
 if(!reason||reason.length>500)fail("دلیل درخواست تغییر وسیله باید بین ۱ تا ۵۰۰ نویسه باشد.");
 const r=await run(db,"UPDATE assignments SET vehicle_change_requested=1,vehicle_change_note=? WHERE id=? AND driver_id=? AND status IN ('offered','accepted')",reason,aid,d.id);
 if(r.meta?.changes!==1)fail("این مأموریت در وضعیت مجاز برای تغییر وسیله نیست.");await audit(db,u,d.id,aid,"driver_vehicle_change_requested",{reason});return null;
}
async function resolveOrderBranch(db,u,p){
 await requireManager(u);const oid=String(p.p_order_id||"");
 const o=await one(db,"SELECT o.id,c.lat,c.lng FROM orders o JOIN customers c ON c.id=o.customer_id WHERE o.id=?",oid);
 if(!o)fail("سفارش یا مشتری پیدا نشد.");if(o.lat==null||o.lng==null)fail("برای تعیین شعبه مسئول، مختصات مشتری الزامی است.");
 const incomplete=await one(db,"SELECT id FROM branches WHERE is_active=1 AND dispatch_enabled=1 AND (latitude IS NULL OR longitude IS NULL OR latitude NOT BETWEEN -90 AND 90 OR longitude NOT BETWEEN -180 AND 180) LIMIT 1");
 if(incomplete)fail("مختصات یکی از شعب فعالِ اعزام کامل یا معتبر نیست.");
 const bs=await all(db,"SELECT id,latitude,longitude FROM branches WHERE is_active=1 AND dispatch_enabled=1 AND latitude IS NOT NULL AND longitude IS NOT NULL AND latitude BETWEEN -90 AND 90 AND longitude BETWEEN -180 AND 180");
 if(!bs.length)fail("مختصات شعب فعال تنظیم نشده است.");bs.sort((a,b)=>distanceMeters(o.lat,o.lng,a.latitude,a.longitude)-distanceMeters(o.lat,o.lng,b.latitude,b.longitude));
 if(!await canManageBranch(db,u,bs[0].id))fail("این سفارش به شعبه‌ای خارج از محدوده دسترسی شما تعلق دارد.");
 await run(db,"UPDATE orders SET serving_branch_id=? WHERE id=?",bs[0].id,oid);return bs[0].id;
}
async function dispatchCandidates(db,u,p){
 await requireManager(u);
 const orderId=String(p.p_order_id||"");
 const order=await one(db,"SELECT id,serving_branch_id FROM orders WHERE id=?",orderId);
 if(!order)fail("سفارش پیدا نشد.");
 const branchId=order.serving_branch_id||await resolveOrderBranch(db,u,{p_order_id:orderId});
 if(!await canManageBranch(db,u,branchId))fail("مدیر شعبه مسئول سفارش نیست.");
 const branch=await one(db,"SELECT id,name FROM branches WHERE id=? AND is_active=1 AND dispatch_enabled=1",branchId);
 if(!branch)fail("اعزام این شعبه غیرفعال است.");
 return await all(db,"SELECT d.id AS driver_id,d.full_name AS driver_name,d.phone,d.home_branch_id,b.name AS branch_name,1 AS is_home_branch,d.dispatch_rank,d.last_dispatch_at,d.operational_status FROM drivers d JOIN branches b ON b.id=d.home_branch_id WHERE d.home_branch_id=? AND d.is_active=1 AND d.operational_status IN ('present','available') AND EXISTS(SELECT 1 FROM shifts s WHERE s.driver_id=d.id AND s.status='active' AND s.branch_id=?) AND NOT EXISTS(SELECT 1 FROM shopping_missions m WHERE m.courier_id=d.user_id AND m.status IN ('accepted','in_progress')) ORDER BY d.dispatch_rank ASC,d.last_dispatch_at ASC,d.full_name ASC",branchId,branchId);
}
async function createManualAssignment(db,u,p){
 await requireManager(u);const branch=String(p.p_dispatch_branch_id||""),driver=String(p.p_driver_id||""),vehicle=String(p.p_vehicle_id||"");
 const orders=Array.isArray(p.p_order_ids)?[...new Set(p.p_order_ids.map(String))]:[];
 if(!branch||!driver||!vehicle||!orders.length||orders.length>30)fail("شعبه، پیک، وسیله و سفارش‌ها باید مشخص شوند.");
 if(!await canManageBranch(db,u,branch))fail("دسترسی تخصیص در این شعبه را ندارید.");
 const branchConfig=await one(db,"SELECT id,dispatch_enabled FROM branches WHERE id=?",branch);if(!branchConfig||branchConfig.dispatch_enabled!==1)fail("اعزام در این شعبه غیرفعال است.");
 const d=await one(db,"SELECT id,home_branch_id,is_active,operational_status FROM drivers WHERE id=?",driver);
 if(!d||d.is_active!==1||!["present","available"].includes(d.operational_status))fail("پیک باید فعال، حاضر و آزاد باشد.");
 if(await one(db,"SELECT id FROM shopping_missions WHERE courier_id=(SELECT user_id FROM drivers WHERE id=?) AND status IN ('accepted','in_progress') LIMIT 1",driver))fail("پیک در حال اجرای سفر فروشگاهی است و امکان تخصیص مأموریت عادی ندارد.");
 const shift=await one(db,"SELECT id FROM shifts WHERE driver_id=? AND status='active' ORDER BY started_at DESC LIMIT 1",driver);
 if(!shift)fail("پیک باید شیفت فعال داشته باشد.");
 if(!await one(db,"SELECT id FROM vehicles WHERE id=? AND driver_id=? AND is_active=1",vehicle,driver))fail("وسیله فعال باید متعلق به همین پیک باشد.");
 if(d.home_branch_id!==branch){
  if(orders.length!==1||!await one(db,"SELECT i.id FROM branch_support_request_drivers i JOIN branch_support_requests r ON r.id=i.request_id WHERE i.driver_id=? AND i.status='accepted' AND r.order_id=? AND r.source_branch_id=? AND r.status='approved' LIMIT 1",driver,orders[0],branch))fail("پیک شعبه دیگر دعوت تأییدشده برای همین سفارش ندارد.");
 }
 const marks=orders.map(()=>"?").join(","),valid=await one(db,"SELECT COUNT(*) AS n FROM orders WHERE id IN ("+marks+") AND status='ready' AND serving_branch_id=?",...orders,branch);
 if(Number(valid?.n||0)!==orders.length)fail("همه سفارش‌ها باید آماده و متعلق به شعبه مسئول باشند.");
 const weight=p.p_cargo_weight_kg==null?null:Number(p.p_cargo_weight_kg),volume=p.p_cargo_volume_l==null?null:Number(p.p_cargo_volume_l);
 if(weight!==null&&(!Number.isFinite(weight)||weight<0))fail("وزن بار معتبر نیست.");if(volume!==null&&(!Number.isFinite(volume)||volume<0))fail("حجم بار معتبر نیست.");
 const aid=id(),ts=nowIso();
 const sql1="INSERT INTO assignments (id,driver_id,shift_id,vehicle_id,dispatch_branch_id,status,cargo_weight_kg,cargo_volume_l,cargo_notes,created_at) SELECT ?,?,?,?,?, 'offered',?,?,?,? WHERE (SELECT COUNT(*) FROM orders WHERE id IN ("+marks+") AND status='ready' AND serving_branch_id=?)=?";
 const sql2="INSERT INTO assignment_stops (id,assignment_id,order_id,stop_order,status) SELECT lower(hex(randomblob(16))),?,o.id,ROW_NUMBER() OVER (ORDER BY o.created_at,o.id),'pending' FROM orders o WHERE o.id IN ("+marks+") AND o.status='ready' AND o.serving_branch_id=? AND EXISTS(SELECT 1 FROM assignments WHERE id=?)";
 const sql3="UPDATE orders SET status='assigned' WHERE id IN ("+marks+") AND status='ready' AND serving_branch_id=? AND EXISTS(SELECT 1 FROM assignments WHERE id=?)";
 const r=await batch(db,[
 [sql1,aid,driver,shift.id,vehicle,branch,weight,volume,p.p_cargo_notes||null,ts,...orders,branch,orders.length],
 [sql2,aid,...orders,branch,aid],
 [sql3,...orders,branch,aid],
 ["UPDATE drivers SET operational_status='assigned',last_dispatch_at=? WHERE id=? AND EXISTS(SELECT 1 FROM assignments WHERE id=?)",ts,driver,aid],
 ["UPDATE branch_support_request_drivers SET status='assigned' WHERE driver_id=? AND status='accepted' AND request_id IN (SELECT id FROM branch_support_requests WHERE order_id=? AND source_branch_id=?) AND EXISTS(SELECT 1 FROM assignments WHERE id=?)",driver,orders[0],branch,aid],
 ["INSERT INTO audit_events (id,actor_id,driver_id,assignment_id,event_type,event_data_json,occurred_at) SELECT ?,?,?,?,?,?,? WHERE EXISTS(SELECT 1 FROM assignments WHERE id=?)",id(),u.id,driver,aid,"assignment_created",JSON.stringify({branch_id:branch,order_ids:orders,vehicle_id:vehicle}),ts,aid]
 ]);
 if(r[0]?.meta?.changes!==1)fail("تخصیص انجام نشد؛ وضعیت سفارش‌ها تغییر کرده است.");return aid;
}
async function cancelOfferedAssignment(db,u,p){
 await requireManager(u);const aid=String(p.p_assignment_id||""),reason=String(p.p_reason||"").trim();if(!reason)fail("ثبت علت لغو الزامی است.");
 const a=await one(db,"SELECT a.id,a.driver_id,a.dispatch_branch_id,a.status,d.home_branch_id FROM assignments a JOIN drivers d ON d.id=a.driver_id WHERE a.id=?",aid);if(!a)fail("مأموریت پیدا نشد.");
 if(!await canManageBranch(db,u,a.home_branch_id))fail("فقط مدیر شعبه اصلی پیک می‌تواند مأموریت پیش از شروع را لغو کند.");
 if(!["offered","accepted"].includes(a.status))fail("مأموریت شروع شده یا پایان یافته و قابل لغو نیست.");
 if(await one(db,"SELECT id FROM assignment_stops WHERE assignment_id=? AND status<>'pending' LIMIT 1",aid))fail("پس از شروع عملیات توقف، لغو از این مسیر مجاز نیست.");
 const r=await batch(db,[
  ["UPDATE assignments SET status='cancelled' WHERE id=? AND status IN ('offered','accepted')",aid],
  ["UPDATE orders SET status='ready' WHERE id IN (SELECT order_id FROM assignment_stops WHERE assignment_id=?) AND status='assigned'",aid],
  ["UPDATE branch_support_request_drivers SET status='accepted' WHERE status='assigned' AND driver_id=? AND request_id IN (SELECT id FROM branch_support_requests WHERE order_id IN (SELECT order_id FROM assignment_stops WHERE assignment_id=?))",a.driver_id,aid],
  ["INSERT INTO audit_events (id,actor_id,driver_id,assignment_id,event_type,event_data_json,occurred_at) VALUES (?,?,?,?,?,?,?)",id(),u.id,a.driver_id,aid,"manager_cancelled_offer",JSON.stringify({reason,driver_home_branch_id:a.home_branch_id,dispatch_branch_id:a.dispatch_branch_id}),nowIso()]
 ]);
 if(r[0]?.meta?.changes!==1)fail("لغو مأموریت انجام نشد.");await syncDriverStatus(db,a.driver_id);return null;
}
async function resolveVehicleChange(db,u,p){
 await requireManager(u);const aid=String(p.p_assignment_id||""),approve=p.p_approve===true,vehicle=p.p_vehicle_id||null,note=String(p.p_note||"").trim();
 const a=await one(db,"SELECT a.id,a.driver_id,a.status,a.vehicle_id,a.vehicle_change_requested,a.vehicle_change_note,d.home_branch_id FROM assignments a JOIN drivers d ON d.id=a.driver_id WHERE a.id=?",aid);
 if(!a||a.vehicle_change_requested!==1)fail("درخواست تغییر وسیله پیدا نشد.");if(!await canManageBranch(db,u,a.home_branch_id))fail("فقط مدیر شعبه اصلی پیک می‌تواند درخواست را بررسی کند.");
 if(!["offered","accepted"].includes(a.status))fail("پس از شروع مسیر تغییر وسیله مجاز نیست.");
 if(approve&&!await one(db,"SELECT id FROM vehicles WHERE id=? AND driver_id=? AND is_active=1",vehicle,a.driver_id))fail("وسیله جایگزین باید فعال و متعلق به همین پیک باشد.");
 if(!approve&&!note)fail("برای رد درخواست ثبت دلیل الزامی است.");
 const r=await batch(db,[
 [approve?"UPDATE assignments SET vehicle_id=?,vehicle_change_requested=0,vehicle_change_note=NULL WHERE id=?":"UPDATE assignments SET vehicle_change_requested=0 WHERE id=?",...(approve?[vehicle,aid]:[aid])],
 ["INSERT INTO audit_events (id,actor_id,driver_id,assignment_id,event_type,event_data_json,occurred_at) VALUES (?,?,?,?,?,?,?)",id(),u.id,a.driver_id,aid,approve?"manager_approved_vehicle_change":"manager_rejected_vehicle_change",JSON.stringify({old_vehicle_id:a.vehicle_id,new_vehicle_id:approve?vehicle:a.vehicle_id,driver_reason:a.vehicle_change_note,manager_note:note||null}),nowIso()]
 ]);
 if(r[0]?.meta?.changes!==1)fail("تصمیم تغییر وسیله ثبت نشد.");return null;
}
async function requestBranchSupport(db,u,p){
 await requireManager(u);const oid=String(p.p_order_id||""),target=String(p.p_target_branch_id||""),count=Number(p.p_driver_count||1),cargo=String(p.p_cargo_description||"").trim(),vehicle=String(p.p_vehicle_type||"");
 if(!Number.isInteger(count)||count<1||count>20)fail("تعداد پیک درخواستی معتبر نیست.");if(!["motorcycle","pickup","van","other"].includes(vehicle))fail("نوع وسیله نقلیه معتبر نیست.");
 const o=await one(db,"SELECT id,serving_branch_id FROM orders WHERE id=?",oid);if(!o)fail("سفارش پیدا نشد.");
 const source=o.serving_branch_id||await resolveOrderBranch(db,u,{p_order_id:oid});if(!await canManageBranch(db,u,source))fail("فقط مدیر شعبه مسئول سفارش می‌تواند درخواست پشتیبانی بدهد.");
 if(source===target)fail("شعبه مقصد پشتیبانی باید با شعبه مسئول متفاوت باشد.");if(!await one(db,"SELECT id FROM branches WHERE id=? AND is_active=1 AND dispatch_enabled=1",target))fail("شعبه مقصد فعال با قابلیت اعزام پیدا نشد.");
 const rid=id();await run(db,"INSERT INTO branch_support_requests (id,source_branch_id,target_branch_id,order_id,requested_driver_count,cargo_description,vehicle_type,status,created_by,created_at) VALUES (?,?,?,?,?,?,?,'pending',?,?)",rid,source,target,oid,count,cargo,vehicle,u.id,nowIso());return rid;
}
async function reviewBranchSupport(db,u,p){
 await requireManager(u);const rid=String(p.p_request_id||""),approve=p.p_approve===true,note=String(p.p_note||"").trim(),reason=String(p.p_reason_code||"").trim();
 const r=await one(db,"SELECT id,target_branch_id,status FROM branch_support_requests WHERE id=?",rid);if(!r||r.status!=="pending")fail("درخواست پشتیبانی در انتظار بررسی پیدا نشد.");
 if(!await canManageBranch(db,u,r.target_branch_id))fail("فقط مدیر شعبه مقصد می‌تواند درخواست را بررسی کند.");if(!approve&&!reason&&!note)fail("برای رد درخواست ثبت دلیل الزامی است.");
 const out=await run(db,"UPDATE branch_support_requests SET status=?,reviewed_by=?,reviewed_at=?,review_note=?,review_reason_code=? WHERE id=? AND status='pending'",approve?"approved":"rejected",u.id,nowIso(),note||null,reason||null,rid);
 if(out.meta?.changes!==1)fail("درخواست هم‌زمان توسط کاربر دیگری بررسی شده است.");return null;
}
async function inviteSupportDrivers(db,u,p){
 await requireManager(u);const rid=String(p.p_request_id||""),ids=Array.isArray(p.p_driver_ids)?[...new Set(p.p_driver_ids.map(String))]:[];
 const r=await one(db,"SELECT * FROM branch_support_requests WHERE id=?",rid);if(!r||r.status!=="approved")fail("درخواست پشتیبانی باید ابتدا تأیید شود.");
 if(!await canManageBranch(db,u,r.source_branch_id))fail("فقط مدیر شعبه درخواست‌دهنده می‌تواند پیک دعوت کند.");if(!ids.length)fail("حداقل یک پیک برای دعوت انتخاب کنید.");
 const n=await one(db,"SELECT COUNT(*) AS n FROM branch_support_request_drivers WHERE request_id=? AND status IN ('invited','accepted','assigned')",rid);
 if(Number(n?.n||0)+ids.length>r.requested_driver_count)fail("تعداد دعوت‌ها از ظرفیت درخواست بیشتر می‌شود.");
 const statements=[];for(const did of ids){const d=await one(db,"SELECT id FROM drivers WHERE id=? AND home_branch_id=? AND is_active=1 AND operational_status IN ('present','available')",did,r.target_branch_id);const s=await one(db,"SELECT id FROM shifts WHERE driver_id=? AND branch_id=? AND status='active'",did,r.target_branch_id);if(!d||!s)fail("همه پیک‌های دعوت‌شده باید فعال و در شیفت شعبه مقصد باشند.");statements.push(["INSERT INTO branch_support_request_drivers (id,request_id,driver_id,status,invited_at,responded_at,response_reason) VALUES (?,?,?,'accepted',?,?,?)",id(),rid,did,nowIso(),nowIso(),"manager_assigned_mandatory"]);}
 await batch(db,statements);return ids.length;
}
async function cancelSupportInvitation(db,u,p){
 await requireManager(u);const iid=String(p.p_invitation_id||""),reason=String(p.p_reason||"").trim();if(!reason)fail("ثبت علت لغو دعوت الزامی است.");
 const i=await one(db,"SELECT i.id,i.status,i.request_id,i.driver_id,d.home_branch_id FROM branch_support_request_drivers i JOIN drivers d ON d.id=i.driver_id WHERE i.id=?",iid);
 if(!i)fail("دعوت همکاری پیدا نشد.");if(!await canManageBranch(db,u,i.home_branch_id))fail("فقط مدیر شعبه اصلی پیک می‌تواند دعوت را لغو کند.");
 if(!["invited","accepted","assigned"].includes(i.status))fail("این دعوت دیگر قابل لغو نیست.");
 const request=await one(db,"SELECT source_branch_id,target_branch_id,order_id FROM branch_support_requests WHERE id=?",i.request_id);
 if(!request)fail("درخواست پشتیبانی پیدا نشد.");
 const assignment=await one(db,"SELECT a.id,a.status FROM assignments a JOIN assignment_stops st ON st.assignment_id=a.id WHERE a.driver_id=? AND a.dispatch_branch_id=? AND st.order_id=? AND a.status IN ('offered','accepted','in_progress','returning') ORDER BY a.created_at DESC LIMIT 1",i.driver_id,request.source_branch_id,request.order_id);
 if(i.status==="assigned"&&!assignment)fail("مأموریت پشتیبانی قبلاً تکمیل شده یا قابل بازیابی نیست.");
 if(assignment){if(!["offered","accepted"].includes(assignment.status))fail("مسیر پیک شروع شده و دعوت قابل لغو نیست.");await cancelOfferedAssignment(db,u,{p_assignment_id:assignment.id,p_reason:reason});}
 await run(db,"UPDATE branch_support_request_drivers SET status='cancelled',responded_at=?,response_reason=? WHERE id=?",nowIso(),reason,iid);
 await run(db,"INSERT INTO audit_events (id,actor_id,driver_id,assignment_id,event_type,event_data_json,occurred_at) VALUES (?,?,?,?,?,?,?)",id(),u.id,i.driver_id,assignment?.id||null,"manager_cancelled_support_invitation",JSON.stringify({invitation_id:iid,request_id:i.request_id,reason}),nowIso());
 return null;
}

async function closeoutDay(db,u,p){
 await requireManager(u);
 const date=String(p.p_date||new Date(Date.now()+210*60000).toISOString().slice(0,10));
 if(!isValidSettlementDate(date))fail("تاریخ تسویه معتبر نیست.");
 const assignments=await all(db,"SELECT a.id,a.driver_id,a.dispatch_branch_id,a.vehicle_id,COALESCE(e.final_amount_toman,0) fare,COALESCE(e.tip_toman,0) tip,e.approved AS earning_approved,v.vehicle_type,COUNT(st.id) stop_count,COALESCE(SUM(o.package_count),0) package_count,GROUP_CONCAT(c.full_name,'، ') customer_names FROM assignments a LEFT JOIN route_earnings e ON e.assignment_id=a.id LEFT JOIN vehicles v ON v.id=a.vehicle_id LEFT JOIN assignment_stops st ON st.assignment_id=a.id LEFT JOIN orders o ON o.id=st.order_id LEFT JOIN customers c ON c.id=o.customer_id WHERE a.status='completed' AND date(datetime(a.completed_at,'+3 hours','+30 minutes'))=? GROUP BY a.id",date);
 const missions=await all(db,"SELECT m.id,m.branch_id,m.courier_id,m.mission_code,m.destination,m.fare_toman,d.id AS driver_id FROM shopping_missions m JOIN drivers d ON d.user_id=m.courier_id WHERE m.status='completed' AND date(datetime(m.completed_at,'+3 hours','+30 minutes'))=?",date);
 const grouped=new Map();
 const ensure=driverId=>{if(!grouped.has(driverId))grouped.set(driverId,{assignments:[],missions:[]});return grouped.get(driverId);};
 for(const item of assignments){if(!await canManageBranch(db,u,item.dispatch_branch_id))continue;if(!isApprovedEarning(item.earning_approved))fail("برای همه مأموریت‌های تکمیل‌شده ابتدا کرایه تأییدشده ثبت کنید.");ensure(item.driver_id).assignments.push(item);}
 for(const item of missions){if(!await canManageBranch(db,u,item.branch_id))continue;ensure(item.driver_id).missions.push(item);}
 let count=0;
 for(const [driverId,items] of grouped){
  const sums=items.assignments.reduce((a,x)=>({fare:a.fare+Number(x.fare||0),tip:a.tip+Number(x.tip||0),stops:a.stops+Number(x.stop_count||0),packages:a.packages+Number(x.package_count||0)}),{fare:0,tip:0,stops:0,packages:0});
  const missionFare=items.missions.reduce((n,x)=>n+Number(x.fare_toman||0),0);
  const settlementId=(await one(db,"SELECT id FROM daily_settlements WHERE settlement_date=? AND driver_id=?",date,driverId))?.id||id();
  await run(db,"INSERT INTO daily_settlements (id,settlement_date,driver_id,assignment_count,stop_count,package_count,fare_total_toman,tip_total_toman,manager_id,settled_at) VALUES (?,?,?,?,?,?,?,?,?,?) ON CONFLICT(settlement_date,driver_id) DO UPDATE SET assignment_count=excluded.assignment_count,stop_count=excluded.stop_count,package_count=excluded.package_count,fare_total_toman=excluded.fare_total_toman,tip_total_toman=excluded.tip_total_toman,manager_id=excluded.manager_id,settled_at=excluded.settled_at",
   settlementId,date,driverId,items.assignments.length,sums.stops,sums.packages,sums.fare+missionFare,sums.tip,u.id,nowIso());
  const settlement=await one(db,"SELECT id FROM daily_settlements WHERE settlement_date=? AND driver_id=?",date,driverId);
  if(!settlement)continue;
  for(const x of items.assignments){
   await run(db,"INSERT INTO daily_settlement_items (id,settlement_id,assignment_id,customer_names,package_count,fare_toman,tip_toman,vehicle_type) VALUES (?,?,?,?,?,?,?,?) ON CONFLICT(settlement_id,assignment_id) DO UPDATE SET customer_names=excluded.customer_names,package_count=excluded.package_count,fare_toman=excluded.fare_toman,tip_toman=excluded.tip_toman,vehicle_type=excluded.vehicle_type",
    id(),settlement.id,x.id,x.customer_names||"",Number(x.package_count||0),Number(x.fare||0),Number(x.tip||0),x.vehicle_type||null);
  }
  for(const m of items.missions){
   await run(db,"INSERT INTO daily_settlement_mission_items (id,settlement_id,mission_id,fare_toman) VALUES (?,?,?,?) ON CONFLICT(mission_id) DO UPDATE SET settlement_id=excluded.settlement_id,fare_toman=excluded.fare_toman",
    id(),settlement.id,m.id,Number(m.fare_toman||0));
  }
  count++;
 }
 return count;
}
export async function executeRpc(env,user,name,p={}){
 const db=env.DB;
 switch(name){
 case "driver_start_shift":return startShift(db,user,p);
 case "driver_finish_shift":return finishShift(db,user,p);
 case "driver_respond_assignment":return respondAssignment(db,user,p);
 case "driver_update_stop":return updateStop(db,user,p);
 case "driver_start_return":return startReturn(db,user,p);
 case "driver_finish_assignment":return finishAssignment(db,user,p);
 case "driver_request_vehicle_change":return requestVehicleChange(db,user,p);
 case "manager_resolve_order_branch":return resolveOrderBranch(db,user,p);
 case "manager_create_branch_manager":return createBranchManagerAccount(db,user,p);
 case "manager_create_courier_account":return createCourierAccount(db,user,p);
 case "manager_dispatch_candidates":return dispatchCandidates(db,user,p);
 case "manager_create_manual_assignment":return createManualAssignment(db,user,p);
 case "manager_cancel_offered_assignment":return cancelOfferedAssignment(db,user,p);
 case "manager_resolve_vehicle_change":return resolveVehicleChange(db,user,p);
 case "manager_request_branch_support":return requestBranchSupport(db,user,p);
 case "manager_review_branch_support":return reviewBranchSupport(db,user,p);
 case "manager_invite_support_drivers":return inviteSupportDrivers(db,user,p);
 case "manager_cancel_support_invitation":return cancelSupportInvitation(db,user,p);
 case "manager_closeout_day":return closeoutDay(db,user,p);
 default:{
  const result=await executeShoppingMissionRpc(env,user,name,p);
  let courierUserId=user?.role==="courier"?user.id:null;
  if(name==="manager_create_shopping_mission")courierUserId=String(p.p_courier_id||"");
  else if(!courierUserId&&p.p_mission_id){const mission=await one(db,"SELECT courier_id FROM shopping_missions WHERE id=?",String(p.p_mission_id));courierUserId=mission?.courier_id||null;}
  if(courierUserId){const driver=await one(db,"SELECT id FROM drivers WHERE user_id=? AND is_active=1",courierUserId);if(driver)await syncDriverStatus(db,driver.id);}
  return result;
 }
 }
}
export async function handleRpc(request,env,user){
 try{const b=await request.json();const p=b.params&&typeof b.params==="object"&&!Array.isArray(b.params)?b.params:{};const data=await executeRpc(env,user,String(b.name||""),p);return Response.json({data,error:null});}
 catch(e){const message=String(e?.message||"خطای داخلی سرویس.");const status=/فقط مدیر|فقط حساب پیک|دسترسی|مدیر شعبه/.test(message)?403:400;return Response.json({data:null,error:{message}},{status});}
}
