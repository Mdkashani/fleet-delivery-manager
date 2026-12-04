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

Not yet complete:
- Offline GPS queue/retry and idempotent ping ingestion
- Server-side store geofence configuration
- Vehicle selection in the driver app
- In-app turn-by-turn navigation
- Driver fare/tip and shift-summary screens
- Push notifications
- Physical-device verification of Android background tracking
- Supabase deployment, RLS verification and end-to-end operational testing

The CI workflow creates the Android platform scaffolding and builds an APK artifact. A successful CI run is not a substitute for installing and testing on a physical Android device.
