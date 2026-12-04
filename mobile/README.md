# Android Driver App — implementation contract

The driver client must be a native Flutter/Android app, not browser-only tracking.

Required: manager-provisioned login; driver profile and assigned vehicle; store geofence check-in; Android foreground location service with persistent notification; location queue and retry when offline; assigned customer/order list only; ordered stops; server-confirmed Arrived / Delivered / Delivery failed actions; shared server-derived progress counter (1/3 delivered, 2 remaining); delivery timestamp and coordinates; stop tracking at shift end.

Request foreground location permission with a clear explanation, then background location only when required by the Android version and approved workflow. Never track outside an active shift/assignment. Use only a publishable Supabase key in the app; never embed service-role keys.

Current repository status (2026-12-04): an initial Flutter app exists with Supabase email/password login, driver profile lookup, shift check-in/out, assigned mission list, and server RPC-based accept/decline, ordered stop transitions, delivery failure, return and completion. A GitHub Actions workflow generates the missing Android platform scaffolding and attempts a release APK build. The foreground GPS service is an initial implementation only: offline location queue, reliable background-session recovery, push notifications, in-app navigation, finance screens and physical-device tests remain outstanding. Do not use operationally until migrations are applied to the dedicated Supabase project, CI succeeds, RLS is tested and a real Android device test is passed.

## Driver app additions (2026-12-04)
- Select an assigned active vehicle before shift start; the server validates ownership.
- GPS points are queued locally and retried through an idempotent server RPC.
- Server-side store geofence blocks check-in outside the configured radius.
- Approved fare and tip totals are shown in the driver home screen.
- New offered assignments can raise a local notification while Supabase Realtime is connected.
- Destination coordinates can be handed to the Android map handler; set Neshan as the default app for location links to use it. Embedded Neshan navigation SDK and FCM push are not included yet.

Apply migrations 001 through 005 in order. Migration 005 requires the manager to configure `store_geofence` before drivers can check in. Physical Android testing and successful CI artifact generation remain mandatory before operational use.
