-- ============================================================================
-- Zahma (زحمة) — Supabase Schema & Security Setup
-- ============================================================================
-- شغّل هذا الملف كامل في Supabase Dashboard -> SQL Editor -> New query
-- بعد تشغيله:
--   1. ادخل Authentication -> Providers -> Email
--   2. طفي خيار "Allow new users to sign up" (عشان محد يسجل حساب كاشير بنفسه)
--   3. ادخل Authentication -> Users -> Add user -> Create new user
--      وسو حساب الكاشير (إيميل + كلمة مرور قوية)
-- ============================================================================

-- نفعّل pgcrypto عشان نولّد رموز عشوائية آمنة من السيرفر
create extension if not exists pgcrypto with schema extensions;

-- ----------------------------------------------------------------------------
-- 1) جدول العداد اليومي (بتوقيت الرياض) — يمنع تكرار رقم الطلب حتى مع الضغط المتزامن
-- ----------------------------------------------------------------------------
create table if not exists public.daily_order_counters (
  business_date date primary key,
  last_number integer not null default 0 check (last_number >= 0)
);

alter table public.daily_order_counters enable row level security;

-- ما نسمح لأي مستخدم (لا عميل ولا كاشير) يقرأ أو يعدّل العداد مباشرة
revoke all on table public.daily_order_counters from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2) جدول الطلبات
-- ----------------------------------------------------------------------------
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  business_date date not null,
  order_number integer not null check (order_number > 0),
  public_token text not null unique,
  status text not null default 'preparing'
    check (status in ('preparing', 'ready', 'delivered')),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint orders_business_date_number_unique unique (business_date, order_number)
);

create index if not exists orders_business_date_number_idx
  on public.orders (business_date, order_number desc);

alter table public.orders enable row level security;

-- سحب كل الصلاحيات من العميل (anon) والعامة (public)
revoke all on table public.orders from public, anon, authenticated;

-- الكاشير المسجل دخول يقدر يقرأ الجدول فقط (التعديل والإنشاء عن طريق دوال RPC محمية)
grant select on table public.orders to authenticated;

drop policy if exists orders_select_authenticated on public.orders;
create policy orders_select_authenticated
  on public.orders
  for select
  to authenticated
  using ((select auth.uid()) is not null);

-- تحديث updated_at تلقائياً عند أي تعديل
create or replace function public.handle_orders_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_orders_updated_at on public.orders;
create trigger trg_orders_updated_at
  before update on public.orders
  for each row
  execute function public.handle_orders_updated_at();

-- ----------------------------------------------------------------------------
-- 3) دالة مساعدة: تاريخ اليوم بتوقيت الرياض
-- ----------------------------------------------------------------------------
create or replace function public.riyadh_today()
returns date
language sql
stable
set search_path = ''
as $$
  select (now() at time zone 'Asia/Riyadh')::date;
$$;

revoke all on function public.riyadh_today() from public, anon;
grant execute on function public.riyadh_today() to authenticated;

-- ----------------------------------------------------------------------------
-- 4) RPC للكاشير: إنشاء الطلب التالي برقم يومي (الرياض) ورمز عشوائي آمن
-- ----------------------------------------------------------------------------
create or replace function public.create_next_order()
returns table (
  id uuid,
  business_date date,
  order_number integer,
  public_token text,
  status text,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public, extensions
as $$
#variable_conflict use_column
declare
  v_user_id uuid;
  v_date date;
  v_next_number integer;
  v_token text;
begin
  v_user_id := auth.uid();
  if v_user_id is null then
    raise exception 'Unauthorized: cashier login required' using errcode = '42501';
  end if;

  v_date := (now() at time zone 'Asia/Riyadh')::date;

  -- زيادة ذرية (Atomic) تضمن عدم تكرار الرقم لو ضغط شخصين "التالي" بنفس اللحظة
  insert into public.daily_order_counters as c (business_date, last_number)
  values (v_date, 1)
  on conflict on constraint daily_order_counters_pkey
  do update set last_number = c.last_number + 1
  returning c.last_number into v_next_number;

  -- رمز عشوائي قوي (128-bit hex) صعب التخمين
  v_token := encode(extensions.gen_random_bytes(16), 'hex');

  return query
  insert into public.orders as o (
    business_date,
    order_number,
    public_token,
    status,
    created_by
  )
  values (
    v_date,
    v_next_number,
    v_token,
    'preparing',
    v_user_id
  )
  returning
    o.id,
    o.business_date,
    o.order_number,
    o.public_token,
    o.status,
    o.created_at,
    o.updated_at;
end;
$$;

revoke all on function public.create_next_order() from public, anon;
grant execute on function public.create_next_order() to authenticated;

-- ----------------------------------------------------------------------------
-- 5) RPC للكاشير: جلب طلبات اليوم (بتوقيت الرياض)
-- ----------------------------------------------------------------------------
create or replace function public.get_today_orders()
returns table (
  id uuid,
  business_date date,
  order_number integer,
  public_token text,
  status text,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_date date;
begin
  if auth.uid() is null then
    raise exception 'Unauthorized: cashier login required' using errcode = '42501';
  end if;

  v_date := (now() at time zone 'Asia/Riyadh')::date;

  return query
  select
    o.id,
    o.business_date,
    o.order_number,
    o.public_token,
    o.status,
    o.created_at,
    o.updated_at
  from public.orders as o
  where o.business_date = v_date
  order by o.order_number desc;
end;
$$;

revoke all on function public.get_today_orders() from public, anon;
grant execute on function public.get_today_orders() to authenticated;

-- ----------------------------------------------------------------------------
-- 6) RPC للكاشير: تغيير حالة الطلب (جاهز / تم التسليم / تراجع)
-- ----------------------------------------------------------------------------
create or replace function public.set_order_status(
  p_order_id uuid,
  p_new_status text
)
returns table (
  id uuid,
  business_date date,
  order_number integer,
  public_token text,
  status text,
  created_at timestamptz,
  updated_at timestamptz
)
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Unauthorized: cashier login required' using errcode = '42501';
  end if;

  if p_new_status is null or p_new_status not in ('preparing', 'ready', 'delivered') then
    raise exception 'Invalid status: must be preparing, ready, or delivered'
      using errcode = '22023';
  end if;

  return query
  update public.orders as o
  set status = p_new_status,
      updated_at = now()
  where o.id = p_order_id
  returning
    o.id,
    o.business_date,
    o.order_number,
    o.public_token,
    o.status,
    o.created_at,
    o.updated_at;

  if not found then
    raise exception 'Order not found' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.set_order_status(uuid, text) from public, anon;
grant execute on function public.set_order_status(uuid, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 7) RPC للعميل (العام): يرجّع رقم الطلب وحالته فقط بالرمز العشوائي!
--    العميل ما يقدر يقرأ جدول orders أبداً.
-- ----------------------------------------------------------------------------
create or replace function public.get_order_status_by_token(p_token text)
returns table (
  order_number integer,
  status text
)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_clean_token text;
begin
  v_clean_token := trim(coalesce(p_token, ''));

  if length(v_clean_token) < 16 or length(v_clean_token) > 128 then
    return;
  end if;

  return query
  select
    o.order_number,
    o.status
  from public.orders as o
  where o.public_token = v_clean_token
  limit 1;
end;
$$;

revoke all on function public.get_order_status_by_token(text) from public;
grant execute on function public.get_order_status_by_token(text) to anon, authenticated;
