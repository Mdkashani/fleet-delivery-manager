# مدل داده Cloudflare — پروژه پیک

این مدل، معماری اجرایی و مستقل پروژه است.

## زیرساخت
- **Cloudflare Workers:** API، احراز هویت، اعتبارسنجی، کنترل دسترسی و state machine.
- **Cloudflare D1:** کاربران، نقش‌ها، شعب، پیک‌ها، وسایل، شیفت‌ها، مشتریان، سفارش‌ها، مأموریت‌ها، GPS، درآمد و تسویه.
- **Cloudflare R2:** فایل‌ها، تصاویر و رسیدها در صورت نیاز.
- **اپ Flutter و وب‌اپ:** فقط از API اختصاصی Worker استفاده می‌کنند.

## ساختار عملیاتی D1
migrationهای `0005_full_operations_schema.sql`, `0006_shopping_mission_settlement.sql` و `0007_remove_unused_legacy_tables.sql` در staging اجرا شده‌اند. جدول‌های اصلی:
- هویت: `users`, `sessions`, `profiles` (view)
- سازمان: `branches`, `branch_manager_members`
- پیک و شیفت: `drivers`, `vehicles`, `shifts`
- سفارش: `customers`, `orders`
- اعزام: `assignments`, `assignment_stops`, `branch_support_requests`, `branch_support_request_drivers`
- GPS: `location_pings`
- حسابداری: `driver_route_rates`, `route_earnings`, `daily_settlements`, `daily_settlement_items`, `daily_settlement_mission_items`, `daily_settlement_summary`, `ledger_entries`
- پایش: `route_alerts`, `audit_events`
- مأموریت فروشگاهی: `shopping_missions`, `shopping_mission_events`

## قواعد دسترسی
- مدیر کل: role=admin یا access_scope=global.
- مدیر شعبه: شعبه اصلی، عضویت صریح و پیک‌های پشتیبان دعوت‌شده.
- پیک: فقط داده‌های خودش و مأموریت‌های تخصیص‌یافته.
- تغییر وضعیت مأموریت، شیفت و GPS از مسیر RPC/Worker انجام می‌شود.

## شعب staging
- شعبه اصلی: اعزام فعال.
- تهران‌پارس: اعزام غیرفعال تا زمان تأیید ظرفیت و پیک فعال.
- مختصات و شعاع geofence در D1 ثبت شده‌اند.

## وضعیت داده
- هنگام اجرای migration، جداول عملیاتی بررسی‌شده خالی بودند.
- جدول‌های prototype خالی و آرشیو موقت GPS حذف شدند.
- هیچ نام یا جدول مرتبط با backend قبلی در D1 باقی نمانده است.
- رمزهای عبور قبلی قابل انتقال مستقیم نیستند؛ حساب‌ها باید با رمز جدید فعال شوند.

## محیط
- staging Worker: `peyk-api-staging`.
- staging D1: `peyk-staging`.
- production هنوز منتشر نشده است.
