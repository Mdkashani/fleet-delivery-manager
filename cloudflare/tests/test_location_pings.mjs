import test from 'node:test';
import assert from 'node:assert/strict';
import { validateLocationPing, canSubmitLocation, canReadLocations } from '../src/location-pings.mjs';

const validPing = () => ({
  client_ping_id: 'device-123-1700000000',
  shift_id: 'shift-1',
  lat: 35.6939722,
  lng: 51.4885794,
  accuracy_m: 12.5,
  speed_mps: 4.2,
  heading_deg: 180,
  recorded_at: '2026-12-17T04:00:00.000Z'
});

test('accepts a valid GPS ping and normalizes its timestamp', () => {
  const result = validateLocationPing(validPing());
  assert.equal(result.ok, true);
  assert.equal(result.data.lat, 35.6939722);
  assert.equal(result.data.accuracy, 12.5);
});

test('rejects invalid coordinates, accuracy, future time and malformed identifiers', () => {
  assert.equal(validateLocationPing({ ...validPing(), lat: 91 }).ok, false);
  assert.equal(validateLocationPing({ ...validPing(), lng: -181 }).ok, false);
  assert.equal(validateLocationPing({ ...validPing(), accuracy_m: -1 }).ok, false);
  assert.equal(validateLocationPing({ ...validPing(), recorded_at: 'tomorrow' }).ok, false);
  assert.equal(validateLocationPing({ ...validPing(), shift_id: '' }).ok, false);
});

test('accepts optional speed and heading only within physical bounds', () => {
  assert.equal(validateLocationPing({ ...validPing(), speed_mps: null, heading_deg: null }).ok, true);
  assert.equal(validateLocationPing({ ...validPing(), speed_mps: -2 }).ok, false);
  assert.equal(validateLocationPing({ ...validPing(), heading_deg: 361 }).ok, false);
});

test('only courier accounts may submit GPS pings', () => {
  assert.equal(canSubmitLocation({ id: 'c1', role: 'courier' }), true);
  assert.equal(canSubmitLocation({ id: 'm1', role: 'manager' }), false);
  assert.equal(canSubmitLocation(null), false);
});

test('admin can read all branches; manager is restricted to their own branch', () => {
  assert.equal(canReadLocations({ id: 'a1', role: 'admin' }, 'branch-2'), true);
  assert.equal(canReadLocations({ id: 'm1', role: 'manager', branch_id: 'branch-1' }, 'branch-1'), true);
  assert.equal(canReadLocations({ id: 'm1', role: 'manager', branch_id: 'branch-1' }, 'branch-2'), false);
  assert.equal(canReadLocations({ id: 'c1', role: 'courier' }, 'branch-1'), false);
});


test('accepts ISO timestamps with explicit numeric timezone offsets', () => {
  const result = validateLocationPing({ ...validPing(), recorded_at: '2026-12-17T07:30:00.000+03:30' });
  assert.equal(result.ok, true);
  assert.equal(result.data.recordedAt, '2026-12-17T04:00:00.000Z');
});
