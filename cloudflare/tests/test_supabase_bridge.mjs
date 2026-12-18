import test from 'node:test';
import assert from 'node:assert/strict';
import { verifySupabaseSession, isGlobalManager, resolveActiveCourierShift, resolveActiveShiftsForManager } from '../src/supabase-bridge.mjs';

const env = { SUPABASE_URL: 'https://example.supabase.co', SUPABASE_PUBLISHABLE_KEY: 'public-key' };
const request = token => new Request('https://worker.test/locations/ping', { headers: { Authorization: 'Bearer ' + token } });
const response = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

test('rejects missing bearer, missing config, and invalid Supabase sessions', async () => {
  assert.equal(await verifySupabaseSession(new Request('https://worker.test'), env, async () => response({})), null);
  assert.equal(await verifySupabaseSession(request('bad'), {}, async () => response({})), null);
  assert.equal(await verifySupabaseSession(request('bad'), env, async () => response({}, 401)), null);
});

test('accepts a valid Supabase session and preserves verified app metadata', async () => {
  const session = await verifySupabaseSession(request('valid-token'), env, async url => {
    assert.equal(url, env.SUPABASE_URL + '/auth/v1/user');
    return response({ id: 'auth-1', app_metadata: { role: 'manager', access_scope: 'global' } });
  });
  assert.equal(session.user.id, 'auth-1');
  assert.equal(isGlobalManager(session), true);
});

test('does not grant global map access to branch managers or ordinary users', () => {
  assert.equal(isGlobalManager({ user: { app_metadata: { role: 'manager', access_scope: 'branch' } } }), false);
  assert.equal(isGlobalManager({ user: { app_metadata: { role: 'courier', access_scope: 'own' } } }), false);
  assert.equal(isGlobalManager(null), false);
});

test('resolves only the authenticated driver and their active shift', async () => {
  const session = { token: 'valid-token', user: { id: 'auth-1' }, cfg: { base: env.SUPABASE_URL, key: env.SUPABASE_PUBLISHABLE_KEY } };
  const calls = [];
  const result = await resolveActiveCourierShift(session, 'driver-1', 'shift-1', async url => {
    calls.push(url);
    if (url.includes('/drivers?')) return response([{ id: 'driver-1', user_id: 'auth-1', full_name: 'Courier', home_branch_id: 'branch-1' }]);
    return response([{ id: 'shift-1', driver_id: 'driver-1', branch_id: 'branch-1', status: 'active' }]);
  });
  assert.equal(result.shift.id, 'shift-1');
  assert.equal(calls.length, 2);
  assert.match(calls[0], /user_id=eq\.auth-1/);
  assert.match(calls[1], /status=eq\.active/);
});

test('rejects a shift belonging to another driver, but allows an authorized cross-branch shift', async () => {
  const session = { token: 'valid-token', user: { id: 'auth-1' }, cfg: { base: env.SUPABASE_URL, key: env.SUPABASE_PUBLISHABLE_KEY } };
  const result = await resolveActiveCourierShift(session, 'driver-1', 'shift-foreign', async url => {
    if (url.includes('/drivers?')) return response([{ id: 'driver-1', user_id: 'auth-1', full_name: 'Courier', home_branch_id: 'branch-1' }]);
    return response([{ id: 'shift-foreign', driver_id: 'driver-2', branch_id: 'branch-2', status: 'active' }]);
  });
  assert.equal(result, null);
  const crossBranch = await resolveActiveCourierShift(session, 'driver-1', 'shift-support', async url => {
    if (url.includes('/drivers?')) return response([{ id: 'driver-1', user_id: 'auth-1', full_name: 'Courier', home_branch_id: 'branch-1' }]);
    return response([{ id: 'shift-support', driver_id: 'driver-1', branch_id: 'branch-2', status: 'active' }]);
  });
  assert.equal(crossBranch.shift.branch_id, 'branch-2');
});

test('manager active-shift lookup is scoped and returns only active shifts', async () => {
  const session = {token:'manager-token',user:{app_metadata:{role:'manager',access_scope:'global'}},cfg:{base:env.SUPABASE_URL,key:env.SUPABASE_PUBLISHABLE_KEY}};
  let requested;
  const rows = await resolveActiveShiftsForManager(session,'branch-2',async url=>{
    requested=url;
    return response([
      {id:'s1',driver_id:'d1',branch_id:'branch-2',status:'active'},
      {id:'s2',driver_id:'d2',branch_id:'branch-1',status:'ended'},
      {id:'s3',driver_id:'d3',branch_id:'branch-2',status:'active'}
    ]);
  });
  assert.match(requested,/branch_id=eq.branch-2/);
  assert.equal(rows.length,2);
  assert.equal(rows.every(row=>row.status==='active'&&row.branch_id==='branch-2'),true);
});

test('manager active-shift lookup fails closed when Supabase is unavailable', async () => {
  const session = {token:'manager-token',user:{app_metadata:{role:'manager',access_scope:'global'}},cfg:{base:env.SUPABASE_URL,key:env.SUPABASE_PUBLISHABLE_KEY}};
  assert.equal(await resolveActiveShiftsForManager(session,null,async()=>response({},503)),null);
});
