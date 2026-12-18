const isoDate = value => typeof value === 'string'
  && value.length <= 40
  && /(?:Z|[+-]\\d{2}:\\d{2})$/i.test(value)
  && Number.isFinite(Date.parse(value));

export function validateLocationPing(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return { ok: false, error: 'بدنه درخواست نامعتبر است.' };
  }
  const clientPingId = typeof input.client_ping_id === 'string' ? input.client_ping_id.trim() : '';
  const shiftId = typeof input.shift_id === 'string' ? input.shift_id.trim() : '';
  const lat = Number(input.lat), lng = Number(input.lng), accuracy = Number(input.accuracy_m);
  const speed = input.speed_mps == null ? null : Number(input.speed_mps);
  const heading = input.heading_deg == null ? null : Number(input.heading_deg);
  if (!clientPingId || clientPingId.length > 160 || !shiftId || shiftId.length > 128) {
    return { ok: false, error: 'شناسه موقعیت یا شیفت معتبر نیست.' };
  }
  if (!Number.isFinite(lat) || lat < -90 || lat > 90 || !Number.isFinite(lng) || lng < -180 || lng > 180) {
    return { ok: false, error: 'مختصات جغرافیایی معتبر نیست.' };
  }
  if (!Number.isFinite(accuracy) || accuracy < 0 || accuracy > 10000) {
    return { ok: false, error: 'دقت GPS معتبر نیست.' };
  }
  if (speed !== null && (!Number.isFinite(speed) || speed < 0 || speed > 150)) {
    return { ok: false, error: 'سرعت GPS معتبر نیست.' };
  }
  if (heading !== null && (!Number.isFinite(heading) || heading < 0 || heading > 360)) {
    return { ok: false, error: 'جهت حرکت معتبر نیست.' };
  }
  if (!isoDate(input.recorded_at) || Date.parse(input.recorded_at) > Date.now() + 300000) {
    return { ok: false, error: 'زمان ثبت موقعیت معتبر نیست.' };
  }
  return { ok: true, data: { clientPingId, shiftId, lat, lng, accuracy, speed, heading, recordedAt: new Date(input.recorded_at).toISOString() } };
}

export function canSubmitLocation(user) {
  return !!user && user.role === 'courier' && !!user.id;
}

export function canReadLocations(user, requestedBranchId = null) {
  if (!user || !user.id) return false;
  if (user.role === 'admin' || user.access_scope === 'global') return true;
  if (user.role !== 'manager' || !user.branch_id) return false;
  return requestedBranchId == null || requestedBranchId === user.branch_id;
}
