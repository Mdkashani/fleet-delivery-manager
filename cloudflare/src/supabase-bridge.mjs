function bearer(request) {
  const value = request.headers.get('Authorization') || '';
  return value.startsWith('Bearer ') ? value.slice(7).trim() : '';
}

function config(env) {
  const base = String(env.SUPABASE_URL || '').replace(/\/+$/, '');
  const key = String(env.SUPABASE_PUBLISHABLE_KEY || '');
  return base && key ? { base, key } : null;
}

async function supabaseRequest(url, token, cfg, fetchImpl) {
  return fetchImpl(url, {
    headers: {
      apikey: cfg.key,
      Authorization: 'Bearer ' + token,
      Accept: 'application/json'
    }
  });
}

export async function verifySupabaseSession(request, env, fetchImpl = fetch) {
  const token = bearer(request);
  const cfg = config(env);
  if (!token || !cfg) return null;
  try {
    const response = await supabaseRequest(cfg.base + '/auth/v1/user', token, cfg, fetchImpl);
    if (!response.ok) return null;
    const user = await response.json();
    if (!user || typeof user.id !== 'string' || !user.id) return null;
    return { token, user, cfg };
  } catch {
    return null;
  }
}

export function isGlobalManager(session) {
  const metadata = session?.user?.app_metadata || {};
  return metadata.role === 'manager' && metadata.access_scope === 'global';
}

export async function resolveActiveCourierShift(session, driverId, shiftId, fetchImpl = fetch) {
  if (!session?.user?.id || !session?.token || !session?.cfg || !driverId || !shiftId) return null;
  const { base, key } = session.cfg;
  const driverUrl = new URL(base + '/rest/v1/drivers');
  driverUrl.searchParams.set('select', 'id,user_id,full_name,home_branch_id');
  driverUrl.searchParams.set('id', 'eq.' + driverId);
  driverUrl.searchParams.set('user_id', 'eq.' + session.user.id);
  driverUrl.searchParams.set('limit', '1');
  try {
    const driverResponse = await supabaseRequest(driverUrl.toString(), session.token, {base,key}, fetchImpl);
    if (!driverResponse.ok) return null;
    const drivers = await driverResponse.json();
    const driver = Array.isArray(drivers) ? drivers[0] : null;
    if (!driver?.id || !driver.home_branch_id) return null;

    const shiftUrl = new URL(base + '/rest/v1/shifts');
    shiftUrl.searchParams.set('select', 'id,driver_id,branch_id,status');
    shiftUrl.searchParams.set('id', 'eq.' + shiftId);
    shiftUrl.searchParams.set('driver_id', 'eq.' + driver.id);
    shiftUrl.searchParams.set('status', 'eq.active');
    shiftUrl.searchParams.set('limit', '1');
    const shiftResponse = await supabaseRequest(shiftUrl.toString(), session.token, {base,key}, fetchImpl);
    if (!shiftResponse.ok) return null;
    const shifts = await shiftResponse.json();
    const shift = Array.isArray(shifts) ? shifts[0] : null;
    if (!shift?.id || shift.driver_id !== driver.id || !shift.branch_id || shift.status !== 'active') return null;
    return { driver, shift };
  } catch {
    return null;
  }
}

export async function resolveActiveShiftsForManager(session, branchId = null, fetchImpl = fetch) {
  if (!isGlobalManager(session) || !session?.token || !session?.cfg) return [];
  const url = new URL(session.cfg.base + '/rest/v1/shifts');
  url.searchParams.set('select', 'id,driver_id,branch_id,status');
  url.searchParams.set('status', 'eq.active');
  url.searchParams.set('limit', '500');
  if (branchId) url.searchParams.set('branch_id', 'eq.' + branchId);
  try {
    const response = await supabaseRequest(url.toString(), session.token, session.cfg, fetchImpl);
    if (!response.ok) return null;
    const rows = await response.json();
    if (!Array.isArray(rows)) return null;
    return rows.filter(row => row?.id && row?.driver_id && row?.branch_id && row.status === 'active');
  } catch {
    return null;
  }
}
