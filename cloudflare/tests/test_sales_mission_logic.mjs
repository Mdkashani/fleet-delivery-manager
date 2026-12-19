import test from 'node:test';
import assert from 'node:assert/strict';
import { validateMissionDraft, validateFare, transitionMission } from '../src/sales-missions.mjs';

test('valid mission draft requires explicit timezone and complete destination coordinates', () => {
  const result = validateMissionDraft({
    courier_id: 'c1', branch_id: 'b1', destination: 'بازار تهران',
    description: 'خرید اقلام فروشگاه', scheduled_at: '2026-12-20T08:00:00+03:30',
    destination_latitude: 35.68, destination_longitude: 51.41
  });
  assert.equal(result.ok, true);
  assert.equal(result.data.lat, 35.68);
});

test('rejects partial coordinates, invalid time and blank destination', () => {
  const base = { courier_id: 'c1', branch_id: 'b1', destination: 'بازار', description: 'خرید', scheduled_at: '2026-12-20T08:00:00Z' };
  assert.equal(validateMissionDraft({ ...base, destination_latitude: 35 }).ok, false);
  assert.equal(validateMissionDraft({ ...base, scheduled_at: 'tomorrow' }).ok, false);
  assert.equal(validateMissionDraft({ ...base, destination: ' ' }).ok, false);
});

test('fare accepts only safe non-negative integer Toman', () => {
  assert.equal(validateFare(250000).ok, true);
  assert.equal(validateFare(0).ok, false);
  assert.equal(validateFare(-1).ok, false);
  assert.equal(validateFare(12.5).ok, false);
  assert.equal(validateFare(Number.MAX_SAFE_INTEGER + 1).ok, false);
});

test('courier must request fare, then manager sets it, then courier accepts', () => {
  assert.equal(transitionMission({ action: 'request_fare', status: 'awaiting_fare', role: 'courier' }).nextStatus, 'fare_requested');
  assert.equal(transitionMission({ action: 'set_fare', status: 'fare_requested', role: 'manager' }).nextStatus, 'offered');
  assert.equal(transitionMission({ action: 'respond', status: 'offered', role: 'courier', accept: true }).nextStatus, 'accepted');
});

test('mission cannot be accepted before fare is offered or completed before start', () => {
  assert.throws(() => transitionMission({ action: 'respond', status: 'awaiting_fare', role: 'courier', accept: true }));
  assert.throws(() => transitionMission({ action: 'complete', status: 'accepted', role: 'courier' }));
});

test('only managers can set fare and cancel; started mission cannot be cancelled by ordinary cancel', () => {
  assert.throws(() => transitionMission({ action: 'set_fare', status: 'fare_requested', role: 'courier' }));
  assert.throws(() => transitionMission({ action: 'cancel', status: 'in_progress', role: 'manager' }));
});

test('fare request and completion retries are idempotent', () => {
  assert.equal(transitionMission({ action: 'request_fare', status: 'fare_requested', role: 'courier' }).idempotent, true);
  assert.equal(transitionMission({ action: 'complete', status: 'completed', role: 'courier' }).idempotent, true);
});


test('a courier cannot accept or start a shopping mission while another assignment or mission is active', async () => {
  const { canCourierTakeShoppingMission } = await import('../src/sales-missions.mjs');
  assert.equal(canCourierTakeShoppingMission({}), true);
  assert.equal(canCourierTakeShoppingMission({ hasActiveAssignment: true }), false);
  assert.equal(canCourierTakeShoppingMission({ hasOtherActiveMission: true }), false);
  assert.equal(canCourierTakeShoppingMission({ hasActiveAssignment: true, hasOtherActiveMission: true }), false);
});
