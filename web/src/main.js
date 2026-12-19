import { createCloudflareClient } from './cloudflare-client.js';
import './style.css';

const env = import.meta.env;
const cloudflareApiUrl = env.VITE_CLOUDFLARE_API_URL || 'https://peyk-api-staging.mostafa-d-kashani.workers.dev';
const db = createCloudflareClient(cloudflareApiUrl);

const state = {
  currentUser: null,
  drivers: [], branches: [], profiles: [], branchManagers: [], supportRequests: [], supportInvites: [], customers: [], orders: [], jobs: [], earnings: [], alerts: [], vehicles: [], rates: [],
  locations: [], gpsBridgeStatus: 'unknown', shifts: [], shiftHistory: [], settlements: [], shoppingMissions: [], attendanceMonth: new Date().getFullYear()+'-'+String(new Date().getMonth()+1).padStart(2,'0'), tab: 'overview', activeBranchId: null, error: '', busy: false, filters: { q: '' }
};
const $ = s => document.querySelector(s);
const money = n => new Intl.NumberFormat('fa-IR').format(Number(n || 0)) + ' تومان';
const num = n => new Intl.NumberFormat('fa-IR').format(Number(n || 0));
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const status = {
  offline:'آفلاین', present:'حاضر', available:'آزاد', assigned:'دارای مأموریت',
  delivering:'در حال تحویل', returning:'در حال بازگشت', gps_stale:'GPS قدیمی',
  ready:'آماده تخصیص', in_delivery:'در حال ارسال', delivered:'تحویل‌شده',
  cancelled:'لغوشده', draft:'پیش‌نویس', offered:'پیشنهادشده', accepted:'پذیرفته‌شده',
  in_progress:'در حال انجام', completed:'تکمیل‌شده', pending:'در انتظار', approved:'تأیید مدیر مقصد', rejected:'ردشده', fulfilled:'انجام‌شده', invited:'دعوت‌شده',
  arrived:'رسیده', failed:'ناموفق', skipped:'ردشده', open:'باز',
  reviewing:'در حال بررسی', dismissed:'ردشده', confirmed:'تأییدشده',
  needs_driver_note:'نیازمند توضیح پیک'
};
const notice = (message, bad = false) => {
  let el = $('#notice');
  if (!el) { el = document.createElement('div'); el.id = 'notice'; document.body.append(el); }
  el.textContent = message;
  el.className = bad ? 'notice bad' : 'notice';
  el.hidden = false;
  window.clearTimeout(notice.timer);
  notice.timer = window.setTimeout(() => { el.hidden = true; }, 4500);
};
async function login() {
  $('#app').innerHTML = `
    <main class="login-page">
      <section class="login" aria-labelledby="login-title">
        <div class="login-brand">
          <img class="brand-mark" src="/fleet-mark.svg" alt="نشان محمد ششم">
          <span class="login-kicker">PEYK · OPERATIONS</span>
        </div>
        <h1 id="login-title">ورود به سامانه پیک</h1>
        <p class="login-subtitle">پنل یکپارچه مدیریت ناوگان محمد ششم</p>
        <div class="login-role-hints" aria-label="راهنمای شناسه ورود">
          <span><b>پیک</b> شماره موبایل</span>
          <span><b>مسئول شعبه</b> نام و نام خانوادگی</span>
          <span><b>مدیر</b> نام و نام خانوادگی</span>
        </div>
        <form id="login" novalidate>
          <label for="login-username">نام کاربری یا شماره موبایل</label>
          <input id="login-username" name="username" type="text" autocomplete="username" autocapitalize="none" placeholder="شناسه ورود خود را وارد کنید" required>
          <label for="login-password">رمز عبور</label>
          <div class="password-field">
            <input id="login-password" name="password" type="password" autocomplete="current-password" placeholder="رمز عبور" required>
            <button type="button" class="password-toggle" id="toggle-password" aria-label="نمایش رمز عبور" aria-pressed="false">نمایش</button>
          </div>
          <small id="err" class="login-error" role="alert" aria-live="polite"></small>
          <button class="login-submit" type="submit"><span>ورود به سامانه</span><span aria-hidden="true">←</span></button>
        </form>
        <p class="login-footnote">دسترسی شما بر اساس نقش و شعبه تعریف‌شده در سامانه تعیین می‌شود.</p>
        <details id="bootstrap-box" class="bootstrap-box" hidden>
          <summary>راه‌اندازی مدیر کل اولیه</summary>
          <form id="bootstrap-form">
            <label>کلید یک‌بارمصرف راه‌اندازی<input name="secret" type="password" autocomplete="off" required></label>
            <label>نام و نام خانوادگی مدیر<input name="display_name" type="text" autocomplete="name" required></label>
            <label>شماره موبایل (اختیاری)<input name="phone" type="tel" inputmode="numeric"></label>
            <p class="muted">شناسه ورود نام و نام خانوادگی است؛ رمز اولیه ثابت: 7710</p>
            <button type="submit">ایجاد مدیر کل</button>
            <small id="bootstrap-error" role="alert"></small>
          </form>
        </details>
      </section>
      <aside class="login-aside" aria-hidden="true">
        <div class="login-aside-mark">۰۱</div>
        <div><span>FLEET CONTROL CENTER</span><h2>از یک نقطه،<br>تمام عملیات.</h2><p>مدیریت شیفت، اعزام، موقعیت ناوگان و تسویه در یک محیط یکپارچه.</p></div>
        <div class="login-aside-bottom">MOHAMMAD SHISHAM · PEYK</div>
      </aside>
    </main>`;
  const status = await db.auth.getBootstrapStatus();
  if (status.data?.available) $('#bootstrap-box').hidden = false;
  $('#toggle-password').onclick = () => {
    const field = $('#login-password');
    const visible = field.type === 'password';
    field.type = visible ? 'text' : 'password';
    $('#toggle-password').textContent = visible ? 'پنهان' : 'نمایش';
    $('#toggle-password').setAttribute('aria-label', visible ? 'پنهان‌کردن رمز عبور' : 'نمایش رمز عبور');
    $('#toggle-password').setAttribute('aria-pressed', String(visible));
  };
  $('#login').onsubmit = async e => {
    e.preventDefault();
    const f = new FormData(e.target);
    const submit = e.target.querySelector('button[type="submit"]');
    submit.disabled = true;
    submit.innerHTML = '<span class="login-spinner" aria-hidden="true"></span><span>در حال بررسی اطلاعات…</span>';
    $('#err').textContent = '';
    try {
      const result = await db.auth.signInWithPassword({ username: f.get('username'), password: f.get('password') });
      if (result.error) $('#err').textContent = result.error.message;
      else start();
    } catch (error) {
      $('#err').textContent = error?.message || 'ورود انجام نشد. دوباره تلاش کنید.';
    } finally {
      submit.disabled = false;
      submit.innerHTML = '<span>ورود به سامانه</span><span aria-hidden="true">←</span>';
    }
  };
  $('#bootstrap-form').onsubmit = async e => {
    e.preventDefault();
    const f = new FormData(e.target);
    const result = await db.auth.bootstrapManager({
      secret: f.get('secret'),
      phone: f.get('phone'),
      display_name: f.get('display_name')
    });
    if (result.error) {
      $('#bootstrap-error').textContent = result.error.message;
    } else {
      $('#bootstrap-error').textContent = 'مدیر کل ایجاد شد. شناسه ورود: ' + String(f.get('display_name')||'').trim() + ' · رمز اولیه: 7710. اکنون وارد شوید.';
      $('#bootstrap-box').open = false;
      $('#bootstrap-form').reset();
    }
  };
}
function shell() {
  $('#app').innerHTML = '<div class="layout"><aside><div class="brand-lockup"><img src="/fleet-mark.svg" alt=""><div><h2>محمد ششم، پیک</h2><small>سامانه عملیات توزیع</small></div></div><nav><button data-tab="overview">نمای کلی</button><button data-tab="drivers">پیک‌ها</button><button data-tab="customers">مشتریان</button><button data-tab="orders">سفارش‌ها</button><button data-tab="assignments">مأموریت‌ها</button><button data-tab="routes">مسیر و هشدار</button><button data-tab="vehicles">وسایل نقلیه</button><button data-tab="rates">تعرفه مسیر</button><button data-tab="reports">گزارش‌ها</button><button data-tab="earnings">کرایه و انعام</button><button data-tab="shopping">سفر فروشگاهی</button></nav><button id="logout">خروج</button></aside><main><header><div class="page-brand"><img src="/fleet-mark.svg" alt="نشان محمد ششم"><div><small class="eyebrow">FLEET CONTROL CENTER</small><h1 id="title">نمای کلی عملیات</h1></div></div><div class="header-actions"><label class="branch-context">شعبه این سیستم<select id="branch-context" aria-label="شعبه عملیاتی"></select></label><span class="connection">● اتصال پنل</span></div></header><div id="notice" class="notice" hidden></div><section id="view" aria-live="polite"></section></main></div>';
  document.querySelectorAll('[data-tab]').forEach(b => b.onclick = () => { state.tab = b.dataset.tab; render(); });
  $('#logout').onclick = async () => { await db.auth.signOut(); login(); };
}
async function load() {
  state.error = '';
  const queries = await Promise.all([
    db.from('drivers').select('id,user_id,full_name,phone,employee_code,notes,operational_status,is_active,home_branch_id,dispatch_rank,last_dispatch_at,created_at,branches(name,code)').order('full_name'),
    db.from('branches').select('id,code,name,phone,address,latitude,longitude,radius_m,maps_url,is_active,dispatch_enabled').eq('is_active',true).order('name'),
    db.from('profiles').select('id,full_name,phone,role,is_active').eq('is_active',true).order('full_name'),
    db.from('branch_manager_members').select('branch_id,user_id,is_active,assigned_at,branches(name)').order('assigned_at',{ascending:false}),
    db.from('customers').select('id,full_name,phone,address,lat,lng,notes,created_at').order('created_at',{ascending:false}).limit(500),
    db.from('orders').select('id,order_number,customer_id,package_count,delivery_notes,time_window_start,time_window_end,status,serving_branch_id,created_at,customers(full_name,phone,address)').order('created_at',{ascending:false}).limit(500),
    db.from('assignments').select('id,driver_id,dispatch_branch_id,shift_id,vehicle_id,status,vehicle_change_requested,vehicle_change_note,cargo_weight_kg,cargo_volume_l,cargo_notes,route_distance_m,route_eta_seconds,accepted_at,started_at,returned_at,completed_at,created_at,drivers(id,full_name,phone,home_branch_id),vehicles(vehicle_type,plate_number,label),assignment_stops(id,order_id,stop_order,status,arrived_at,delivered_at,failure_reason,orders(order_number,package_count,customers(full_name,address,phone,lat,lng)))').order('created_at',{ascending:false}).limit(300),
    db.from('route_earnings').select('id,assignment_id,driver_id,route_code,rate_snapshot_toman,final_amount_toman,tip_toman,approved,entered_at,entered_by').order('entered_at',{ascending:false}).limit(300),
    db.from('route_alerts').select('id,assignment_id,driver_id,alert_type,deviation_m,stopped_seconds,lat,lng,details,status,reviewer_note,created_at,drivers(full_name)').order('created_at',{ascending:false}).limit(200),
    (async () => {
      const {data:{session}} = await db.auth.getSession();
      if (!session?.access_token) return {data:[],error:{message:'نشست مدیر برای دریافت GPS در دسترس نیست.'}};
      try {
        const response = await fetch(cloudflareApiUrl + '/locations/history', {
          headers: {Authorization:'Bearer ' + session.access_token}
        });
        const payload = await response.json();
        if (!response.ok) throw new Error(payload.error || 'دریافت تاریخچه GPS از Cloudflare ناموفق بود.');
        state.gpsBridgeStatus = 'cloudflare';
        return {data:Array.isArray(payload.locations) ? payload.locations : [],error:null};
      } catch (error) {
        state.gpsBridgeStatus = 'unavailable';
        return {data:[],error:null};
      }
    })(),
    db.from('vehicles').select('id,driver_id,vehicle_type,plate_number,label,is_active').order('plate_number'),
    db.from('driver_route_rates').select('id,driver_id,route_code,amount_toman,valid_from,valid_until,created_at').order('valid_from',{ascending:false}),
    db.from('shifts').select('id,driver_id,vehicle_id,branch_id,started_at,status').eq('status','active'),
    db.from('shifts').select('id,driver_id,branch_id,started_at,ended_at,status,checkin_lat,checkin_lng,checkout_lat,checkout_lng,drivers(full_name)').order('started_at',{ascending:false}).limit(3000),
    db.from('daily_settlement_summary').select('id,settlement_date,driver_id,assignment_count,stop_count,package_count,fare_total_toman,tip_total_toman,total_toman,shopping_mission_count,shopping_mission_total_toman,settled_at,drivers(full_name)').order('settled_at',{ascending:false}).limit(100),
    db.from('branch_support_requests').select('id,source_branch_id,target_branch_id,order_id,requested_driver_count,cargo_description,vehicle_type,status,review_note,review_reason_code,created_at,reviewed_at').order('created_at',{ascending:false}).limit(100),
    db.from('branch_support_request_drivers').select('id,request_id,driver_id,status,invited_at,responded_at').order('invited_at',{ascending:false}).limit(200),
    db.from('shopping_missions').select('id,mission_code,branch_id,courier_id,destination,description,scheduled_at,fare_toman,status,created_at,completed_at,profiles(full_name,phone)').order('created_at',{ascending:false}).limit(300)
  ]);
  const failed = queries.find(q => q.error);
  if (failed) { state.error = failed.error.message; return; }
  [state.drivers,state.branches,state.profiles,state.branchManagers,state.customers,state.orders,state.jobs,state.earnings,state.alerts,state.locations,state.vehicles,state.rates,state.shifts,state.shiftHistory,state.settlements,state.supportRequests,state.supportInvites,state.shoppingMissions] = queries.map(q => q.data || []);
  const preferredBranch = state.branches.find(b => b.id === state.activeBranchId)
    || state.branches.find(b => b.id === localStorage.getItem('fleet-active-branch'))
    || state.branches.find(b => b.code === 'branch_1')
    || state.branches[0];
  state.activeBranchId = preferredBranch?.id || null;
}
const activeStatuses = ['present','available','assigned','delivering','returning'];
const openJobs = () => state.jobs.filter(a => ['offered','accepted','in_progress','returning'].includes(a.status));
function button(label, action, cls='') { return '<button type="button" class="'+cls+'" data-action="'+action+'">'+label+'</button>'; }
function table(headers, rows, empty='موردی برای نمایش وجود ندارد.') {
  return '<div class="table-wrap"><table><thead><tr>'+headers.map(h=>'<th>'+h+'</th>').join('')+'</tr></thead><tbody>'+(rows || []).join('')+'</tbody></table>'+(rows.length ? '' : '<p class="empty">'+empty+'</p>')+'</div>';
}
function searchBox(placeholder='جست‌وجو...') { return '<input class="search" id="search" placeholder="'+placeholder+'" value="'+esc(state.filters.q)+'">'; }
function stat(label,value) { return '<article><small>'+label+'</small><b>'+value+'</b></article>'; }
function driverRows() {
  const q=state.filters.q.trim().toLowerCase();
  return state.drivers.filter(d=>!q || [d.full_name,d.phone,d.employee_code].some(v=>String(v||'').toLowerCase().includes(q))).map(d=>'<tr><td><b>'+esc(d.full_name)+'</b><small>'+esc(d.employee_code||'بدون کد')+'</small></td><td>'+esc(d.branches?.name||'شعبه تعیین‌نشده')+'</td><td>'+esc(d.phone||'—')+'</td><td>'+(d.user_id?'<span class="ok">متصل</span>':'<span class="muted">بدون حساب</span>')+'</td><td>'+esc(status[d.operational_status]||d.operational_status)+'</td><td>'+(d.is_active?'فعال':'غیرفعال')+'</td><td>'+state.jobs.filter(a=>a.driver_id===d.id && !['completed','cancelled'].includes(a.status)).length+'</td><td>'+button('ویرایش','edit-driver:'+d.id)+'</td></tr>');
}
function customerRows() {
  const q=state.filters.q.trim().toLowerCase();
  return state.customers.filter(c=>!q || [c.full_name,c.phone,c.address].some(v=>String(v||'').toLowerCase().includes(q))).map(c=>'<tr><td><b>'+esc(c.full_name)+'</b></td><td>'+esc(c.phone||'—')+'</td><td>'+esc(c.address)+'</td><td>'+state.orders.filter(o=>o.customer_id===c.id).length+'</td><td>'+button('ویرایش','edit-customer:'+c.id)+'</td></tr>');
}
function orderRows() {
  const q=state.filters.q.trim().toLowerCase();
  return state.orders.filter(o=>!q || [o.order_number,o.customers?.full_name,o.customers?.phone].some(v=>String(v||'').toLowerCase().includes(q))).map(o=>'<tr><td><b>'+esc(o.order_number)+'</b></td><td>'+esc(o.customers?.full_name||'—')+'<small>'+esc(o.customers?.phone||'')+'</small></td><td>'+num(o.package_count)+'</td><td>'+esc(status[o.status]||o.status)+'</td><td>'+esc(o.time_window_start?new Date(o.time_window_start).toLocaleString('fa-IR'):'—')+'</td><td>'+button('ویرایش','edit-order:'+o.id)+'</td></tr>');
}
function assignmentRows() {
  return state.jobs.map(a=>{
    const support=a.drivers?.home_branch_id&&a.dispatch_branch_id&&a.drivers.home_branch_id!==a.dispatch_branch_id;
    const flags=(support?'<small>پشتیبانی بین‌شعبه‌ای</small>':'')+(a.vehicle_change_requested?'<small>درخواست تغییر وسیله</small>':'');
    return '<tr><td>'+esc(a.id.slice(0,8))+'</td><td>'+esc(a.drivers?.full_name||'—')+'</td><td>'+esc(vehicleLabel(a.vehicles?.vehicle_type))+'</td><td>'+esc(status[a.status]||a.status)+flags+'</td><td>'+num((a.assignment_stops||[]).length)+'</td><td>'+num((a.assignment_stops||[]).filter(s=>s.status==='delivered').length)+'</td><td>'+etaLabel(a)+'</td><td>'+button('جزئیات','show-job:'+a.id)+'</td></tr>';
  });
}
function vehicleLabel(type) { return ({motorcycle:'موتور',pickup:'وانت',van:'ون',other:'سایر'})[type]||'تعیین‌نشده'; }
function etaLabel(a) { if(!a.route_eta_seconds||!a.started_at)return '—'; return new Date(new Date(a.started_at).getTime()+a.route_eta_seconds*1000).toLocaleTimeString('fa-IR',{hour:'2-digit',minute:'2-digit'}); }
function hasCoordinates(lat,lng) { return lat!==null&&lat!==undefined&&String(lat).trim()!==''&&lng!==null&&lng!==undefined&&String(lng).trim()!==''&&Number.isFinite(Number(lat))&&Number.isFinite(Number(lng)); }
function serverReceivedAt(p) { const value=p?.received_at;const timestamp=value?Date.parse(value):NaN;return Number.isFinite(timestamp)?timestamp:null; }
function latestPings() { return state.locations.reduce((m,p)=>{const at=serverReceivedAt(p);if(at===null)return m;const previous=m[p.driver_id]?serverReceivedAt(m[p.driver_id]):-1;if(!m[p.driver_id]||at>previous)m[p.driver_id]=p;return m;},{}); }
function gpsFreshness(p) { if(!p)return 'بدون داده GPS';const received=serverReceivedAt(p);if(received===null)return 'بدون زمان دریافت سرور';const age=Math.max(0,(Date.now()-received)/1000);return age<=90?'تازه':age<=300?'با تأخیر':'قدیمی'; }
function fleetMapView() { const source=state.gpsBridgeStatus==='cloudflare'?'دریافت موقعیت از Cloudflare D1':state.gpsBridgeStatus==='unavailable'?'سرویس GPS موقتاً در دسترس نیست':'در انتظار اتصال GPS'; return '<div class="panel"><div class="panel-heading"><h2>نقشه زنده ناوگان</h2><span class="muted">'+esc(source)+' · موقعیت بر اساس آخرین GPS دریافتی</span></div><div id="fleet-map" class="fleet-map"></div><div class="map-legend"><span><i class="dot motor"></i> موتور</span><span><i class="dot pickup"></i> وانت</span><span><i class="dot unknown"></i> وسیله نامشخص</span></div></div>'; }
function initFleetMap() {
  const node=$('#fleet-map');if(!node||!window.L)return;
  const previousView=state.map?{center:state.map.getCenter(),zoom:state.map.getZoom()}:null;
  if(state.map){state.map.remove();state.map=null;}
  const branch=state.branches.find(b=>b.id===state.activeBranchId);
  const center=branch&&hasCoordinates(branch.latitude,branch.longitude)
    ?[Number(branch.latitude),Number(branch.longitude)]:[32,53];
  const map=window.L.map(node,{zoomControl:true,scrollWheelZoom:false}).setView(center,branch?.latitude?12:5);
  window.L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png',{maxZoom:19,attribution:'&copy; OpenStreetMap'}).addTo(map);
  const latest=latestPings(),bounds=[],tracks={};
  state.branches.filter(b=>hasCoordinates(b.latitude,b.longitude)).forEach(b=>{
    const point=[Number(b.latitude),Number(b.longitude)],radius=Number(b.radius_m)||180;
    window.L.circle(point,{radius,color:'#c91f32',weight:2,fillColor:'#c91f32',fillOpacity:.07}).addTo(map)
      .bindPopup('<b>'+esc(b.name)+'</b><br>محدوده اعلام حضور · '+num(radius)+' متر');
    window.L.marker(point).addTo(map).bindPopup('<b>'+esc(b.name)+'</b><br>'+(b.dispatch_enabled?'اعزام فعال':'اعزام متوقف'));
    bounds.push(point);
  });
  state.locations.forEach(p=>{
    if(!hasCoordinates(p.lat,p.lng))return;
    const key=(p.driver_id||'')+':'+(p.shift_id||'unknown');
    (tracks[key]??=[]).push(p);
  });
  Object.values(tracks).forEach(points=>{
    points.sort((a,b)=>new Date(a.recorded_at)-new Date(b.recorded_at));
    if(points.length<2)return;
    const d=state.drivers.find(x=>x.id===points[0].driver_id);if(!d)return;
    const job=state.jobs.find(a=>a.driver_id===d.id&&['offered','accepted','in_progress','returning'].includes(a.status));
    const kind=job?.vehicles?.vehicle_type||state.vehicles.find(v=>v.driver_id===d.id&&v.is_active)?.vehicle_type||'other';
    const color=kind==='motorcycle'?'#dc2626':kind==='pickup'?'#111827':'#6b7280';
    const coords=points.map(p=>[Number(p.lat),Number(p.lng)]);
    const line=window.L.polyline(coords,{color,weight:3,opacity:.58,lineJoin:'round'}).addTo(map);
    line.bindPopup('<b>'+esc(d.full_name)+'</b><br>آخرین نقاط ثبت‌شده این شیفت · '+num(points.length)+' نقطه');
    bounds.push(...coords);
  });
  Object.values(latest).forEach(p=>{
    const d=state.drivers.find(x=>x.id===p.driver_id);if(!d||!hasCoordinates(p.lat,p.lng))return;
    const job=state.jobs.find(a=>a.driver_id===d.id&&['offered','accepted','in_progress','returning'].includes(a.status));
    const kind=job?.vehicles?.vehicle_type||state.vehicles.find(v=>v.driver_id===d.id&&v.is_active)?.vehicle_type||'other';
    const color=kind==='motorcycle'?'#dc2626':kind==='pickup'?'#111827':'#6b7280';
    const receivedAt=p.received_at;
    const ageSeconds=receivedAt?Math.max(0,(Date.now()-new Date(receivedAt).getTime())/1000):Infinity;
    const freshness=!receivedAt?'زمان دریافت سرور ثبت نشده':ageSeconds<=90?'GPS تازه':ageSeconds<=300?'GPS با تأخیر':'GPS قدیمی';
    const freshnessColor=ageSeconds<=90?color:'#6b7280';
    const accuracy=p.accuracy_m!==null&&p.accuracy_m!==undefined&&p.accuracy_m!==''&&Number.isFinite(Number(p.accuracy_m))?'دقت GPS: ±'+num(Math.round(Number(p.accuracy_m)))+' متر':'دقت GPS ثبت نشده';
    const marker=window.L.circleMarker([Number(p.lat),Number(p.lng)],{radius:9,color:'#fff',weight:2,fillColor:freshnessColor,fillOpacity:ageSeconds<=300?1:.55}).addTo(map);
    marker.bindPopup('<b>'+esc(d.full_name)+'</b><br>'+vehicleLabel(kind)+' · '+(job?'در مأموریت':'حاضر')+'<br><b>'+freshness+'</b><br>'+accuracy+'<br>آخرین دریافت سرور: '+(receivedAt?new Date(receivedAt).toLocaleString('fa-IR'):'ثبت نشده'));
    bounds.push([Number(p.lat),Number(p.lng)]);
  });
  state.jobs.filter(a=>['offered','accepted','in_progress','returning'].includes(a.status)).forEach(a=>(a.assignment_stops||[]).forEach(s=>{
    const customer=s.orders?.customers;if(!customer||!hasCoordinates(customer.lat,customer.lng))return;
    const marker=window.L.circleMarker([Number(customer.lat),Number(customer.lng)],{radius:7,color:'#c91f32',weight:2,fillColor:'#fff',fillOpacity:1}).addTo(map);
    marker.bindPopup('<b>'+esc(customer.full_name||'مشتری')+'</b><br>'+esc(a.drivers?.full_name||'پیک')+' · مقصد مأموریت');
    bounds.push([Number(customer.lat),Number(customer.lng)]);
  }));
  if(previousView)map.setView(previousView.center,previousView.zoom);else if(bounds.length)map.fitBounds(bounds,{padding:[35,35],maxZoom:14});
  state.map=map;setTimeout(()=>map.invalidateSize(),80);
}
function overview() {
  const today=new Date(); today.setHours(0,0,0,0);
  const todayOrders=state.orders.filter(o=>new Date(o.created_at)>=today);
  const todayDone=state.jobs.filter(a=>a.status==='completed' && new Date(a.completed_at||a.created_at)>=today);
  const latest=latestPings();
  const gpsIssues=state.drivers.filter(d=>d.is_active&&activeStatuses.includes(d.operational_status)&&gpsFreshness(latest[d.id])!=='تازه');
  return '<div class="stats">'+stat('کل پیک‌ها',num(state.drivers.length))+stat('پیک حاضر و فعال',num(state.drivers.filter(d=>d.is_active&&activeStatuses.includes(d.operational_status)).length))+stat('نیازمند بررسی GPS',num(gpsIssues.length))+stat('سفارش امروز',num(todayOrders.length))+stat('مأموریت باز',num(openJobs().length))+stat('تحویل تکمیل‌شده امروز',num(todayDone.length))+stat('هشدار باز',num(state.alerts.filter(a=>a.status==='open').length))+'</div><div class="panel"><h2>وضعیت ناوگان</h2>'+table(['پیک','تماس','وضعیت','وضعیت GPS','آخرین مختصات','آخرین دریافت سرور'],state.drivers.map(d=>{const p=latest[d.id];return '<tr><td>'+esc(d.full_name)+'</td><td>'+esc(d.phone||'—')+'</td><td>'+esc(status[d.operational_status]||d.operational_status)+'</td><td>'+esc(gpsFreshness(p))+'</td><td>'+(p?Number(p.lat).toFixed(5)+', '+Number(p.lng).toFixed(5):'داده‌ای نیست')+'</td><td>'+(p?p.received_at?new Date(p.received_at).toLocaleString('fa-IR'):'زمان دریافت سرور ثبت نشده':'—')+'</td></tr>';}))+'</div><div class="panel"><h2>مأموریت‌های در جریان</h2>'+table(['شناسه','پیک','وسیله','وضعیت','توقف','تحویل','بازگشت تقریبی','جزئیات'],assignmentRows().filter((r,i)=>openJobs().some(a=>a.id===state.jobs[i]?.id)).slice(0,12))+'</div><div class="panel"><div class="panel-heading"><h2>نقشه زنده ناوگان</h2><span class="muted">آخرین موقعیت GPS پیک‌ها</span></div><div id="fleet-map" class="fleet-map"></div><div class="map-legend"><span><i class="dot motor"></i> موتور</span><span><i class="dot pickup"></i> وانت</span></div></div>';
}
function driversView() {
  const managers=state.branchManagers.map(m=>{const p=state.profiles.find(x=>x.id===m.user_id);return '<tr><td>'+esc(p?.full_name||m.user_id.slice(0,8))+'</td><td>'+esc(p?.phone||'—')+'</td><td>'+esc(m.branches?.name||'—')+'</td><td>'+ (m.is_active?'فعال':'غیرفعال')+'</td><td>'+button(m.is_active?'غیرفعال‌کردن':'فعال‌کردن','toggle-branch-manager:'+m.branch_id+':'+m.user_id+':'+(!m.is_active))+'</td></tr>';});
  const branchRows=state.branches.map(b=>'<tr><td><b>'+esc(b.name)+'</b><small>'+(b.dispatch_enabled?'آماده اعزام':'اعزام غیرفعال')+'</small></td><td>'+esc(b.phone||'۱۸۹۹')+'</td><td>'+(b.latitude==null?'ثبت‌نشده':num(b.latitude.toFixed(6))+' , '+num(b.longitude.toFixed(6)))+'</td><td>'+num(b.radius_m)+' متر</td><td><label class="branch-dispatch-toggle"><input type="checkbox" data-branch-dispatch="'+b.id+'" '+(b.dispatch_enabled?'checked':'')+' aria-label="فعال‌سازی اعزام از '+esc(b.name)+'"><span>اعزام فعال</span></label> '+button('تنظیم مختصات','edit-branch:'+b.id)+'</td></tr>');
  const managerCreateButton=(state.currentUser?.role==='admin'||state.currentUser?.access_scope==='global')?button('ایجاد حساب مسئول شعبه','new-branch-manager'):'';
  return '<div class="toolbar"><div>'+searchBox('نام، شماره تماس یا کد پرسنلی')+'</div>'+button('ایجاد حساب پیک','new-driver','primary')+'</div><div class="panel"><h2>پرونده پیک‌ها</h2>'+table(['نام و کد','شعبه اصلی','شماره تماس','حساب اپ','وضعیت عملیاتی','وضعیت همکاری','مأموریت باز','عملیات'],driverRows())+'</div><div class="panel"><h2>شعبه‌ها و محدوده GPS</h2><p>تا زمان ثبت مختصات واقعی، اعلام حضور در شعبه و تشخیص نزدیک‌ترین شعبه مجاز نیست.</p>'+table(['شعبه و وضعیت اعزام','تلفن','مختصات','شعاع مجاز','عملیات'],branchRows)+'</div><div class="panel"><div class="toolbar"><h2>مدیران شعبه</h2>'+managerCreateButton+'</div><p>مدیر هر شعبه درخواست‌های پشتیبانی ورودی همان شعبه را تأیید یا رد می‌کند.</p>'+table(['نام مدیر','تماس','شعبه مسئول','وضعیت','عملیات'],managers)+'</div>';
}
function customersView() {
  return '<div class="toolbar"><div>'+searchBox('نام، شماره تماس یا نشانی')+'</div>'+button('افزودن مشتری','new-customer','primary')+'</div><div class="panel"><h2>دفتر مشتریان</h2>'+table(['نام مشتری','تماس','نشانی','تعداد سفارش','عملیات'],customerRows())+'</div>';
}
function ordersView() {
  return '<div class="toolbar"><div>'+searchBox('شماره سفارش، نام یا شماره مشتری')+'</div>'+button('ثبت سفارش','new-order','primary')+'</div><div class="panel"><h2>مدیریت سفارش‌ها</h2>'+table(['شماره سفارش','مشتری','تعداد بسته','وضعیت','بازه تحویل','عملیات'],orderRows())+'</div>';
}
function assignmentsView() {
  const ready=state.orders.filter(o=>o.status==='ready');
  const requestRows=state.supportRequests.map(r=>{
    const source=state.branches.find(b=>b.id===r.source_branch_id)?.name||'—';
    const target=state.branches.find(b=>b.id===r.target_branch_id)?.name||'—';
    const order=state.orders.find(o=>o.id===r.order_id);
    const invited=state.supportInvites.filter(i=>i.request_id===r.id).map(i=>{
      const d=state.drivers.find(x=>x.id===i.driver_id);
      return (d?.full_name||'پیک')+' · '+({invited:'در انتظار تصمیم پیک',accepted:'پذیرفته‌شده؛ حضور الزامی',declined:'ردشده',assigned:'مأموریت پذیرفته‌شده',expired:'منقضی',cancelled:'لغوشده توسط مدیر شعبه'}[i.status]||i.status);
    }).join('، ')||'هنوز پیکی انتخاب نشده';
    const cancelButtons=state.supportInvites.filter(i=>i.request_id===r.id&&['accepted','assigned'].includes(i.status)&&r.target_branch_id===state.activeBranchId).map(i=>button('لغو فراخوان پیک','cancel-support:'+i.id,'danger')).join(' ');
    const actions=r.status==='pending'?(r.target_branch_id===state.activeBranchId?button('تأیید','review-support-approve:'+r.id,'primary')+' '+button('رد','review-support-reject:'+r.id):'در انتظار تصمیم مدیر شعبه مقصد'):r.status==='approved'?(r.source_branch_id===state.activeBranchId?button('انتخاب پیک‌های شعبه مقصد','invite-support:'+r.id):'در انتظار انتخاب پیک توسط شعبه درخواست‌دهنده')+' '+cancelButtons:cancelButtons||'—';
    return '<tr><td>'+esc(order?.order_number||r.order_id.slice(0,8))+'</td><td>'+esc(source)+'</td><td>'+esc(target)+'</td><td>'+num(r.requested_driver_count)+'</td><td>'+esc(r.cargo_description||'—')+(r.review_reason_code?'<small>'+esc(({staff_shortage:'کمبود پیک در شعبه',active_workload:'تراکم مأموریت‌ها',vehicle_unavailable:'نبود وسیله مناسب',cargo_capacity:'نبود ظرفیت بار',outside_service_area:'خارج از محدوده',other:'سایر دلایل'}[r.review_reason_code]||r.review_reason_code))+'</small>':'')+(r.review_note?'<small>'+esc(r.review_note)+'</small>':'')+'</td><td>'+esc(status[r.status]||r.status)+'</td><td>'+esc(invited)+'</td><td>'+actions+'</td></tr>';
  });
  return '<div class="toolbar"><p>تخصیص عادی فقط از صف شعبه مسئول انجام می‌شود.</p>'+button('ساخت مأموریت','new-assignment','primary')+button('درخواست پشتیبانی از شعبه دیگر','new-support-request')+'</div><div class="panel"><h2>فهرست مأموریت‌ها</h2>'+table(['شناسه','پیک','وسیله','وضعیت','توقف','تحویل','بازگشت تقریبی','جزئیات'],assignmentRows())+'</div><div class="panel"><h2>درخواست‌ها و پشتیبانی بین‌شعبه‌ای</h2><p>پس از تأیید مدیر شعبه مقصد، پیک انتخاب‌شده موظف به حضور است. لغو فراخوان فقط در اختیار مدیر شعبه اصلی همان پیک است.</p>'+table(['سفارش','شعبه درخواست‌دهنده','شعبه مقصد','تعداد پیک','بار','وضعیت','پاسخ پیک‌ها','اقدام'],requestRows)+'</div><div class="panel"><h2>سفارش‌های آماده تخصیص</h2>'+table(['شماره سفارش','مشتری','بسته','وضعیت'],ready.map(o=>'<tr><td>'+esc(o.order_number)+'</td><td>'+esc(o.customers?.full_name||'—')+'</td><td>'+num(o.package_count)+'</td><td>'+esc(status[o.status])+'</td></tr>'))+'</div>';
}
function alertsView() {
  const q=state.filters.q.trim().toLowerCase();
  const alerts=state.alerts.filter(a=>!q||[a.drivers?.full_name,a.alert_type,a.reviewer_note].some(v=>String(v||'').toLowerCase().includes(q)));
  const alertRows=alerts.map(a=>{
    const details=a.deviation_m?('انحراف '+num(a.deviation_m)+' متر'):a.stopped_seconds?('توقف '+num(a.stopped_seconds)+' ثانیه'):JSON.stringify(a.details||{});
    const options=['open','reviewing','dismissed','confirmed','needs_driver_note'].map(s=>'<option value="'+s+'" '+(a.status===s?'selected':'')+'>'+status[s]+'</option>').join('');
    return '<tr><td>'+new Date(a.created_at).toLocaleString('fa-IR')+'</td><td>'+esc(a.drivers?.full_name||'—')+'</td><td>'+esc(a.alert_type)+'</td><td>'+esc(details)+'</td><td>'+esc(status[a.status]||a.status)+'</td><td><select data-alert="'+a.id+'" class="alert-status">'+options+'</select><input data-note="'+a.id+'" placeholder="یادداشت بررسی" value="'+esc(a.reviewer_note||'')+'">'+button('ثبت بررسی','save-alert:'+a.id)+'</td></tr>';
  });
  const visits=state.jobs.flatMap(a=>(a.assignment_stops||[]).filter(s=>s.status!=='pending').map(s=>({a,s}))).filter(({a,s})=>!q||[a.drivers?.full_name,s.orders?.customers?.full_name,s.orders?.customers?.address,s.orders?.order_number].some(v=>String(v||'').toLowerCase().includes(q))).sort((x,y)=>new Date(y.s.arrived_at||y.s.delivered_at||y.a.created_at)-new Date(x.s.arrived_at||x.s.delivered_at||x.a.created_at));
  const visitRows=visits.map(({a,s})=>'<tr><td>'+new Date(s.arrived_at||s.delivered_at||a.created_at).toLocaleString('fa-IR')+'</td><td>'+esc(a.drivers?.full_name||'—')+'</td><td><b>'+esc(s.orders?.customers?.full_name||'—')+'</b><small>'+esc(s.orders?.order_number||'')+'</small></td><td>'+esc(s.orders?.customers?.address||'—')+'</td><td>'+vehicleLabel(a.vehicles?.vehicle_type)+'</td><td>'+esc(status[s.status]||s.status)+'</td></tr>');
  return '<div class="toolbar"><div>'+searchBox('نام مشتری، نشانی یا نام پیک')+'</div></div><div class="panel"><h2>مرکز هشدارها</h2>'+table(['زمان','پیک','نوع هشدار','جزئیات','وضعیت','اقدام'],alertRows)+'</div><div class="panel"><h2>سوابق مراجعه به مشتریان</h2><p>سوابق از توقف‌های ثبت‌شده مأموریت‌ها استخراج می‌شود و بر اساس نام مشتری، نشانی یا پیک قابل جست‌وجو است.</p>'+table(['زمان مراجعه','پیک','مشتری / سفارش','نشانی مقصد','وسیله','نتیجه'],visitRows)+'</div>';
}

function localDateString(value=new Date()){const p=new Intl.DateTimeFormat('en-US',{timeZone:'Asia/Tehran',year:'numeric',month:'2-digit',day:'2-digit'}).formatToParts(new Date(value));const x=Object.fromEntries(p.map(v=>[v.type,v.value]));return x.year+'-'+x.month+'-'+x.day;}
function shoppingMissionsView(){
 const rows=state.shoppingMissions.filter(m=>!state.activeBranchId||m.branch_id===state.activeBranchId).map(m=>{
  const courier=m.profiles?.full_name||m.courier_id;
  const statusLabels={awaiting_fare:'در انتظار استعلام کرایه',fare_requested:'درخواست کرایه',offered:'کرایه اعلام شد',accepted:'پذیرفته شد',declined:'رد شده',in_progress:'در حال انجام',completed:'تکمیل شده',cancelled:'لغو شده'};
  const actions=(m.status==='fare_requested'?button('ثبت کرایه','set-shopping-fare:'+m.id,'primary'):'')+(!['completed','declined','cancelled'].includes(m.status)?button('لغو مأموریت','cancel-shopping-mission:'+m.id,'danger'):'');
  return `<tr><td>${esc(m.mission_code||m.id)}</td><td>${esc(courier)}</td><td>${esc(m.destination)}</td><td>${esc(statusLabels[m.status]||m.status)}</td><td>${m.fare_toman?money(m.fare_toman):'—'}</td><td>${fmtDate(m.scheduled_at)}</td><td>${actions}</td></tr>`;
 }).join('');
 return `<div class="toolbar"><div><h2>سفرهای فروشگاهی</h2><p class="muted">مأموریت مستقل از سفارش‌های عادی؛ کرایه پس از استعلام از پیک ثبت می‌شود.</p></div><button class="primary" data-action="new-shopping-mission">ثبت سفر فروشگاهی</button></div><section class="panel"><div class="table-wrap"><table><thead><tr><th>کد</th><th>پیک</th><th>مقصد</th><th>وضعیت</th><th>کرایه</th><th>زمان</th><th>عملیات</th></tr></thead><tbody>${rows||'<tr><td colspan="7" class="empty">مأموریت فروشگاهی ثبت نشده است.</td></tr>'}</tbody></table></div></section>`;
}
function newShoppingMission(){
 const couriers=state.drivers.filter(d=>d.home_branch_id===state.activeBranchId&&d.is_active&&d.user_id);
 const options=couriers.map(d=>`<option value="${esc(d.user_id)}">${esc(d.full_name)} — ${esc(d.phone||'')}</option>`).join('');
 const scheduled=new Date(Date.now()+3600000).toISOString().slice(0,16);
 modal('ثبت سفر فروشگاهی',`<form id="shopping-mission-form" class="form-grid"><label>پیک<select name="courier_id" required>${options}</select></label><label>مقصد<input name="destination" required maxlength="250"></label><label class="wide">شرح مأموریت<textarea name="description" required maxlength="1500"></textarea></label><label>تاریخ و ساعت<input name="scheduled_at" type="datetime-local" value="${scheduled}" required></label><label>عرض جغرافیایی مقصد<input name="lat" type="number" step="any"></label><label>طول جغرافیایی مقصد<input name="lng" type="number" step="any"></label><div class="wide"><button class="primary" type="submit" ${couriers.length?'':'disabled'}>ثبت و ارسال مأموریت</button><small class="muted">${couriers.length?'کرایه پس از استعلام از پیک توسط مدیر ثبت می‌شود.':'در این شعبه حساب پیک فعالی برای انتخاب وجود ندارد.'}</small></div></form>`);
 $('#shopping-mission-form').onsubmit=saveShoppingMission;
}
async function saveShoppingMission(event){
 event.preventDefault();const f=new FormData(event.target);
 const scheduled=new Date(f.get('scheduled_at'));
 if(Number.isNaN(scheduled.getTime()))return notice('زمان مأموریت معتبر نیست.','error');
 const lat=f.get('lat')?Number(f.get('lat')):null,lng=f.get('lng')?Number(f.get('lng')):null;
 if((lat===null)!==(lng===null))return notice('برای مختصات مقصد، عرض و طول را هر دو وارد کنید.','error');
 const result=await db.rpc('manager_create_shopping_mission',{p_courier_id:f.get('courier_id'),p_branch_id:state.activeBranchId,p_destination:f.get('destination'),p_description:f.get('description'),p_scheduled_at:scheduled.toISOString(),p_destination_latitude:lat,p_destination_longitude:lng});
 if(result.error)return notice(result.error.message,'error');
 $('#modal').remove();notice('مأموریت فروشگاهی ثبت شد.');await load();
}
async function setShoppingMissionFare(missionId){
 const raw=prompt('کرایه توافق‌شده را به تومان وارد کنید:');if(raw===null)return;
 const normalized=raw.replace(/[۰-۹]/g,d=>String(d.charCodeAt(0)-1776)).replace(/[٠-٩]/g,d=>String(d.charCodeAt(0)-1632));
 const fare=Number(normalized.replace(/[,،\s]/g,''));if(!Number.isSafeInteger(fare)||fare<=0)return notice('کرایه باید عدد صحیح و بیشتر از صفر باشد.','error');
 const result=await db.rpc('manager_set_shopping_mission_fare',{p_mission_id:missionId,p_fare_toman:fare});
 if(result.error)return notice(result.error.message,'error');notice('کرایه مأموریت ثبت شد.');await load();
}
async function cancelShoppingMission(missionId){
 if(!confirm('این مأموریت فروشگاهی لغو شود؟'))return;
 const result=await db.rpc('manager_cancel_shopping_mission',{p_mission_id:missionId});
 if(result.error)return notice(result.error.message,'error');notice('مأموریت لغو شد.');await load();
}
function earningsView() {
  const today=localDateString(), completed=state.jobs.filter(a=>a.status==='completed'&&localDateString(a.completed_at||a.created_at)===today);
  const completedShoppingToday=state.shoppingMissions.filter(m=>m.status==='completed'&&localDateString(m.completed_at)===today);
  const byId=new Map(state.earnings.map(e=>[e.assignment_id,e])),groups=new Map();
  completed.forEach(a=>{const g=groups.get(a.driver_id)||{driver:state.drivers.find(d=>d.id===a.driver_id),jobs:[],shopping:0,fare:0,tips:0,packages:0};const e=byId.get(a.id);g.jobs.push(a);g.fare+=Number(e?.final_amount_toman||0);g.tips+=Number(e?.tip_toman||0);g.packages+=(a.assignment_stops||[]).reduce((n,s)=>n+Number(s.orders?.package_count||0),0);groups.set(a.driver_id,g);});
  completedShoppingToday.forEach(m=>{const d=state.drivers.find(x=>x.user_id===m.courier_id);if(!d)return;const g=groups.get(d.id)||{driver:d,jobs:[],shopping:0,fare:0,tips:0,packages:0};g.shopping++;g.fare+=Number(m.fare_toman||0);groups.set(d.id,g);});
  const routeFare=state.earnings.reduce((n,e)=>n+Number(e.final_amount_toman||0),0),shoppingFare=state.shoppingMissions.filter(m=>m.status==='completed').reduce((n,m)=>n+Number(m.fare_toman||0),0),fare=routeFare+shoppingFare,tips=state.earnings.reduce((n,e)=>n+Number(e.tip_toman||0),0);
  return '<div class="toolbar"><p>زمان معمول محاسبه ۱۸ تا ۱۹ است؛ ثبت نهایی با فرمان مسئول انجام می‌شود.</p>'+button('محاسبه و ثبت تسویه امروز','closeout-today','primary')+'</div><div class="stats">'+stat('کرایه ثبت‌شده',money(fare))+stat('انعام ثبت‌شده',money(tips))+stat('جمع کرایه و انعام',money(fare+tips))+'</div><div class="panel"><h2>کارکرد امروز به تفکیک پیک</h2>'+table(['پیک','مأموریت عادی','سفر فروشگاهی','توقف','بسته','کرایه','انعام','جمع'],Array.from(groups.values()).map(g=>'<tr><td>'+esc(g.driver?.full_name||'—')+'</td><td>'+num(g.jobs.length)+'</td><td>'+num(g.shopping)+'</td><td>'+num(g.jobs.reduce((n,a)=>n+(a.assignment_stops||[]).length,0))+'</td><td>'+num(g.packages)+'</td><td>'+money(g.fare)+'</td><td>'+money(g.tips)+'</td><td><b>'+money(g.fare+g.tips)+'</b></td></tr>'))+'</div><div class="panel"><h2>مأموریت‌های تکمیل‌شده امروز</h2>'+table(['پیک','مشتری‌ها','وسیله','بسته','کرایه','انعام'],completed.map(a=>{const e=byId.get(a.id),names=[...new Set((a.assignment_stops||[]).map(s=>s.orders?.customers?.full_name).filter(Boolean))].join('، ');return '<tr><td>'+esc(a.drivers?.full_name||'—')+'</td><td>'+esc(names||'—')+'</td><td>'+vehicleLabel(a.vehicles?.vehicle_type)+'</td><td>'+num((a.assignment_stops||[]).reduce((n,s)=>n+Number(s.orders?.package_count||0),0))+'</td><td>'+money(e?.final_amount_toman||0)+'</td><td>'+money(e?.tip_toman||0)+'</td></tr>';}))+'</div><div class="panel"><h2>سفرهای فروشگاهی تکمیل‌شده امروز</h2>'+table(['پیک','مقصد','شرح','کرایه'],completedShoppingToday.map(m=>{const d=state.drivers.find(x=>x.user_id===m.courier_id);return '<tr><td>'+esc(d?.full_name||'—')+'</td><td>'+esc(m.destination)+'</td><td>'+esc(m.description)+'</td><td>'+money(m.fare_toman)+'</td></tr>';}))+'</div><div class="panel"><h2>تسویه‌های ثبت‌شده</h2>'+table(['تاریخ','پیک','مأموریت عادی','سفر فروشگاهی','توقف','بسته','کرایه فروشگاهی','کرایه کل','انعام','جمع','زمان ثبت'],state.settlements.map(s=>'<tr><td>'+esc(s.settlement_date)+'</td><td>'+esc(s.drivers?.full_name||'—')+'</td><td>'+num(s.assignment_count)+'</td><td>'+num(s.shopping_mission_count||0)+'</td><td>'+num(s.stop_count)+'</td><td>'+num(s.package_count)+'</td><td>'+money(s.shopping_mission_total_toman||0)+'</td><td>'+money(s.fare_total_toman)+'</td><td>'+money(s.tip_total_toman)+'</td><td><b>'+money(s.total_toman)+'</b></td><td>'+new Date(s.settled_at).toLocaleString('fa-IR')+'</td></tr>'))+'</div>';
}
async function closeoutToday() {
  const date=localDateString();
  if(!confirm('تسویه روز '+date+' ثبت شود؟ صورت‌حساب به‌صورت snapshot نگهداری می‌شود.'))return;
  const {data,error}=await db.rpc('manager_closeout_day',{p_date:date});
  if(error){notice('ثبت تسویه انجام نشد: '+error.message,true);return;}
  await refresh();notice('تسویه ثبت شد؛ تعداد پیک‌های دارای کارکرد: '+num(data));
}

function vehiclesView() {
  return '<div class="toolbar"><p>ثبت و نگهداری اطلاعات وسیله نقلیه و اتصال آن به پرونده پیک</p>'+button('افزودن وسیله نقلیه','new-vehicle','primary')+'</div><div class="panel"><h2>ناوگان وسایل نقلیه</h2>'+table(['نوع','پلاک','عنوان','پیک مسئول','وضعیت','عملیات'],state.vehicles.map(v=>'<tr><td>'+esc(({motorcycle:'موتورسیکلت',pickup:'وانت',van:'ون',other:'سایر'})[v.vehicle_type]||v.vehicle_type)+'</td><td>'+esc(v.plate_number||'—')+'</td><td>'+esc(v.label||'—')+'</td><td>'+esc(state.drivers.find(d=>d.id===v.driver_id)?.full_name||'—')+'</td><td>'+(v.is_active?'فعال':'غیرفعال')+'</td><td>'+button('ویرایش','edit-vehicle:'+v.id)+'</td></tr>'))+'</div>';
}
function editVehicle(id) {
  const v=state.vehicles.find(x=>x.id===id)||{};
  formModal(id?'ویرایش وسیله نقلیه':'ثبت وسیله نقلیه',
    selectField('پیک مسئول','driver_id',state.drivers.map(d=>[d.id,d.full_name]),v.driver_id||'')+
    selectField('نوع وسیله','vehicle_type',[['motorcycle','موتورسیکلت'],['pickup','وانت'],['van','ون'],['other','سایر']],v.vehicle_type||'motorcycle')+
    field('شماره پلاک','plate_number',v.plate_number||'')+field('عنوان/مدل','label',v.label||'')+
    selectField('وضعیت','is_active',[['true','فعال'],['false','غیرفعال']],String(v.is_active!==false)),
    f=>saveRow('vehicles',id,{driver_id:f.get('driver_id'),vehicle_type:f.get('vehicle_type'),plate_number:f.get('plate_number').trim()||null,label:f.get('label').trim()||null,is_active:f.get('is_active')==='true',dispatch_rank:Number(f.get('dispatch_rank')||100)}));
}
function ratesView() {
  return '<div class="toolbar"><p>تعرفه اختصاصی هر پیک و کد مسیر با بازه اعتبار</p>'+button('تعریف تعرفه','new-rate','primary')+'</div><div class="panel"><h2>تعرفه‌های ثبت‌شده</h2>'+table(['پیک','کد مسیر','مبلغ','شروع اعتبار','پایان اعتبار'],state.rates.map(r=>'<tr><td>'+esc(state.drivers.find(d=>d.id===r.driver_id)?.full_name||'—')+'</td><td>'+esc(r.route_code)+'</td><td>'+money(r.amount_toman)+'</td><td>'+esc(r.valid_from)+'</td><td>'+esc(r.valid_until||'بدون پایان')+'</td></tr>'))+'</div>';
}
function newRate() {
  formModal('تعریف تعرفه مسیر',selectField('پیک','driver_id',state.drivers.map(d=>[d.id,d.full_name]))+field('کد مسیر','route_code','','text',true)+field('مبلغ (تومان)','amount_toman','','number',true,'min="0" step="1000"')+field('شروع اعتبار','valid_from',new Date().toISOString().slice(0,10),'date',true)+field('پایان اعتبار','valid_until','','date'),
    async f=>{const amount=Number(f.get('amount_toman'));if(!Number.isSafeInteger(amount)||amount<0)throw Error('مبلغ باید عدد صحیح و غیرمنفی باشد.');const {error}=await db.from('driver_route_rates').insert({driver_id:f.get('driver_id'),route_code:f.get('route_code').trim(),amount_toman:amount,valid_from:f.get('valid_from'),valid_until:f.get('valid_until')||null,created_by:(await db.auth.getUser()).data.user.id});if(error)throw error;});
}
function monthKey(value) {
  const d=new Date(value);
  return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0');
}
function attendanceRows() {
  const rows=state.shiftHistory.filter(s=>monthKey(s.started_at)===state.attendanceMonth&&(!state.activeBranchId||s.branch_id===state.activeBranchId));
  return rows;
}
function attendanceSummary() {
  const rows=attendanceRows(), now=Date.now();
  return state.drivers.map(d=>{
    const own=rows.filter(s=>s.driver_id===d.id);
    if(state.activeBranchId&&d.home_branch_id!==state.activeBranchId&&!own.length)return null;
    const minutes=own.reduce((sum,s)=>sum+Math.max(0,((s.ended_at?new Date(s.ended_at).getTime():now)-new Date(s.started_at).getTime())/60000),0);
    return {driver:d,days:new Set(own.map(s=>new Date(s.started_at).toDateString())).size,count:own.length,minutes,last:own[0]?.started_at||null};
  }).filter(Boolean).sort((a,b)=>b.minutes-a.minutes||a.driver.full_name.localeCompare(b.driver.full_name,'fa'));
}
function attendanceDuration(s) {
  const end=s.ended_at?new Date(s.ended_at).getTime():Date.now();
  const mins=Math.max(0,Math.floor((end-new Date(s.started_at).getTime())/60000));
  return Math.floor(mins/60)+' ساعت و '+(mins%60)+' دقیقه';
}
function reportsView() {
  const summaries=attendanceSummary(), rows=attendanceRows();
  const totalMinutes=summaries.reduce((n,x)=>n+x.minutes,0);
  const totalShifts=rows.length;
  const detail=rows.map(s=>'<tr><td>'+esc(s.drivers?.full_name||state.drivers.find(d=>d.id===s.driver_id)?.full_name||'—')+'</td><td>'+new Date(s.started_at).toLocaleDateString('fa-IR')+'</td><td>'+new Date(s.started_at).toLocaleTimeString('fa-IR',{hour:'2-digit',minute:'2-digit'})+'</td><td>'+(s.ended_at?new Date(s.ended_at).toLocaleTimeString('fa-IR',{hour:'2-digit',minute:'2-digit'}):'<span class="ok">شیفت فعال</span>')+'</td><td>'+attendanceDuration(s)+'</td><td>'+esc(state.branches.find(b=>b.id===s.branch_id)?.name||'—')+'</td></tr>').join('');
  return '<div class="panel"><div class="panel-heading"><h2>گزارش حضور ماهانه پیک‌ها</h2><label>ماه گزارش <input id="attendance-month" type="month" value="'+esc(state.attendanceMonth)+'"></label></div><p>ساعت حضور از زمان فشردن «اعلام حضور» در محدوده شعبه ثبت می‌شود. مدت شیفت از اختلاف زمان ورود و پایان شیفت محاسبه می‌شود؛ شیفت باز تا زمان فعلی محاسبه شده است.</p><div class="stats">'+stat('تعداد شیفت‌ها',num(totalShifts))+stat('پیک‌های دارای حضور',num(summaries.filter(x=>x.count).length))+stat('مجموع ساعت حضور',num(Math.floor(totalMinutes/60))+' ساعت')+'</div><div class="toolbar">'+button('دریافت CSV حضور ماهانه','export-attendance','primary')+button('خروجی پیک‌ها','export-drivers')+button('خروجی سفارش‌ها','export-orders')+button('خروجی مالی','export-earnings')+button('خروجی مأموریت‌ها','export-assignments')+'</div></div><div class="panel"><h2>خلاصه عملکرد هر پیک</h2>'+table(['پیک','روزهای حضور','تعداد شیفت','مجموع کارکرد','آخرین ورود'],summaries.map(x=>'<tr><td><b>'+esc(x.driver.full_name)+'</b></td><td>'+num(x.days)+'</td><td>'+num(x.count)+'</td><td>'+Math.floor(x.minutes/60)+' ساعت و '+Math.floor(x.minutes%60)+' دقیقه</td><td>'+(x.last?new Date(x.last).toLocaleString('fa-IR'):'—')+'</td></tr>'))+'</div><div class="panel"><h2>ریز ورود و خروج‌ها</h2>'+table(['پیک','تاریخ','ساعت ورود','ساعت خروج','مدت حضور','شعبه'],detail?detail.split('</tr>').filter(Boolean).map(x=>x+'</tr>'):[])+'</div><div class="panel"><h2>سایر گزارش‌های عملیاتی</h2><p>خروجی CSV بر اساس اطلاعات بارگذاری‌شده در پنل تولید می‌شود. برای گزارش حسابداری قطعی، داده‌ها باید با تسویه‌های واقعی تطبیق داده شوند.</p></div>';
}
function csvExport(kind) {
  const maps={
    drivers:{name:'drivers.csv',rows:[['نام','تلفن','کد پرسنلی','وضعیت','فعال'],...state.drivers.map(d=>[d.full_name,d.phone,d.employee_code,status[d.operational_status]||d.operational_status,d.is_active?'بله':'خیر'])]},
    orders:{name:'orders.csv',rows:[['شماره سفارش','مشتری','تلفن','نشانی','بسته','وضعیت','ثبت'],...state.orders.map(o=>[o.order_number,o.customers?.full_name,o.customers?.phone,o.customers?.address,o.package_count,status[o.status]||o.status,o.created_at])]},
    earnings:{name:'earnings.csv',rows:[['پیک','شناسه مأموریت','کرایه تومان','انعام تومان','جمع تومان','تاریخ'],...state.earnings.map(e=>[state.drivers.find(d=>d.id===e.driver_id)?.full_name,e.assignment_id,e.final_amount_toman,e.tip_toman,Number(e.final_amount_toman||0)+Number(e.tip_toman||0),e.entered_at])]},
    assignments:{name:'assignments.csv',rows:[['شناسه','پیک','وضعیت','تعداد توقف','تحویل‌شده','ثبت'],...state.jobs.map(a=>[a.id,a.drivers?.full_name,status[a.status]||a.status,(a.assignment_stops||[]).length,(a.assignment_stops||[]).filter(s=>s.status==='delivered').length,a.created_at])]},
    attendance:{name:'monthly-attendance-'+state.attendanceMonth+'.csv',rows:[['پیک','تاریخ','ساعت ورود','ساعت خروج','مدت حضور دقیقه','شعبه','وضعیت'],...attendanceRows().map(s=>[s.drivers?.full_name||state.drivers.find(d=>d.id===s.driver_id)?.full_name,new Date(s.started_at).toLocaleDateString('fa-IR'),new Date(s.started_at).toLocaleTimeString('fa-IR'),s.ended_at?new Date(s.ended_at).toLocaleTimeString('fa-IR'):'شیفت فعال',Math.floor(((s.ended_at?new Date(s.ended_at).getTime():Date.now())-new Date(s.started_at).getTime())/60000),state.branches.find(b=>b.id===s.branch_id)?.name,s.status])]}
  };
  const data=maps[kind];if(!data)return;
  const csv='\uFEFF'+data.rows.map(row=>row.map(v=>'"'+String(v??'').replace(/"/g,'""')+'"').join(',')).join('\r\n');
  const blob=new Blob([csv],{type:'text/csv;charset=utf-8;'});const url=URL.createObjectURL(blob);const a=document.createElement('a');a.href=url;a.download=data.name;a.click();URL.revokeObjectURL(url);
}
function render() {
  const titles={overview:'داشبورد عملیات',drivers:'پیک‌ها',customers:'مشتریان',orders:'سفارش‌ها',assignments:'فراخوان و مأموریت‌ها',routes:'مسیر و هشدار',earnings:'حساب شبانه پیک‌ها',vehicles:'وسایل نقلیه',rates:'تعرفه مسیر',reports:'گزارش‌ها',shopping:'سفر فروشگاهی'};
  $('#title').textContent=titles[state.tab];
  const branchSelect=$('#branch-context');
  if(branchSelect){
    branchSelect.innerHTML=state.branches.map(b=>'<option value="'+esc(b.id)+'">'+esc(b.name)+(b.dispatch_enabled?'':' — توقف اعزام')+'</option>').join('');
    branchSelect.value=state.activeBranchId||'';
    branchSelect.disabled=!state.branches.length;
    branchSelect.onchange=()=>{state.activeBranchId=branchSelect.value;localStorage.setItem('fleet-active-branch',state.activeBranchId);render();};
  }
  if(state.error){$('#view').innerHTML='<p class="error">'+esc(state.error)+'</p>';return;}
  const views={overview,drivers:driversView,customers:customersView,orders:ordersView,assignments:assignmentsView,routes:alertsView,vehicles:vehiclesView,rates:ratesView,reports:reportsView,earnings:earningsView,shopping:shoppingMissionsView};
  $('#view').innerHTML=views[state.tab]();
  if(state.tab==='overview')initFleetMap();
  const search=$('#search'); if(search) search.oninput=()=>{state.filters.q=search.value;const pos=search.selectionStart;render();$('#search')?.focus();$('#search')?.setSelectionRange(pos,pos);};
  document.querySelectorAll('.earning-form').forEach(f=>f.onsubmit=saveEarning);
  const attendanceMonth=$('#attendance-month');if(attendanceMonth)attendanceMonth.onchange=()=>{state.attendanceMonth=attendanceMonth.value||state.attendanceMonth;render();};
  document.querySelectorAll('[data-action]').forEach(b=>b.onclick=()=>action(b.dataset.action));
  document.querySelectorAll('[data-branch-dispatch]').forEach(input=>input.onchange=()=>toggleBranchDispatch(input.dataset.branchDispatch,input.checked));
}
function modal(title,body) {
  const old=$('#modal'); if(old)old.remove();
  const el=document.createElement('div');el.id='modal';el.className='modal-backdrop';
  el.innerHTML='<section class="modal" role="dialog" aria-modal="true"><header><h2>'+title+'</h2><button type="button" data-close>بستن</button></header>'+body+'</section>';
  document.body.append(el);el.querySelector('[data-close]').onclick=()=>el.remove();el.onclick=e=>{if(e.target===el)el.remove();};
}
function field(label,name,value='',type='text',required=false,extra='') {
  return '<label>'+label+'<input name="'+name+'" type="'+type+'" value="'+esc(value)+'" '+(required?'required':'')+' '+extra+'></label>';
}
function selectField(label,name,options,value='') {
  return '<label>'+label+'<select name="'+name+'">'+options.map(o=>'<option value="'+o[0]+'" '+(o[0]===value?'selected':'')+'>'+o[1]+'</option>').join('')+'</select></label>';
}
function formModal(title,fields,submit) {
  modal(title,'<form id="edit-form" class="edit-form">'+fields+'<div class="form-actions"><button type="submit" class="primary">ذخیره</button></div><small id="form-error" role="alert"></small></form>');
  $('#edit-form').onsubmit=async e=>{e.preventDefault();const f=new FormData(e.target);try{await submit(f);$('#modal')?.remove();await refresh();notice('اطلاعات با موفقیت ذخیره شد.');}catch(err){$('#form-error').textContent=err.message;}}
}
async function saveRow(tableName,id,data) {
  const q=id?db.from(tableName).update(data).eq('id',id):db.from(tableName).insert(data);
  const {error}=await q; if(error)throw error;
}
function editDriver(id) {
  const d=state.drivers.find(x=>x.id===id)||{};
  const linked=new Set(state.drivers.filter(x=>x.id!==id&&x.user_id).map(x=>x.user_id));
  const accounts=[['','بدون اتصال به حساب اپ'],...state.profiles.filter(p=>p.role==='driver'&&(p.is_active||p.id===d.user_id)&&(!linked.has(p.id)||p.id===d.user_id)).map(p=>[p.id,p.full_name+' · '+(p.phone||'بدون شماره')])];
  formModal(id?'ویرایش پرونده پیک':'ثبت پیک جدید',
    field('نام و نام خانوادگی','full_name',d.full_name||'', 'text',true)+field('شماره تماس','phone',d.phone||'','tel')+field('کد پرسنلی','employee_code',d.employee_code||'')+
    selectField('حساب کاربری اپ پیک','user_id',accounts,d.user_id||'')+
    field('یادداشت داخلی','notes',d.notes||'')+
    selectField('شعبه اصلی پیک','home_branch_id',state.branches.map(b=>[b.id,b.name]),d.home_branch_id||'')+
    selectField('وضعیت عملیاتی','operational_status',Object.entries(status).filter(([k])=>['offline','present','available','assigned','delivering','returning','gps_stale'].includes(k)).map(([k,v])=>[k,v]),d.operational_status||'offline')+
    selectField('وضعیت همکاری','is_active',[['true','فعال'],['false','غیرفعال']],String(d.is_active!==false))+field('اولویت نوبت','dispatch_rank',d.dispatch_rank??100,'number',false,'min="1" step="1"'),
    f=>saveRow('drivers',id,{user_id:f.get('user_id')||null,full_name:f.get('full_name').trim(),phone:f.get('phone').trim()||null,employee_code:f.get('employee_code').trim()||null,notes:f.get('notes').trim()||null,home_branch_id:f.get('home_branch_id')||null,operational_status:f.get('operational_status'),is_active:f.get('is_active')==='true',dispatch_rank:Number(f.get('dispatch_rank')||100)}));
}
function editCustomer(id) {
  const c=state.customers.find(x=>x.id===id)||{};
  formModal(id?'ویرایش مشتری':'ثبت مشتری جدید',
    field('نام مشتری','full_name',c.full_name||'','text',true)+field('شماره تماس','phone',c.phone||'','tel')+field('نشانی کامل','address',c.address||'','text',true)+field('عرض جغرافیایی','lat',c.lat??'','number',false,'step="any"')+field('طول جغرافیایی','lng',c.lng??'','number',false,'step="any"')+field('توضیحات تحویل','notes',c.notes||''),
    f=>saveRow('customers',id,{full_name:f.get('full_name').trim(),phone:f.get('phone').trim()||null,address:f.get('address').trim(),lat:f.get('lat')?Number(f.get('lat')):null,lng:f.get('lng')?Number(f.get('lng')):null,notes:f.get('notes').trim()||null}));
}
function editOrder(id) {
  const o=state.orders.find(x=>x.id===id)||{};
  if(id&&o.status!=='ready'){notice('پس از تخصیص سفارش، ویرایش آن برای حفظ سابقه مأموریت مسدود است.',true);return;}
  const customers=state.customers.map(c=>[c.id,c.full_name+' — '+(c.phone||c.address)]);
  formModal(id?'ویرایش سفارش آماده تخصیص':'ثبت سفارش جدید',
    '<p class="form-hint">وضعیت سفارش از چرخه مأموریت و اپ پیک کنترل می‌شود و در این فرم قابل تغییر نیست. سفارش فقط تا پیش از تخصیص قابل ویرایش است.</p>'+field('شماره سفارش','order_number',o.order_number||'','text',true)+selectField('مشتری','customer_id',customers,o.customer_id||'')+field('تعداد بسته','package_count',o.package_count||1,'number',true,'min="1" step="1"')+field('شروع بازه تحویل','time_window_start',o.time_window_start?new Date(o.time_window_start).toISOString().slice(0,16):'','datetime-local')+field('پایان بازه تحویل','time_window_end',o.time_window_end?new Date(o.time_window_end).toISOString().slice(0,16):'','datetime-local')+field('توضیحات تحویل','delivery_notes',o.delivery_notes||''),
    async f=>{const data={order_number:f.get('order_number').trim(),customer_id:f.get('customer_id'),package_count:Number(f.get('package_count')),time_window_start:f.get('time_window_start')?new Date(f.get('time_window_start')).toISOString():null,time_window_end:f.get('time_window_end')?new Date(f.get('time_window_end')).toISOString():null,status:'ready',delivery_notes:f.get('delivery_notes').trim()||null};if(!data.order_number)throw Error('شماره سفارش الزامی است.');if(!data.customer_id)throw Error('مشتری را انتخاب کنید.');if(!Number.isInteger(data.package_count)||data.package_count<1)throw Error('تعداد بسته باید عدد صحیح مثبت باشد.');if(data.time_window_start&&data.time_window_end&&data.time_window_end<data.time_window_start)throw Error('پایان بازه تحویل نمی‌تواند قبل از شروع باشد.');await saveRow('orders',id,data);});
}
async function ensureServingBranches(orders) {
  const unresolved=orders.filter(o=>!o.serving_branch_id);
  for(let i=0;i<unresolved.length;i+=10){
    const batch=unresolved.slice(i,i+10);
    const results=await Promise.all(batch.map(order=>db.rpc('manager_resolve_order_branch',{p_order_id:order.id})));
    const failed=results.find(r=>r.error);
    if(failed)throw failed.error;
    results.forEach((r,index)=>{batch[index].serving_branch_id=r.data;});
  }
}
async function newAssignment() {
  const ready=state.orders.filter(o=>o.status==='ready');
  if(!ready.length){notice('سفارش آماده تخصیص وجود ندارد.',true);return;}
  const selectedBranch=state.branches.find(b=>b.id===state.activeBranchId);
  if(!selectedBranch){notice('شعبه عملیاتی این سیستم را انتخاب کنید.',true);return;}
  if(!selectedBranch.dispatch_enabled){notice('اعزام از '+selectedBranch.name+' متوقف است؛ ابتدا مدیر باید اعزام این شعبه را فعال کند.',true);return;}
  try{await ensureServingBranches(ready);}catch(error){notice('شعبه سفارش مشخص نشد: '+error.message,true);return;}
  const dispatchBranch=selectedBranch.id;
  const orders=ready.filter(o=>o.serving_branch_id===dispatchBranch);
  if(!orders.length){notice('سفارش آماده‌ای برای تخصیص در '+selectedBranch.name+' وجود ندارد.',true);return;}
  const acceptedSupport=state.supportInvites.filter(i=>i.status==='accepted').map(i=>({invite:i,request:state.supportRequests.find(r=>r.id===i.request_id)})).filter(x=>x.request&&x.request.source_branch_id===dispatchBranch&&orders.some(o=>o.id===x.request.order_id));
  const supportDriverIds=new Set(acceptedSupport.map(x=>x.invite.driver_id));
  const candidateResult=await db.rpc('manager_dispatch_candidates',{p_order_id:orders[0].id});
  if(candidateResult.error){notice('فهرست پیک‌های واجد شرایط دریافت نشد: '+candidateResult.error.message,true);return;}
  const candidateIds=new Set((candidateResult.data||[]).map(x=>x.driver_id));
  const homeDrivers=state.drivers.filter(d=>candidateIds.has(d.id));
  const supportDrivers=state.drivers.filter(d=>supportDriverIds.has(d.id)&&d.is_active&&['present','available'].includes(d.operational_status)&&state.shifts.some(s=>s.driver_id===d.id&&s.branch_id===d.home_branch_id&&s.status==='active'));
  const drivers=[...new Map([...homeDrivers,...supportDrivers].map(d=>[d.id,d])).values()].sort((a,b)=>(a.dispatch_rank??100)-(b.dispatch_rank??100)||new Date(a.last_dispatch_at||0)-new Date(b.last_dispatch_at||0));
  if(!drivers.length){notice('در شعبه مسئول، پیک حاضر و آزاد وجود ندارد. برای کمک بین‌شعبه‌ای باید درخواست پشتیبانی ثبت و تأیید مدیر شعبه مقصد دریافت شود.',true);return;}
  const driverOptions=drivers.map(d=>[d.id,d.full_name+' — '+(d.phone||'بدون تماس')+(d.home_branch_id===dispatchBranch?' · پیک شعبه مسئول':' · نیروی کمکی تأییدشده')+' · اولویت '+(d.dispatch_rank??100)]);
  const orderFields=orders.map(o=>'<label class="check-row"><input type="checkbox" name="orders" value="'+o.id+'"><span>'+esc(o.order_number)+' | '+esc(o.customers?.full_name||'مشتری')+' | '+num(o.package_count)+' بسته</span></label>').join('');
  const vehicleFields=state.vehicles.filter(v=>v.is_active).map(v=>[v.id,vehicleLabel(v.vehicle_type)+' — '+(v.plate_number||v.label||'بدون پلاک')]);
  formModal('فراخوان پیک و تعیین وسیله','<p class="form-hint">شعبه مسئول: '+esc(state.branches.find(b=>b.id===dispatchBranch)?.name||'شعبه')+'. پیک‌های شعبه مسئول در اولویت‌اند؛ نیروی شعبه دیگر فقط با دعوت پذیرفته‌شده و برای سفارش همان درخواست قابل انتخاب است. تخصیص همچنان دستی است.</p>'+selectField('پیک مسئول','driver_id',driverOptions)+selectField('وسیله این مأموریت','vehicle_id',vehicleFields)+field('وزن بار (کیلوگرم)','cargo_weight_kg','','number',false,'min="0" step="0.1"')+field('حجم بار (لیتر)','cargo_volume_l','','number',false,'min="0" step="1"')+field('توضیح بار','cargo_notes')+'<fieldset><legend>سفارش‌های همین شعبه</legend>'+orderFields+'</fieldset>',
    async f=>{
      const selected=f.getAll('orders');
      if(!selected.length)throw Error('حداقل یک سفارش از همین شعبه انتخاب کنید.');
      if(selected.some(id=>!orders.some(o=>o.id===id)))throw Error('سفارش خارج از شعبه انتخاب‌شده قابل تخصیص نیست.');
      const driver=drivers.find(d=>d.id===f.get('driver_id'));
      if(!driver)throw Error('پیک انتخاب‌شده معتبر نیست.');
      const supportInvite=acceptedSupport.find(x=>x.invite.driver_id===driver.id&&selected.length===1&&selected[0]===x.request.order_id)?.invite;
      if(driver.home_branch_id!==dispatchBranch&&!supportInvite)throw Error('پیک شعبه دیگر فقط با دعوت تأییدشده برای همین سفارش قابل انتخاب است.');
      const vehicle=state.vehicles.find(v=>v.id===f.get('vehicle_id')&&v.is_active);
      if(!vehicle)throw Error('وسیله نقلیه مأموریت را مشخص کنید.');
      if(vehicle.driver_id!==driver.id)throw Error('وسیله انتخابی باید در پرونده همین پیک ثبت شده باشد.');
      const weight=f.get('cargo_weight_kg')?Number(f.get('cargo_weight_kg')):null;
      const volume=f.get('cargo_volume_l')?Number(f.get('cargo_volume_l')):null;
      if(weight!==null&&(!Number.isFinite(weight)||weight<0))throw Error('وزن بار معتبر نیست.');
      if(volume!==null&&(!Number.isFinite(volume)||volume<0))throw Error('حجم بار معتبر نیست.');
      const {error}=await db.rpc('manager_create_manual_assignment',{
        p_dispatch_branch_id:dispatchBranch,
        p_driver_id:driver.id,
        p_vehicle_id:vehicle.id,
        p_order_ids:selected,
        p_cargo_weight_kg:weight,
        p_cargo_volume_l:volume,
        p_cargo_notes:f.get('cargo_notes').trim()||null
      });
      if(error)throw error;
    });
}
function showJob(id) {
  const a=state.jobs.find(x=>x.id===id);if(!a)return;
  const canCancel=['offered','accepted'].includes(a.status)&&a.drivers?.home_branch_id===state.activeBranchId&&(a.assignment_stops||[]).every(s=>s.status==='pending');
  const canResolveVehicle=a.vehicle_change_requested&&a.drivers?.home_branch_id===state.activeBranchId;
  const replacementVehicles=state.vehicles.filter(v=>v.driver_id===a.driver_id&&v.is_active&&v.id!==a.vehicle_id);
  const vehicleControl=a.vehicle_change_requested
    ? (canResolveVehicle
      ? '<section class="notice"><b>درخواست تغییر وسیله</b><p>'+esc(a.vehicle_change_note||'بدون توضیح')+'</p>'+
        (replacementVehicles.length
          ? '<label>وسیله جایگزین<select name="replacement-vehicle">'+replacementVehicles.map(v=>'<option value="'+esc(v.id)+'">'+vehicleLabel(v.vehicle_type)+' · '+esc(v.plate||'بدون پلاک')+'</option>').join('')+'</select></label><button id="resolve-vehicle">تأیید تغییر وسیله</button>'
          : '<p>وسیله فعال دیگری برای این پیک ثبت نشده است.</p>')+
        '<label>دلیل رد یا توضیح مدیر<textarea id="vehicle-manager-note" rows="2" placeholder="برای رد درخواست، دلیل الزامی است"></textarea></label><button id="reject-vehicle" class="danger">رد درخواست تغییر وسیله</button></section>'
      : '<p class="muted">درخواست تغییر وسیله در انتظار تصمیم مدیر شعبه اصلی پیک است.</p>')
    : '';
  const cancelControl=canCancel
    ? '<label>دلیل لغو<input id="cancel-reason" required placeholder="دلیل لغو را ثبت کنید"></label><button id="cancel-offer" class="danger">لغو مأموریت پیش از شروع و آزادسازی سفارش‌ها</button>'
    : '<p class="muted">پس از شروع مسیر، وضعیت تحویل، بازگشت و تکمیل فقط از اپ پیک ثبت می‌شود.</p>';
  modal('جزئیات مأموریت '+id.slice(0,8),
    '<p>پیک: '+esc(a.drivers?.full_name||'—')+' | وسیله: '+vehicleLabel(a.vehicles?.vehicle_type)+' | وضعیت: '+esc(status[a.status]||a.status)+'</p><p>وزن بار: '+(a.cargo_weight_kg??'—')+' کیلوگرم | حجم: '+(a.cargo_volume_l??'—')+' لیتر</p>'+
    table(['ترتیب','سفارش','مشتری و نشانی','وضعیت'],(a.assignment_stops||[]).sort((x,y)=>x.stop_order-y.stop_order).map(s=>'<tr><td>'+num(s.stop_order)+'</td><td>'+esc(s.orders?.order_number||'—')+'</td><td>'+esc(s.orders?.customers?.full_name||'—')+'<small>'+esc(s.orders?.customers?.address||'')+'</small></td><td>'+esc(status[s.status]||s.status)+'</td></tr>'))+
    vehicleControl+cancelControl);
  const resolve=$('#resolve-vehicle');
  if(resolve)resolve.onclick=async()=>{
    const vehicleId=$('#modal select[name="replacement-vehicle"]').value;
    if(!vehicleId){notice('وسیله جایگزین را انتخاب کنید.',true);return;}
    const note=$('#vehicle-manager-note').value.trim();
    const {error}=await db.rpc('manager_resolve_vehicle_change',{p_assignment_id:id,p_approve:true,p_vehicle_id:vehicleId,p_note:note||null});
    if(error){notice(error.message,true);return;}
    $('#modal').remove();await refresh();notice('تغییر وسیله تأیید و ثبت شد.');
  };
  const rejectVehicle=$('#reject-vehicle');
  if(rejectVehicle)rejectVehicle.onclick=async()=>{
    const note=$('#vehicle-manager-note').value.trim();
    if(!note){notice('برای رد درخواست، دلیل را ثبت کنید.',true);return;}
    const {error}=await db.rpc('manager_resolve_vehicle_change',{p_assignment_id:id,p_approve:false,p_vehicle_id:null,p_note:note});
    if(error){notice(error.message,true);return;}
    $('#modal').remove();await refresh();notice('درخواست تغییر وسیله رد شد.');
  };
  const cancel=$('#cancel-offer');
  if(cancel)cancel.onclick=async()=>{
    const reason=$('#cancel-reason').value.trim();
    if(!reason){notice('دلیل لغو را ثبت کنید.',true);return;}
    const {error}=await db.rpc('manager_cancel_offered_assignment',{p_assignment_id:id,p_reason:reason});
    if(error){notice(error.message,true);return;}
    $('#modal').remove();await refresh();notice('فراخوان لغو شد و سفارش‌ها به صف آماده تخصیص برگشتند.');
  };
}
async function saveAlert(id) {
  const next=document.querySelector('[data-alert="'+id+'"]').value;
  const note=document.querySelector('[data-note="'+id+'"]').value;
  const user=(await db.auth.getUser()).data.user;
  const {error}=await db.from('route_alerts').update({status:next,reviewer_note:note,reviewer_id:user.id,reviewed_at:new Date().toISOString()}).eq('id',id);
  if(error)throw error;await refresh();notice('بررسی هشدار ثبت شد.');
}
async function editBranch(id) {
  const b=state.branches.find(x=>x.id===id);if(!b)return;
  formModal('تنظیم محدوده GPS شعبه',field('عرض جغرافیایی (Latitude)','latitude',b.latitude??'','number',true,'step="0.000001" min="-90" max="90"')+field('طول جغرافیایی (Longitude)','longitude',b.longitude??'','number',true,'step="0.000001" min="-180" max="180"')+field('شعاع مجاز (متر)','radius_m',b.radius_m||180,'number',true,'min="30" max="2000" step="1"')+field('نشانی','address',b.address||'')+field('لینک نقشه','maps_url',b.maps_url||'')+field('تلفن شعبه','phone',b.phone||'1899'),
    async f=>{
      const lat=Number(f.get('latitude')),lng=Number(f.get('longitude')),radius=Number(f.get('radius_m'));
      if(!Number.isFinite(lat)||lat < -90||lat>90)throw Error('عرض جغرافیایی معتبر نیست.');
      if(!Number.isFinite(lng)||lng < -180||lng>180)throw Error('طول جغرافیایی معتبر نیست.');
      if(!Number.isInteger(radius)||radius<30||radius>2000)throw Error('شعاع باید بین ۳۰ تا ۲۰۰۰ متر باشد.');
      const {error}=await db.from('branches').update({latitude:lat,longitude:lng,radius_m:radius,address:f.get('address').trim()||null,maps_url:f.get('maps_url').trim()||'',phone:f.get('phone').trim()||'1899'}).eq('id',id);
      if(error)throw error;
    });
}
async 
function newCourierAccount(){
 const branches=state.branches.filter(b=>b.is_active);
 const defaultBranch=branches.find(b=>b.id===state.activeBranchId)||branches[0];
 const fields=field("نام و نام خانوادگی پیک","full_name","","text",true,'maxlength="100"')+
  field("شماره موبایل پیک","phone","","tel",true,'inputmode="tel" placeholder="09123456789 یا +989123456789"')+
  field("کد پرسنلی (اختیاری)","employee_code","","text",false,'maxlength="40"')+
  selectField("شعبه اصلی پیک","branch_id",branches.map(b=>[b.id,b.name]),defaultBranch?.id||"");
 modal("ایجاد حساب پیک جدید",'<form id="courier-account-form" class="edit-form">'+
  '<p class="muted">سامانه برای پیک حساب ورود می‌سازد. شناسه و رمز اولیه هر دو شماره موبایل او خواهد بود.</p>'+
  fields+'<div class="form-actions"><button type="submit" class="primary">ساخت حساب و نمایش مشخصات ورود</button></div><small id="courier-account-error" role="alert"></small></form>');
 $('#courier-account-form').onsubmit=async e=>{
  e.preventDefault();const form=e.currentTarget,submit=form.querySelector('button[type="submit"]'),data=new FormData(form);
  submit.disabled=true;submit.textContent="در حال ساخت حساب…";$('#courier-account-error').textContent="";
  try{
   const {data:created,error}=await db.rpc("manager_create_courier_account",{
    full_name:String(data.get("full_name")||"").trim(),phone:String(data.get("phone")||"").trim(),
    employee_code:String(data.get("employee_code")||"").trim()||null,branch_id:data.get("branch_id")
   });
   if(error)throw error;
   if(!created?.username||!created?.initial_password)throw Error("حساب ساخته شد اما مشخصات ورود از سرور دریافت نشد؛ قبل از بستن این پنجره با پشتیبانی تماس بگیرید.");
   await refresh();
   const credential=esc(created.username),password=esc(created.initial_password),name=esc(created.display_name||data.get("full_name"));
   const panel=document.querySelector("#modal .modal");
   panel.innerHTML='<header><h2>حساب پیک ساخته شد</h2><button type="button" data-close>بستن</button></header>'+
    '<div class="credential-result"><p><b>'+name+'</b> با موفقیت به شعبه متصل شد.</p>'+
    '<p class="credential-warning">این مشخصات را به پیک تحویل دهید. رمز اولیه همان شماره موبایل است.</p>'+
    '<label>شناسه ورود</label><div class="credential-value"><code>'+credential+'</code><button type="button" data-copy="'+credential+'">کپی</button></div>'+
    '<label>رمز اولیه</label><div class="credential-value"><code>'+password+'</code><button type="button" data-copy="'+password+'">کپی</button></div>'+
    '<button type="button" class="primary credential-done" data-close>متوجه شدم</button></div>';
   panel.querySelectorAll("[data-close]").forEach(b=>b.onclick=()=>$("#modal")?.remove());
   panel.querySelectorAll("[data-copy]").forEach(b=>b.onclick=async()=>{const value=b.dataset.copy;try{await navigator.clipboard.writeText(value);b.textContent="کپی شد";}catch{b.textContent="کپی خودکار ممکن نیست";}});
  }catch(error){$('#courier-account-error').textContent=error?.message||"ساخت حساب انجام نشد.";submit.disabled=false;submit.textContent="ساخت حساب و نمایش مشخصات ورود";}
 };
}
function newBranchManager() {
 const branches=state.branches.filter(b=>b.is_active);
 const fields=field('نام و نام خانوادگی مسئول','full_name','','text',true,'maxlength="100"')+
  selectField('شعبه مسئول','branch_id',branches.map(b=>[b.id,b.name]));
 modal('ایجاد حساب مسئول شعبه','<form id="branch-manager-form" class="edit-form">'+
  '<p class="muted">شناسه ورود نام و نام خانوادگی مسئول است. رمز اولیه ثابت: 1077</p>'+
  fields+'<div class="form-actions"><button type="submit" class="primary">ایجاد حساب مسئول</button></div><small id="branch-manager-error" role="alert"></small></form>');
 $('#branch-manager-form').onsubmit=async e=>{
  e.preventDefault();const form=e.currentTarget,submit=form.querySelector('button[type="submit"]'),data=new FormData(form);
  submit.disabled=true;submit.textContent='در حال ایجاد حساب…';$('#branch-manager-error').textContent='';
  try{
   const {data:created,error}=await db.rpc('manager_create_branch_manager',{
    full_name:String(data.get('full_name')||'').trim(),branch_id:data.get('branch_id')
   });
   if(error)throw error;
   if(!created?.username||!created?.initial_password)throw Error('حساب ایجاد شد اما مشخصات ورود از سرور دریافت نشد.');
   await refresh();
   const panel=document.querySelector('#modal .modal');
   panel.innerHTML='<header><h2>حساب مسئول شعبه ساخته شد</h2><button type="button" data-close>بستن</button></header>'+
    '<div class="credential-result"><p><b>'+esc(created.display_name)+'</b> به شعبه متصل شد.</p>'+
    '<p class="credential-warning">این مشخصات را به مسئول تحویل دهید. رمز اولیه برای مسئولان ثابت است.</p>'+
    '<label>شناسه ورود</label><div class="credential-value"><code>'+esc(created.username)+'</code><button type="button" data-copy="'+esc(created.username)+'">کپی</button></div>'+
    '<label>رمز اولیه</label><div class="credential-value"><code>'+esc(created.initial_password)+'</code><button type="button" data-copy="'+esc(created.initial_password)+'">کپی</button></div>'+
    '<button type="button" class="primary credential-done" data-close>متوجه شدم</button></div>';
   panel.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>$('#modal')?.remove());
   panel.querySelectorAll('[data-copy]').forEach(b=>b.onclick=async()=>{try{await navigator.clipboard.writeText(b.dataset.copy);b.textContent='کپی شد';}catch{b.textContent='کپی خودکار ممکن نیست';}});
  }catch(error){$('#branch-manager-error').textContent=error?.message||'ایجاد حساب انجام نشد.';submit.disabled=false;submit.textContent='ایجاد حساب مسئول';}
 };
}
async function toggleBranchDispatch(branchId,active) {
  const {error}=await db.from('branches').update({dispatch_enabled:active}).eq('id',branchId);
  if(error){notice('تغییر وضعیت فعالیت شعبه انجام نشد: '+error.message,true);return;}
  await refresh();notice(active?'اعزام از این شعبه فعال شد.':'اعزام از این شعبه متوقف شد.');
}
async function toggleBranchManager(branchId,userId,active) {
  const {error}=await db.from('branch_manager_members').update({is_active:active}).eq('branch_id',branchId).eq('user_id',userId);
  if(error){notice('تغییر مدیر شعبه انجام نشد: '+error.message,true);return;}
  await refresh();
}
async function newSupportRequest() {
  const ready=state.orders.filter(o=>o.status==='ready');
  if(!ready.length){notice('سفارش آماده‌ای برای درخواست پشتیبانی وجود ندارد.',true);return;}
  try{await ensureServingBranches(ready);}catch(error){notice('ابتدا مختصات مشتری و شعبه‌های فعال را تکمیل کنید: '+error.message,true);return;}
  const orders=ready.map(o=>[o.id,o.order_number+' — '+(o.customers?.full_name||'مشتری')]);
  const branches=state.branches.map(b=>[b.id,b.name]);
  formModal('درخواست نیروی کمکی از شعبه دیگر',selectField('سفارش','order_id',orders)+selectField('شعبه مقصد','target_branch_id',branches)+field('تعداد پیک موردنیاز','driver_count','1','number',true,'min="1" max="20"')+selectField('وسیله پیشنهادی','vehicle_type',[['motorcycle','موتور'],['pickup','وانت'],['other','سایر']],'motorcycle')+field('شرح بار و دلیل درخواست','cargo_description','','text',true),
    async f=>{
      const order=ready.find(o=>o.id===f.get('order_id'));
      if(!order)throw Error('سفارش انتخابی معتبر نیست.');
      if(order.serving_branch_id===f.get('target_branch_id'))throw Error('شعبه مقصد باید با شعبه مسئول سفارش متفاوت باشد.');
      const count=Number(f.get('driver_count'));if(!Number.isInteger(count)||count<1||count>20)throw Error('تعداد پیک معتبر نیست.');
      const {error}=await db.rpc('manager_request_branch_support',{p_order_id:order.id,p_target_branch_id:f.get('target_branch_id'),p_driver_count:count,p_cargo_description:f.get('cargo_description').trim(),p_vehicle_type:f.get('vehicle_type')});
      if(error)throw error;
    });
}
async function reviewSupport(id,approve) {
  const reasons=[
    ['staff_shortage','کمبود پیک در شعبه خودم'],
    ['active_workload','تراکم مأموریت‌های فعال و نبود ظرفیت'],
    ['vehicle_unavailable','نبود وسیله نقلیه مناسب'],
    ['cargo_capacity','نبود ظرفیت حمل وزن یا حجم بار'],
    ['outside_service_area','خارج از محدوده خدمت‌رسانی شعبه'],
    ['other','سایر دلایل']
  ];
  const fields=(approve
    ? '<p>با تأیید این درخواست، اپراتور شعبه درخواست‌دهنده می‌تواند پیک‌های حاضر شعبه شما را برای مأموریت انتخاب کند.</p>'
    : '<label>علت رد درخواست<select name="reason_code" required>'+reasons.map(([v,l])=>'<option value="'+v+'">'+l+'</option>').join('')+'</select></label>')+
    '<label>توضیح تکمیلی (اختیاری)<textarea name="note" rows="2" placeholder="توضیح کوتاه برای شعبه درخواست‌دهنده"></textarea></label>';
  formModal(approve?'تأیید درخواست پشتیبانی':'رد درخواست پشتیبانی',fields,async f=>{
    const {error}=await db.rpc('manager_review_branch_support',{
      p_request_id:id,
      p_approve:approve,
      p_note:f.get('note').trim()||null,
      p_reason_code:approve?null:f.get('reason_code')
    });
    if(error)throw error;
  });
}
async function inviteSupport(id) {
  const r=state.supportRequests.find(x=>x.id===id);if(!r)return;
  const candidates=state.drivers.filter(d=>d.is_active&&d.home_branch_id===r.target_branch_id&&['present','available'].includes(d.operational_status)&&state.shifts.some(s=>s.driver_id===d.id&&s.branch_id===r.target_branch_id));
  if(!candidates.length){notice('در شعبه مقصد پیک حاضر و آزاد وجود ندارد.',true);return;}
  const options=candidates.map(d=>'<label class="check-row"><input type="checkbox" name="drivers" value="'+d.id+'"><span>'+esc(d.full_name)+' · '+esc(d.phone||'بدون تماس')+'</span></label>').join('');
  formModal('دعوت پیک‌های شعبه مقصد','<p>فقط پیک‌های حاضر شعبه مقصد نمایش داده می‌شوند. پس از تأیید مدیر شعبه مقصد و انتخاب پیک، حضور پیک الزامی است و دکمه رد یا لغو در اپ پیک وجود ندارد. لغو فقط توسط مدیر شعبه مجاز انجام می‌شود.</p><fieldset><legend>انتخاب پیک (حداکثر '+r.requested_driver_count+')</legend>'+options+'</fieldset>',
    async f=>{
      const ids=f.getAll('drivers');if(!ids.length)throw Error('حداقل یک پیک انتخاب کنید.');
      if(ids.length>r.requested_driver_count)throw Error('تعداد دعوت از مقدار درخواست بیشتر است.');
      const {error}=await db.rpc('manager_invite_support_drivers',{p_request_id:id,p_driver_ids:ids});if(error)throw error;
    });
}
async function cancelSupport(id) {
  const invite=state.supportInvites.find(x=>x.id===id);if(!invite)return;
  formModal('لغو فراخوان پیک','<p>این عملیات فقط برای مدیر شعبه اصلی پیک مجاز است.</p><label>دلیل لغو<input name="reason" required placeholder="دلیل را ثبت کنید"></label>',
    async f=>{
      const reason=f.get('reason').trim();if(!reason)throw Error('دلیل لغو الزامی است.');
      const {error}=await db.rpc('manager_cancel_support_invitation',{p_invitation_id:id,p_reason:reason});
      if(error)throw error;
    });
}
async function action(key) {
  if(key==='new-driver')return newCourierAccount();
  if(key==='new-branch-manager')return newBranchManager();
  if(key.startsWith('edit-branch:'))return editBranch(key.split(':')[1]);
  if(key.startsWith('toggle-branch-dispatch:')){const p=key.split(':');return toggleBranchDispatch(p[1],p[2]==='true');}
  if(key.startsWith('toggle-branch-manager:')){const p=key.split(':');return toggleBranchManager(p[1],p[2],p[3]==='true');}
  if(key.startsWith('edit-driver:'))return editDriver(key.split(':')[1]);
  if(key==='new-customer')return editCustomer();
  if(key.startsWith('edit-customer:'))return editCustomer(key.split(':')[1]);
  if(key==='new-order')return editOrder();
  if(key.startsWith('edit-order:'))return editOrder(key.split(':')[1]);
  if(key==='new-assignment')return newAssignment();
  if(key==='new-support-request')return newSupportRequest();
  if(key.startsWith('review-support-approve:'))return reviewSupport(key.split(':')[1],true);
  if(key.startsWith('review-support-reject:'))return reviewSupport(key.split(':')[1],false);
  if(key.startsWith('invite-support:'))return inviteSupport(key.split(':')[1]);
  if(key.startsWith('cancel-support:'))return cancelSupport(key.split(':')[1]);
  if(key==='closeout-today')return closeoutToday();
  if(key==='new-shopping-mission')return newShoppingMission();
  if(key.startsWith('set-shopping-fare:'))return setShoppingMissionFare(key.split(':')[1]);
  if(key.startsWith('cancel-shopping-mission:'))return cancelShoppingMission(key.split(':')[1]);
  if(key==='new-vehicle')return editVehicle();
  if(key.startsWith('edit-vehicle:'))return editVehicle(key.split(':')[1]);
  if(key==='new-rate')return newRate();
  if(key.startsWith('export-'))return csvExport(key.slice(7));
  if(key.startsWith('show-job:'))return showJob(key.split(':')[1]);
  if(key.startsWith('save-alert:')){try{await saveAlert(key.split(':')[1]);}catch(e){notice(e.message,true);}return;}
}
async function saveEarning(ev) {
  ev.preventDefault();if(state.busy)return;state.busy=true;
  const f=ev.currentTarget,fd=new FormData(f),fare=Number(fd.get('fare')),tip=Number(fd.get('tip')||0);
  if(!Number.isSafeInteger(fare)||fare<0||!Number.isSafeInteger(tip)||tip<0){state.busy=false;notice('مبالغ باید عدد صحیح و غیرمنفی باشند.',true);return;}
  const user=(await db.auth.getUser()).data.user;
  const old=state.earnings.find(e=>e.assignment_id===f.dataset.assignment);
  const {error}=await db.from('route_earnings').upsert({assignment_id:f.dataset.assignment,driver_id:f.dataset.driver,route_code:old?.route_code||'assignment:'+f.dataset.assignment,rate_snapshot_toman:old?.rate_snapshot_toman??fare,final_amount_toman:fare,tip_toman:tip,approved:true,entered_by:user.id,entered_at:new Date().toISOString()},{onConflict:'assignment_id'});
  state.busy=false;if(error){notice('خطا در ثبت: '+error.message,true);return;}await refresh();notice('کرایه و انعام ثبت شد.');
}
async function refresh(){await load();render();}
async function start() {
  const {data:{session}}=await db.auth.getSession();if(!session){login();return;}
  const {data:{user}}=await db.auth.getUser();
  state.currentUser=user||null;
  const metadata=user?.app_metadata||{};if(metadata.role!=='manager'){await db.auth.signOut();login();$('#err').textContent='این حساب دسترسی مدیریت سامانه را ندارد.';return;}
  shell();await load();render();
  db.channel('fleet-admin').on('postgres_changes',{event:'*',schema:'public',table:'drivers'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'branch_manager_members'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'customers'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'orders'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'assignments'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'assignment_stops'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'route_earnings'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'route_alerts'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'location_pings'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'vehicles'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'driver_route_rates'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'shifts'},payload=>{if(payload.eventType==='INSERT'){const d=state.drivers.find(x=>x.id===payload.new.driver_id);notice('اعلام حضور ثبت شد: '+(d?.full_name||'پیک'));}refresh();})
    .on('postgres_changes',{event:'*',schema:'public',table:'daily_settlements'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'branch_support_requests'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'branch_support_request_drivers'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'shopping_missions'},refresh)
    .on('postgres_changes',{event:'*',schema:'public',table:'shopping_mission_events'},refresh)
    .subscribe();
  if(!window.fleetGpsFreshnessTimer){window.fleetGpsFreshnessTimer=window.setInterval(async()=>{if(state.tab!=='overview'||state.busy||window.fleetGpsRefreshBusy)return;window.fleetGpsRefreshBusy=true;try{await refresh();}finally{window.fleetGpsRefreshBusy=false;}},30000);}
}
start();
