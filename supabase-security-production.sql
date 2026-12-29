-- =====================================================================
-- SIH 2026 · SIH26032 · Team TECH SPARTENS
-- PRODUCTION SECURITY UPGRADE SCRIPT (Run ONLY when switching from Demo
-- mode to real Supabase Auth login for Officials)
--
-- What this adds:
--   1. staff_roles table linked to Supabase Auth users
--   2. PostgreSQL CHECK constraints (prevent invalid quantities/statuses)
--   3. Append-only audit_logs table (cannot be edited or deleted)
--   4. Secure RPC verify_farmer_ivr() so public IVR cannot dump all farmers
--   5. Strict Row Level Security (only authenticated staff can modify data)
-- =====================================================================

-- 1. Staff Roles table (mapped to Supabase Auth users)
create table if not exists public.staff_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null unique,
  role text not null check (role in ('admin', 'official')) default 'official',
  created_at timestamptz default now()
);
alter table public.staff_roles enable row level security;

drop policy if exists "staff_read_own_role" on public.staff_roles;
create policy "staff_read_own_role" on public.staff_roles
  for select to authenticated using (auth.uid() = user_id);

-- Helper: check if current signed-in user is an approved official or admin
create or replace function public.is_staff()
returns boolean language sql security definer stable as $$
  select exists (
    select 1 from public.staff_roles where user_id = auth.uid()
  );
$$;

-- Helper: check if current signed-in user is an admin
create or replace function public.is_admin()
returns boolean language sql security definer stable as $$
  select exists (
    select 1 from public.staff_roles where user_id = auth.uid() and role = 'admin'
  );
$$;

-- 2. Database CHECK constraints for data integrity
alter table public.bookings
  drop constraint if exists bookings_qty_positive,
  add constraint bookings_qty_positive check (quantity > 0 and quantity <= 10000);

alter table public.bookings
  drop constraint if exists bookings_valid_status,
  add constraint bookings_valid_status check (
    lower(status) in ('pending', 'confirmed', 'waitlisted', 'completed', 'cancelled', 'no-show')
  );

-- 3. Append-only Audit Logs table (tamper-resistant)
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  token integer,
  action text not null,
  description text not null,
  actor text not null,
  created_at timestamptz default now()
);
alter table public.audit_logs enable row level security;

drop policy if exists "audit_insert_auth" on public.audit_logs;
create policy "audit_insert_auth" on public.audit_logs
  for insert to authenticated with check (public.is_staff());

drop policy if exists "audit_select_staff" on public.audit_logs;
create policy "audit_select_staff" on public.audit_logs
  for select to authenticated using (public.is_staff());
-- Notice: NO update or delete policy = append-only!

-- 4. Server-side IVR Farmer Verification RPC (avoids exposing full farmers table)
create or replace function public.verify_farmer_ivr(p_id text, p_last4 text)
returns table (
  id text,
  name text,
  village text,
  crop text,
  center text,
  priority text
) language sql security definer stable as $$
  select f.id, f.name, f.village, f.crop, f.center, f.priority
  from public.farmers f
  where f.id = p_id
    and right(regexp_replace(coalesce(f.phone, ''), '\D', '', 'g'), 4) = p_last4
  limit 1;
$$;

revoke all on function public.verify_farmer_ivr(text, text) from public;
grant execute on function public.verify_farmer_ivr(text, text) to anon, authenticated;

-- 5. Lock Down Production RLS Policies (Replace open demo policies)
drop policy if exists "demo_all_farmers" on public.farmers;
drop policy if exists "demo_all_crops" on public.crops;
drop policy if exists "demo_all_bookings" on public.bookings;
drop policy if exists "demo_all_sms" on public.sms_logs;

create policy "staff_all_farmers" on public.farmers
  for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy "public_read_crops" on public.crops
  for select to anon, authenticated using (true);
create policy "admin_write_crops" on public.crops
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy "staff_all_bookings" on public.bookings
  for all to authenticated using (public.is_staff()) with check (public.is_staff());

create policy "staff_read_sms" on public.sms_logs
  for select to authenticated using (public.is_staff());
create policy "staff_insert_sms" on public.sms_logs
  for insert to authenticated with check (public.is_staff());

-- Revoke broad anon write/delete grants
revoke insert, update, delete on public.farmers, public.crops, public.bookings, public.sms_logs from anon;
revoke select on public.farmers, public.bookings, public.sms_logs from anon;
grant select on public.crops to anon;
grant select, insert, update, delete on public.farmers, public.crops, public.bookings, public.sms_logs to authenticated;
grant select, insert on public.audit_logs to authenticated;

-- AFTER creating your first official user in Supabase Authentication → Users,
-- run this line replacing YOUR_USER_UUID and YOUR_EMAIL:
--   insert into public.staff_roles (user_id, email, role)
--   values ('YOUR_USER_UUID', 'your.email@agristack.gov.in', 'admin');
