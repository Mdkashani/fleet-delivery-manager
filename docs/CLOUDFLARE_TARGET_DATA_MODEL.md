# مدل داده Cloudflare — پروژه پیک

این مدل، مقصد اجرایی پروژه است؛ Supabase دیگر بخشی از معماری هدف نیست.

## زیرساخت
- **Cloudflare Workers:** API، احراز هویت، اعتبارسنجی، کنترل دسترسی و state machine.
- **Cloudflare D1:** کاربران، نقش‌ها، شعب، پیک‌ها، وسایل، شیفت‌ها، مشتریان، سفارش‌ها، مأموریت‌ها، GPS، درآمد و تسویه.
- **Cloudflare R2:** فایل‌ها، تصاویر و رسیدها در صورت فعال‌شدن نیاز ذخیره‌سازی.
- **اپ Flutter و وب‌اپ:** فقط از API اختصاصی Worker استفاده می‌کنند.

## ساختار عملیاتی D1
migration شماره `0005_full_operations_schema.sql` در staging اجرا شده است. جدول‌های اصلی:
- هویت: `users`, `sessions`, `profiles` (view)
- سازمان: `branches`, `branch_manager_members`
- پیک و شیفت: `drivers`, `vehicles`, `shifts`
- سفارش: `customers`, `orders`
- اعزام: `assignments`, `assignment_stops`, `branch_support_requests`, `branch_support_request_drivers`
- GPS: `location_pings`, `legacy_location_pings`
- حسابداری: `driver_route_rates`, `route_earnings`, `daily_settlements`, `daily_settlement_items`, `ledger_entries`
- پایش: `route_alerts`, `audit_events`
- مأموریت فروشگاهی: `shopping_missions`, `shopping_mission_events`

## قواعد دسترسی
- مدیر کل: role=admin یا access_scope=global.
- مدیر شعبه: فقط شعبه اصلی، شعبه‌های عضو و داده پشتیبانی بین‌شعبه‌ای مجاز.
- پیک: فقط داده‌های خودش و مأموریت‌های تخصیص‌یافته.
- تغییر وضعیت مأموریت، شیفت و GPS از مسیر RPC/Worker انجام می‌شود؛ UI مستقیماً state machine را دور نمی‌زند.

## شعب staging
- شعبه اصلی: اعزام فعال.
- تهران‌پارس: اعزام غیرفعال تا زمان تأیید ظرفیت و پیک فعال.
- شعاع geofence از ستون `radius_m` خوانده می‌شود؛ مختصات شعبه باید قبل از check-in معتبر باشد.

## وضعیت داده
- هنگام اجرای migration، جداول عملیاتی بررسی‌شده شامل users، shifts، GPS، سفارش‌ها، مأموریت‌ها و دفتر حساب خالی بودند.
- هیچ سابقه عملیاتی از D1 حذف نشد.
- رمزهای عبور قبلی سرویس خارجی قابل کپی مستقیم به هش PBKDF2 این Worker نیستند؛ حساب‌ها باید از مسیر فعال‌سازی یا بازنشانی رمز ایجاد شوند.

## Migration
- فایل D1: `cloudflare/migrations/0005_full_operations_schema.sql`
- محیط اجراشده: `peyk-staging`
- migration production اجرا نشده است.
- پیش از production باید حساب مدیر اولیه، داده پایه، مجوزها، CORS و تست انتها‌به‌انتها تأیید شوند.
