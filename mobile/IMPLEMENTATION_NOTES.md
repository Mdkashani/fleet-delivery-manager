# Driver app implementation notes

The current Flutter source is in `lib/main.dart`.

Implemented in source:
- Supabase Auth email/password sign-in for manager-provisioned accounts
- Driver profile lookup through the authenticated user ID
- Server-side shift start and finish RPCs
- Mission list, accept/decline with reason
- Ordered stop arrival, delivered and failed transitions
- Server-side return start and mission completion
- Foreground location service starter and periodic GPS insert

Database migrations required, in order after the base schema:
1. `202612040001_add_driver_tips.sql`
2. `202612040002_driver_workflow_rpc.sql`
3. `202612040003_driver_workflow_hardening.sql`
4. `202612040004_driver_checkin_rpc.sql`
5. `202612040005_driver_gps_queue_geofence_vehicle.sql`

Not yet complete:
- Offline GPS queue/retry with local SharedPreferences queue and idempotent RPC ingestion (device/network verification pending)
- Server-side store geofence enforcement via store_geofence (manager configuration and live verification pending)
- Active vehicle selection at shift start (changing during a shift is not implemented)
- Android geo-intent handoff for destination navigation; embedded Neshan SDK/turn-by-turn UI remains pending
- Approved fare/tip summary card (detailed history and date filters remain pending)
- Supabase Realtime assignment alert with local Android notification; FCM push remains pending
- Physical-device verification of Android background tracking
- Supabase deployment, RLS verification and end-to-end operational testing

The CI workflow creates the Android platform scaffolding and builds an APK artifact. A successful CI run is not a substitute for installing and testing on a physical Android device.

## Migration 005 operational note
Before allowing driver check-in, insert the actual store coordinates into `public.store_geofence` as a manager. The new server RPC fails closed if no geofence row exists. Never place service-role credentials in the Android build.
