# ساخت APK

از این پوشه اجرا کنید:

```bash
flutter pub get
dart format lib/main.dart lib/cloudflare_api.dart
flutter analyze
flutter build apk --release --dart-define=CLOUDFLARE_API_URL=https://YOUR-WORKER.workers.dev
```

نشانی Worker باید متعلق به محیط staging یا production موردنظر باشد. کلید یا رمز محرمانه در APK قرار نمی‌گیرد. تست فیزیکی Android برای تأیید GPS پس‌زمینه الزامی است.
