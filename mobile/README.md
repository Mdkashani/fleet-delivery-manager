# Android Driver App — implementation contract

The driver client must be a native Flutter/Android app, not browser-only tracking.

Required: manager-provisioned login; driver profile and assigned vehicle; store geofence check-in; Android foreground location service with persistent notification; location queue and retry when offline; assigned customer/order list only; ordered stops; server-confirmed Arrived / Delivered / Delivery failed actions; shared server-derived progress counter (1/3 delivered, 2 remaining); delivery timestamp and coordinates; stop tracking at shift end.

Request foreground location permission with a clear explanation, then background location only when required by the Android version and approved workflow. Never track outside an active shift/assignment. Use only a publishable Supabase key in the app; never embed service-role keys.

Native Flutter source, Android manifest, foreground service, offline queue and physical-device tests are not yet implemented.