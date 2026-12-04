# راه‌اندازی نخستین مدیر سامانه

پروژه فعلاً هیچ کاربر Auth، پروفایل مدیر یا عضویت مدیر شعبه ندارد. برای جلوگیری از ساخت حساب مدیرِ بدون مالکیت مشخص، این مرحله از طریق حساب مالک پروژه در Supabase انجام می‌شود.

## ۱. ساخت حساب
در Supabase Dashboard به Authentication → Users بروید و حساب مدیر را با ایمیل و رمز عبور بسازید. ایمیل و رمز را در مخزن GitHub یا فایل‌های پروژه قرار ندهید.

## ۲. اعطای نقش مدیر
در SQL Editor، مقادیر `MANAGER_EMAIL` و `MANAGER_FULL_NAME` را با اطلاعات همان حساب جایگزین کنید و اجرا کنید:

```sql
begin;

update auth.users
set raw_app_meta_data =
  coalesce(raw_app_meta_data, '{}'::jsonb) || jsonb_build_object('role','manager')
where lower(email)=lower('MANAGER_EMAIL');

insert into public.profiles(id,role,full_name,is_active)
select id,'manager'::public.app_role,'MANAGER_FULL_NAME',true
from auth.users
where lower(email)=lower('MANAGER_EMAIL')
on conflict(id) do update
set role='manager'::public.app_role,
    full_name=excluded.full_name,
    is_active=true;

insert into public.branch_manager_members(branch_id,user_id,is_active,assigned_by)
select b.id,u.id,true,u.id
from public.branches b
cross join auth.users u
where lower(u.email)=lower('MANAGER_EMAIL')
  and b.code in ('branch_1','branch_2','tehranpars')
on conflict(branch_id,user_id) do update
set is_active=true;

commit;
```

این نمونه، حساب مرکزی را مدیر هر سه شعبه می‌کند. اگر مدیر شعبه‌ها جدا هستند، فقط کد شعبه مربوط به همان حساب را در شرط `b.code in (...)` نگه دارید.

## ۳. کنترل
پس از اجرا، این Query باید یک پروفایل مدیر و عضویت‌های مورد انتظار را برگرداند:

```sql
select p.full_name,p.role,b.code,b.name,bm.is_active
from public.profiles p
join public.branch_manager_members bm on bm.user_id=p.id
join public.branches b on b.id=bm.branch_id
where p.role='manager'
order by b.code;
```

سپس از وب‌اپ وارد شوید. نقش `app_metadata.role=manager` و عضویت شعبه هر دو لازم‌اند. ایجاد حساب مدیر از طریق اپ پیک مجاز نیست.


## ساخت حساب پیک و اتصال به پرونده
برای هر پیک در Authentication → Users یک حساب با شماره موبایل به قالب بین‌المللی ایران (`+989...`) و رمز عبور بسازید؛ شماره را تأییدشده قرار دهید و Phone provider را در تنظیمات Auth فعال کنید. سپس شماره را در SQL زیر جایگزین کنید:

```sql
begin;

update auth.users
set raw_app_meta_data =
  coalesce(raw_app_meta_data, '{}'::jsonb) || jsonb_build_object('role','driver')
where phone='+989XXXXXXXXX';

insert into public.profiles(id,role,full_name,phone,is_active)
select id,'driver'::public.app_role,'DRIVER_FULL_NAME','+989XXXXXXXXX',true
from auth.users
where phone='+989XXXXXXXXX'
on conflict(id) do update
set role='driver'::public.app_role,
    full_name=excluded.full_name,
    phone=excluded.phone,
    is_active=true;

commit;
```

سپس در وب‌اپ، پرونده همان پیک را باز کنید و در فیلد «حساب کاربری اپ پیک»، حساب ساخته‌شده را انتخاب کنید. تا زمانی که این اتصال انجام نشود، پیک نمی‌تواند وارد APK شود. برای هر حساب فقط یک پرونده پیک متصل کنید.
