# Build APK
Run from this directory with Flutter 3.24+:

```bash
flutter pub get
flutter build apk --release --dart-define=SUPABASE_URL=https://mopgnxfdmjiyxfelfsiq.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_PUBLISHABLE_KEY --dart-define=STORE_LAT=YOUR_STORE_LAT --dart-define=STORE_LNG=YOUR_STORE_LNG
```
The publishable key is intended for client use and must be protected by RLS. Never put a service-role key in the APK. Physical Android testing and security hardening are mandatory before operational use.