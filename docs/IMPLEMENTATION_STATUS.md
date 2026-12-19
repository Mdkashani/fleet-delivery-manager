# وضعیت اجرایی پروژه پیک

آخرین بازبینی: ۱۹ دسامبر ۲۰۲۶  
شاخه توسعه: `feat/cloudflare-full-migration`  
`main` دست‌نخورده است و هیچ merge یا production deployment انجام نشده است.

## انجام‌شده
- [x] احراز هویت، API و منطق عملیات روی Cloudflare Worker + D1 محیط staging مستقر شده‌اند.
- [x] migrationهای عملیاتی D1 شماره 0005، 0006 و 0007 اجرا شده‌اند.
- [x] ساختار کاربران، نقش‌ها، شعب، پیک‌ها، وسایل، شیفت‌ها، سفارش‌ها، اعزام، GPS، درآمد و تسویه در D1 آماده است.
- [x] Bootstrap یک‌بارمصرف برای ساخت اولین مدیر کل آماده است؛ مقدار secret خارج از مخزن نگهداری می‌شود.
- [x] وب‌اپ و اپ Flutter از کلاینت اختصاصی Worker استفاده می‌کنند.
- [x] پنل وب staging روی Worker مستقل منتشر و مسیرهای HTML/JS/CSS/SVG آن smoke-test شده‌اند.
- [x] GPS با توکن Worker، صف محلی و idempotency ارسال می‌شود.
- [x] گردش سفر فروشگاهی در Worker، وب‌اپ و اپ پیک پیاده‌سازی شده است.
- [x] کرایه سفر فروشگاهی در دفتر حساب و تسویه روزانه فقط یک‌بار ثبت می‌شود.
- [x] قواعد دسترسی شعب و پیک‌های پشتیبان در API کنترل می‌شوند.
- [x] ساخت حساب پیک به پرونده موجودِ بدون حساب متصل می‌شود و پرونده تکراری ایجاد نمی‌کند.
- [x] رمزهای اولیه با PBKDF2 هش می‌شوند؛ رمز خام در D1 ذخیره نمی‌شود.
- [x] UI ساخت حساب پیک/مسئول شعبه و نمایش مشخصات ورود با امکان کپی آماده است.
- [x] صفحه ورود وب و Android بازطراحی شده‌اند.
- [x] اصلاحات ممیزی پیش از آزمون شعبه در `docs/PRE_BRANCH_TEST_AUDIT.md` ثبت شده‌اند.

## شواهد آزمون و انتشار
- API Worker: `peyk-api-staging`
- API deployment: `83bc4397-f302-4951-ab92-1864465c9c5b`
- پنل staging Worker: `peyk-admin-staging`
- Admin deployment: `7dea20ee-2d1a-4319-b01b-ee390f9d6e72`
- D1: `peyk-staging` — `deaa761b-8c8f-4aa0-9c88-d714b4becbde`
- اتصال D1 و Secret binding با نام `BOOTSTRAP_SECRET` پس از deployment بررسی و حفظ شده‌اند.
- Cloudflare API tests پس از deployment: `50480588656` — موفق؛ شامل syntax، API smoke، Admin UI smoke، RPC، mission logic و D1 schema.
- Web build: `50480357541` — موفق.
- Android build: `50479290312` — موفق؛ Flutter format، analyze، unit tests، Release APK و انتشار GitHub Release.

## APK فعلی
- Release tag: `driver-apk-111e2ba`
- [دریافت APK](https://github.com/Mdkashani/fleet-delivery-manager/releases/download/driver-apk-111e2ba/app-release.apk)
- حجم: 53,397,774 بایت
- SHA-256: `a19ef3a83d1ebc7027ab62b917e81365d4ca183f426bf01bd430cff41b5c505b`

## نشانی‌های staging
- پنل وب: `https://peyk-admin-staging.mostafa-d-kashani.workers.dev`
- API: `https://peyk-api-staging.mostafa-d-kashani.workers.dev`

## وضعیت داده‌های staging
- شعبه‌ها: ۲
- کاربران: ۰
- پرونده پیک‌ها: ۰
- وسایل: ۰
- شیفت‌ها: ۰
- سفارش‌ها: ۰
- مأموریت‌ها: ۰
- نقاط GPS: ۰

شعبه اصلی برای اعزام فعال است. شعبه تهران‌پارس در حال حاضر `dispatch_enabled=0` دارد؛ آزمون اعزام باید در شعبه اصلی انجام شود، مگر اینکه مالک ابتدا شعبه دوم را فعال کند.

## باقی‌مانده پیش از آزمون واقعی
- [ ] مالک باید مقدار محرمانه `BOOTSTRAP_SECRET` را در فرم پنل وارد و اولین مدیر کل را بسازد.
- [ ] مدیر کل باید حساب مسئول شعبه را بسازد؛ سپس مسئول شعبه حساب پیک را ایجاد کند.
- [ ] اجرای authenticated integration با حساب‌های واقعی مدیر کل، مسئول و پیک.
- [ ] نصب APK روی گوشی فیزیکی و تست ورود.
- [ ] تست GPS واقعی، قفل صفحه، قطع/وصل اینترنت و بازیابی صف.
- [ ] آزمون کامل ثبت سفارش، تخصیص، تحویل، سفر فروشگاهی و تسویه در شعبه.
- [ ] بررسی نقشه روی شبکه واقعی شعبه؛ Leaflet و نقشه پایه به منابع بیرونی وابسته‌اند.
- [ ] محدودکردن CORS staging به دامنه پنل پیش از production.

## موانع و ملاحظات امنیتی
1. مخزن GitHub در حال حاضر Public است، با اینکه سیاست پروژه Private بوده است. این مورد از ابزار متصل قابل تغییر نبود و باید در GitHub Settings به Private تبدیل شود. Release APK نیز تا آن زمان عمومی است.
2. مقدار `BOOTSTRAP_SECRET` در کد یا مستندات درج نشده است و نباید در مخزن قرار گیرد.
3. اعلان مأموریت هنگام بسته‌بودن کامل اپ مبتنی بر push/FCM نیست؛ polling در حالت فعال اپ انجام می‌شود.
4. هیچ پلن پولی Cloudflare فعال نشده است.
5. هیچ تغییری به `main` یا production منتقل نشده است.
