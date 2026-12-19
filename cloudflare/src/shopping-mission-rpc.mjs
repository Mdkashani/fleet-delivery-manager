import { validateMissionDraft, validateFare, transitionMission, canCourierTakeShoppingMission } from "./sales-missions.mjs";

const now = () => new Date().toISOString();
const id = () => crypto.randomUUID();
const one = (db, sql, ...p) => db.prepare(sql).bind(...p).first();
const batch = (db, rows) => db.batch(rows.map(([sql,...p]) => db.prepare(sql).bind(...p)));
const isGlobal = user => user?.role === "admin" || user?.access_scope === "global";
const isManager = user => !!user && ["admin","manager"].includes(user.role);
async function canManageBranch(db,user,branchId) {
  if (!isManager(user) || !branchId) return false;
  if (isGlobal(user) || user.branch_id === branchId) return true;
  return !!(await one(db,"SELECT 1 AS ok FROM branch_manager_members WHERE user_id=? AND branch_id=? AND is_active=1 LIMIT 1",user.id,branchId));
}
function requireCourier(user) {
  if (!user || user.role !== "courier" || !user.driver_id) throw new Error("این عملیات فقط برای حساب فعال پیک مجاز است.");
}
function requireManager(user) {
  if (!isManager(user)) throw new Error("فقط مدیر مجاز به اجرای این عملیات است.");
}
async function appendEvent(db,missionId,actorId,eventType,eventData={}) {
  const eventKey = "shopping-mission:"+missionId+":"+eventType+":"+id();
  await db.prepare("INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) VALUES (?,?,?,?,?,?)")
    .bind(id(),missionId,actorId,eventType,eventKey,JSON.stringify(eventData)).run();
}
async function ownedMission(db,user,missionId) {
  const mission = await one(db,"SELECT * FROM shopping_missions WHERE id=?",missionId);
  if (!mission) throw new Error("مأموریت فروشگاهی پیدا نشد.");
  if (user.role === "courier" && mission.courier_id !== user.id) throw new Error("این مأموریت متعلق به حساب شما نیست.");
  if (isManager(user) && !await canManageBranch(db,user,mission.branch_id)) throw new Error("دسترسی این شعبه را ندارید.");
  return mission;
}

async function createMission(db,user,p) {
  requireManager(user);
  const draft = validateMissionDraft({
    courier_id:p.p_courier_id,branch_id:p.p_branch_id,destination:p.p_destination,
    description:p.p_description,scheduled_at:p.p_scheduled_at,
    destination_latitude:p.p_destination_latitude,destination_longitude:p.p_destination_longitude
  });
  if (!draft.ok) throw new Error(draft.error);
  const d = draft.data;
  if (!await canManageBranch(db,user,d.branchId)) throw new Error("دسترسی ایجاد مأموریت در این شعبه را ندارید.");
  const courier = await one(db,"SELECT id,home_branch_id,is_active FROM drivers WHERE user_id=? AND is_active=1",d.courierId);
  if (!courier || courier.home_branch_id !== d.branchId) throw new Error("پیک فعال باید متعلق به شعبه انتخاب‌شده باشد.");
  const missionId=id(), timestamp=now();
  const code="SM-"+timestamp.slice(0,10).replace(/-/g,"")+"-"+missionId.slice(0,6).toUpperCase();
  const rows=await batch(db,[
    ["INSERT INTO shopping_missions (id,mission_code,branch_id,courier_id,created_by,destination,description,destination_latitude,destination_longitude,scheduled_at,status,created_at,updated_at) VALUES (?,?,?,?,?,?,?,?,?,?,'awaiting_fare',?,?)",
      missionId,code,d.branchId,d.courierId,user.id,d.destination,d.description,d.lat,d.lng,d.scheduledAt,timestamp,timestamp],
    ["INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) VALUES (?,?,?,'created',?,?)",
      id(),missionId,user.id,"shopping-mission:"+missionId+":created",JSON.stringify({branch_id:d.branchId,courier_id:d.courierId,mission_code:code})]
  ]);
  if (rows[0]?.meta?.changes!==1) throw new Error("ایجاد مأموریت فروشگاهی انجام نشد.");
  return missionId;
}
async function requestFare(db,user,p) {
  requireCourier(user);
  const mission=await ownedMission(db,user,String(p.p_mission_id||""));
  const transition=transitionMission({action:"request_fare",status:mission.status,role:user.role});
  if (transition.idempotent) return null;
  const timestamp=now();
  const rows=await batch(db,[
    ["UPDATE shopping_missions SET status=?,fare_requested_at=?,updated_at=? WHERE id=? AND courier_id=? AND status='awaiting_fare'",transition.nextStatus,timestamp,timestamp,mission.id,user.id],
    ["INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) SELECT ?,?,?,?, ?,? WHERE EXISTS(SELECT 1 FROM shopping_missions WHERE id=? AND status='fare_requested' AND fare_requested_at=?)",
      id(),mission.id,user.id,transition.eventType,"shopping-mission:"+mission.id+":fare-request:"+timestamp,JSON.stringify({requested_at:timestamp}),mission.id,timestamp]
  ]);
  if (rows[0]?.meta?.changes!==1) throw new Error("درخواست استعلام کرایه ثبت نشد.");
  return null;
}
async function setFare(db,user,p) {
  requireManager(user);
  const mission=await ownedMission(db,user,String(p.p_mission_id||""));
  const fare=validateFare(p.p_fare_toman);
  if (!fare.ok || fare.fare===0) throw new Error(fare.error || "کرایه باید بیشتر از صفر باشد.");
  const transition=transitionMission({action:"set_fare",status:mission.status,role:user.role});
  const timestamp=now();
  const rows=await batch(db,[
    ["UPDATE shopping_missions SET fare_toman=?,status=?,fare_set_by=?,fare_set_at=?,updated_at=? WHERE id=? AND status=?",
      fare.fare,transition.nextStatus,user.id,timestamp,timestamp,mission.id,mission.status],
    ["INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) SELECT ?,?,?,?,?,? WHERE EXISTS(SELECT 1 FROM shopping_missions WHERE id=? AND status='offered' AND fare_set_at=?)",
      id(),mission.id,user.id,transition.eventType,"shopping-mission:"+mission.id+":"+transition.eventType+":"+timestamp,JSON.stringify({fare_toman:fare.fare}),mission.id,timestamp]
  ]);
  if (rows[0]?.meta?.changes!==1) throw new Error("ثبت کرایه مأموریت انجام نشد.");
  return null;
}
async function respondMission(db,user,p) {
  requireCourier(user);
  const mission=await ownedMission(db,user,String(p.p_mission_id||""));
  const accept=p.p_accept===true;
  const transition=transitionMission({action:"respond",status:mission.status,role:user.role,accept});
  if(accept){
    const driver=await one(db,"SELECT id FROM drivers WHERE user_id=? AND is_active=1",user.id);
    const activeAssignment=driver?await one(db,"SELECT id FROM assignments WHERE driver_id=? AND status IN ('offered','accepted','in_progress','returning') LIMIT 1",driver.id):null;
    const otherMission=await one(db,"SELECT id FROM shopping_missions WHERE courier_id=? AND id<>? AND status IN ('accepted','in_progress') LIMIT 1",user.id,mission.id);
    if(!canCourierTakeShoppingMission({hasActiveAssignment:!!activeAssignment,hasOtherActiveMission:!!otherMission}))throw new Error("تا تعیین تکلیف مأموریت فعال قبلی، پذیرش سفر فروشگاهی جدید مجاز نیست.");
  }
  const timestamp=now();
  const rows=await batch(db,[
    ["UPDATE shopping_missions SET status=?,accepted_at=CASE WHEN ?='accepted' THEN ? ELSE accepted_at END,updated_at=? WHERE id=? AND courier_id=? AND status='offered'",
      transition.nextStatus,transition.nextStatus,timestamp,timestamp,mission.id,user.id],
    ["INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) SELECT ?,?,?,?,?,? WHERE EXISTS(SELECT 1 FROM shopping_missions WHERE id=? AND status=?)",
      id(),mission.id,user.id,transition.eventType,"shopping-mission:"+mission.id+":"+transition.eventType+":"+timestamp,JSON.stringify({accepted:accept}),mission.id,transition.nextStatus]
  ]);
  if (rows[0]?.meta?.changes!==1) throw new Error("پاسخ مأموریت فروشگاهی ثبت نشد.");
  return null;
}
async function startMission(db,user,p) {
  requireCourier(user);
  const mission=await ownedMission(db,user,String(p.p_mission_id||""));
  const transition=transitionMission({action:"start",status:mission.status,role:user.role});
  const driver=await one(db,"SELECT id FROM drivers WHERE user_id=? AND is_active=1",user.id);
  if (!driver || !await one(db,"SELECT id FROM shifts WHERE driver_id=? AND status='active' LIMIT 1",driver.id)) throw new Error("برای شروع مأموریت باید شیفت فعال داشته باشید.");
  const activeAssignment=await one(db,"SELECT id FROM assignments WHERE driver_id=? AND status IN ('offered','accepted','in_progress','returning') LIMIT 1",driver.id);
  const otherMission=await one(db,"SELECT id FROM shopping_missions WHERE courier_id=? AND id<>? AND status IN ('accepted','in_progress') LIMIT 1",user.id,mission.id);
  if(!canCourierTakeShoppingMission({hasActiveAssignment:!!activeAssignment,hasOtherActiveMission:!!otherMission}))throw new Error("برای شروع سفر فروشگاهی ابتدا مأموریت فعال قبلی را تعیین تکلیف کنید.");
  const timestamp=now();
  const rows=await batch(db,[
    ["UPDATE shopping_missions SET status=?,started_at=?,updated_at=? WHERE id=? AND courier_id=? AND status='accepted'",transition.nextStatus,timestamp,timestamp,mission.id,user.id],
    ["INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) SELECT ?,?,?,?,?,? WHERE EXISTS(SELECT 1 FROM shopping_missions WHERE id=? AND status='in_progress' AND started_at=?)",
      id(),mission.id,user.id,transition.eventType,"shopping-mission:"+mission.id+":started:"+timestamp,JSON.stringify({started_at:timestamp}),mission.id,timestamp]
  ]);
  if (rows[0]?.meta?.changes!==1) throw new Error("شروع مأموریت فروشگاهی ثبت نشد.");
  return null;
}
async function completeMission(db,user,p) {
  requireCourier(user);
  const mission=await ownedMission(db,user,String(p.p_mission_id||""));
  const transition=transitionMission({action:"complete",status:mission.status,role:user.role});
  if (transition.idempotent) return null;
  if (!Number.isSafeInteger(mission.fare_toman) || mission.fare_toman<=0) throw new Error("کرایه معتبر برای ثبت درآمد وجود ندارد.");
  const timestamp=now(),eventId=id(),ledgerId=id();
  const rows=await batch(db,[
    ["UPDATE shopping_missions SET status='completed',completed_at=?,updated_at=? WHERE id=? AND courier_id=? AND status='in_progress'",timestamp,timestamp,mission.id,user.id],
    ["INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) SELECT ?,?,?, 'completed',?,? WHERE EXISTS(SELECT 1 FROM shopping_missions WHERE id=? AND status='completed' AND completed_at=?)",
      eventId,mission.id,user.id,"shopping-mission:"+mission.id+":completed",JSON.stringify({fare_toman:mission.fare_toman}),mission.id,timestamp],
    ["INSERT INTO ledger_entries (id,courier_id,entry_type,amount_toman,balance_delta_toman,source_type,source_id,description,actor_user_id) SELECT ?,?,'shopping_mission_fare',?,?,'shopping_mission',?,'کرایه سفر فروشگاهی',? WHERE EXISTS(SELECT 1 FROM shopping_missions WHERE id=? AND status='completed' AND completed_at=?) ON CONFLICT(source_type,source_id,entry_type) DO NOTHING",
      ledgerId,user.id,mission.fare_toman,mission.fare_toman,mission.id,user.id,mission.id,timestamp]
  ]);
  if (rows[0]?.meta?.changes!==1) {
    const current=await one(db,"SELECT status FROM shopping_missions WHERE id=?",mission.id);
    if (current?.status==="completed") return null;
    throw new Error("تکمیل مأموریت فروشگاهی ثبت نشد.");
  }
  return null;
}
async function cancelMission(db,user,p) {
  requireManager(user);
  const mission=await ownedMission(db,user,String(p.p_mission_id||""));
  const transition=transitionMission({action:"cancel",status:mission.status,role:user.role});
  const timestamp=now();
  const rows=await batch(db,[
    ["UPDATE shopping_missions SET status=?,cancelled_at=?,updated_at=? WHERE id=? AND status=?",transition.nextStatus,timestamp,timestamp,mission.id,mission.status],
    ["INSERT INTO shopping_mission_events (id,mission_id,actor_user_id,event_type,event_key,event_data_json) SELECT ?,?,?,?,?,? WHERE EXISTS(SELECT 1 FROM shopping_missions WHERE id=? AND status='cancelled' AND cancelled_at=?)",
      id(),mission.id,user.id,transition.eventType,"shopping-mission:"+mission.id+":cancelled:"+timestamp,JSON.stringify({cancelled_at:timestamp}),mission.id,timestamp]
  ]);
  if (rows[0]?.meta?.changes!==1) throw new Error("لغو مأموریت فروشگاهی ثبت نشد.");
  return null;
}

export async function executeShoppingMissionRpc(env,user,name,p={}) {
  const db=env.DB;
  switch(name) {
    case "manager_create_shopping_mission": return createMission(db,user,p);
    case "driver_request_shopping_mission_fare": return requestFare(db,user,p);
    case "manager_set_shopping_mission_fare": return setFare(db,user,p);
    case "driver_respond_shopping_mission": return respondMission(db,user,p);
    case "driver_start_shopping_mission": return startMission(db,user,p);
    case "driver_complete_shopping_mission": return completeMission(db,user,p);
    case "manager_cancel_shopping_mission": return cancelMission(db,user,p);
    default: throw new Error("عملیات مأموریت فروشگاهی پشتیبانی نمی‌شود.");
  }
}
