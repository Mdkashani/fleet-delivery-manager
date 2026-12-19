export const MISSION_STATUSES = Object.freeze([
  'draft', 'awaiting_fare', 'fare_requested', 'offered', 'accepted',
  'in_progress', 'completed', 'declined', 'cancelled'
]);

const MANAGER_ROLES = new Set(['admin', 'manager']);

export function canCourierTakeShoppingMission({hasActiveAssignment=false,hasOtherActiveMission=false}={}) {
  return !hasActiveAssignment && !hasOtherActiveMission;
}

export function validateMissionDraft(input) {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return { ok: false, error: 'بدنه درخواست نامعتبر است.' };
  }
  const courierId = typeof input.courier_id === 'string' ? input.courier_id.trim() : '';
  const branchId = typeof input.branch_id === 'string' ? input.branch_id.trim() : '';
  const destination = typeof input.destination === 'string' ? input.destination.trim() : '';
  const description = typeof input.description === 'string' ? input.description.trim() : '';
  const scheduledAt = typeof input.scheduled_at === 'string' ? input.scheduled_at.trim() : '';
  if (!courierId || !branchId) return { ok: false, error: 'انتخاب پیک و شعبه الزامی است.' };
  if (destination.length < 2 || destination.length > 500) return { ok: false, error: 'مقصد باید بین ۲ تا ۵۰۰ نویسه باشد.' };
  if (description.length < 2 || description.length > 1000) return { ok: false, error: 'شرح مأموریت باید بین ۲ تا ۱۰۰۰ نویسه باشد.' };
  if (!scheduledAt || !/(Z|[+-]\d{2}:\d{2})$/i.test(scheduledAt) || !Number.isFinite(Date.parse(scheduledAt))) {
    return { ok: false, error: 'تاریخ و ساعت باید ISO 8601 و دارای منطقه زمانی باشد.' };
  }
  const lat = input.destination_latitude == null || input.destination_latitude === '' ? null : Number(input.destination_latitude);
  const lng = input.destination_longitude == null || input.destination_longitude === '' ? null : Number(input.destination_longitude);
  if ((lat === null) !== (lng === null)) return { ok: false, error: 'عرض و طول جغرافیایی باید با هم ثبت شوند.' };
  if (lat !== null && (!Number.isFinite(lat) || lat < -90 || lat > 90)) return { ok: false, error: 'عرض جغرافیایی معتبر نیست.' };
  if (lng !== null && (!Number.isFinite(lng) || lng < -180 || lng > 180)) return { ok: false, error: 'طول جغرافیایی معتبر نیست.' };
  return { ok: true, data: { courierId, branchId, destination, description, scheduledAt, lat, lng } };
}

export function validateFare(value) {
  const fare = typeof value === 'number' ? value : Number(value);
  if (!Number.isSafeInteger(fare) || fare <= 0) return { ok: false, error: 'کرایه باید عدد صحیح و بیشتر از صفر بر حسب تومان باشد.' };
  return { ok: true, fare };
}

export function transitionMission({ action, status, role, accept }) {
  if (action === 'request_fare') {
    if (role !== 'courier') throw new Error('فقط پیک مأموریت می‌تواند کرایه را استعلام کند.');
    if (status === 'fare_requested') return { nextStatus: status, eventType: null, idempotent: true };
    if (status !== 'awaiting_fare') throw new Error('در این وضعیت امکان استعلام کرایه وجود ندارد.');
    return { nextStatus: 'fare_requested', eventType: 'fare_requested' };
  }
  if (action === 'set_fare') {
    if (!MANAGER_ROLES.has(role)) throw new Error('فقط مدیر مجاز به تعیین کرایه است.');
    if (!['awaiting_fare', 'fare_requested', 'offered'].includes(status)) throw new Error('پس از پذیرش پیک، کرایه قابل تغییر نیست.');
    return { nextStatus: 'offered', eventType: status === 'offered' ? 'fare_changed' : 'fare_set' };
  }
  if (action === 'respond') {
    if (role !== 'courier') throw new Error('فقط پیک مأموریت می‌تواند پاسخ دهد.');
    if (status !== 'offered') throw new Error('ابتدا باید کرایه توسط مدیر اعلام شود.');
    return { nextStatus: accept ? 'accepted' : 'declined', eventType: accept ? 'accepted' : 'declined' };
  }
  if (action === 'start') {
    if (role !== 'courier') throw new Error('فقط پیک مأموریت می‌تواند آن را شروع کند.');
    if (status !== 'accepted') throw new Error('شروع مأموریت فقط پس از پذیرش مجاز است.');
    return { nextStatus: 'in_progress', eventType: 'started' };
  }
  if (action === 'complete') {
    if (role !== 'courier') throw new Error('فقط پیک مأموریت می‌تواند آن را تکمیل کند.');
    if (status === 'completed') return { nextStatus: status, eventType: null, idempotent: true };
    if (status !== 'in_progress') throw new Error('تکمیل مأموریت فقط پس از شروع مجاز است.');
    return { nextStatus: 'completed', eventType: 'completed' };
  }
  if (action === 'cancel') {
    if (!MANAGER_ROLES.has(role)) throw new Error('فقط مدیر مجاز به لغو مأموریت است.');
    if (!['draft', 'awaiting_fare', 'fare_requested', 'offered', 'accepted'].includes(status)) {
      throw new Error('مأموریت شروع‌شده یا تکمیل‌شده از این مسیر قابل لغو نیست.');
    }
    return { nextStatus: 'cancelled', eventType: 'cancelled' };
  }
  throw new Error('عملیات مأموریت ناشناخته است.');
}
