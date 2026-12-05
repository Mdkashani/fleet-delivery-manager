# Driver app implementation status

Flutter source: `mobile/lib/main.dart`

## Implemented in source

- [x] Supabase Auth phone/password sign-in; Iranian mobile numbers are normalized to `+98`.
- [x] Driver profile is resolved by authenticated user ID; inactive or unlinked driver accounts are blocked.
- [x] Shift start and finish use server RPCs; the server records timestamps and validates the driver's home branch.
- [x] Branch geofence is enforced server-side from `public.branches.latitude`, `longitude`, and `radius_m`; the app cannot override the coordinates.
- [x] Vehicle selection at shift start; the server verifies the vehicle belongs to the driver.
- [x] Mission list, accept/decline, and structured mandatory decline reasons.
- [x] Ordered stop workflow: arrived, delivered, or failed with a mandatory reason.
- [x] Return start and mission completion use server RPCs; a driver cannot directly cancel an accepted mission.
- [x] Manager-approved cross-branch support dispatch is shown in the driver's mission screen and triggers a local notification.
- [x] After the destination branch manager approves a support request and the source branch assigns a driver, the cross-branch dispatch is mandatory; the driver cannot reject or cancel it. A manager with authority over the driver's branch controls cancellation.
- [x] GPS foreground service records location periodically during an active shift.
- [x] GPS points are queued locally in SharedPreferences and retried through the idempotent server ingestion RPC; queue is capped at 1,000 records.
- [x] Supabase Realtime assignment/support events trigger local Android notifications while the app's realtime connection is active.
- [x] Destination navigation opens the Neshan web/app route externally using the current position and destination coordinates.
- [x] Driver earnings screen displays approved fare/tip totals plus daily and monthly summaries and completed-mission counts.

## Confirmed live database configuration

- [x] Branch 1 geofence: latitude `35.6939722`, longitude `51.4885794`, radius `180m`.
- [x] Tehran-Pars branch geofence: latitude `35.726777`, longitude `51.522479`, radius `180m`.
- [x] Branch 1 dispatch is enabled.
- [x] Tehran-Pars branch is active but dispatch is disabled.
- [x] Server RPC `driver_start_shift` checks the driver's home branch, coordinates, radius, active vehicle ownership, and duplicate active shifts.
- [x] Branch-support rejection reasons are recorded by the destination branch manager in `branch_support_requests.review_reason_code`.

## Remaining work

- [ ] Physical Android device testing: login, permissions, check-in/out, mission transitions, and notification behavior.
- [ ] Verify background GPS survives screen lock, battery optimization, app restart, and intermittent connectivity on the target Android devices.
- [ ] Verify Neshan handoff on a device with Neshan installed and without it.
- [ ] FCM/push delivery when the app is closed or its Realtime connection is unavailable.
- [ ] Embedded Neshan map and turn-by-turn navigation; current implementation opens Neshan externally.
- [x] Recent completed-mission earnings history is displayed with approved fare/tip amounts or a clear 'not yet entered' state.
- [x] Daily/monthly summary, completed-mission counts, and the latest settlement records are displayed.
- [ ] Full transaction filters (date range/status) and detailed adjustment history remain.
- [ ] Manager-side audible attendance alert; the original supplied sound file is not present in the repository, so no substitute sound is used.
- [ ] Create manager and driver Auth accounts, enable Phone provider, and connect each driver account to its driver profile.
- [ ] End-to-end test with real orders, two branches, managers, and drivers.
- [ ] Verify all Android release workflow steps and confirm the APK asset is published before distributing it.

## Important implementation boundaries

- The check-in geofence is read from `public.branches`; do not configure a second competing geofence table for the same flow.
- Never put a Supabase service-role/secret key in the Android app.
- Realtime local notifications are not equivalent to push notifications; they require an active app connection.
- A successful CI build is not proof of correct GPS behavior on a physical device.


## CI recheck — 2026-12-05 02:45 UTC (authoritative)

- [x] Android source formatting passed in run 113.
- [x] Flutter static analysis passed in run 113.
- [x] Release APK compilation passed in run 113; generated file was 53.4 MB.
- [x] Confirmed run 113 failed only at the GitHub Actions artifact-upload step with the explicit error that artifact storage quota was exhausted.
- [x] Removed the quota-bound Actions artifact upload step; successful Android builds now proceed directly to a commit-specific private GitHub Release. Release upload is skipped for pull requests.
- [ ] Verify a new Android run reaches the runner, builds the APK, and publishes the private Release asset. Run 114 failed before any job step started; GitHub returned no job logs or step details, so its cause is not confirmed.
- [ ] Download and install the published APK on a physical Android device.
- [!] No APK release asset is currently confirmed. The successful compile from run 113 was not retained as an Actions artifact and no GitHub Release was created.

The Android application source is not considered fully verified until a new build is completed and its private Release asset is visible.


- [x] Added a recent completed-mission earnings list in the driver app source.
- [!] Android run 115 also failed before any step started; no logs or compiler output were provided. The new earnings-history UI has not yet been verified by CI.
