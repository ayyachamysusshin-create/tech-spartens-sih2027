-- =====================================================================
-- SIH 2026 · SIH26032 · Team TECH SPARTENS
-- OWNER-APPROVED OFFICIAL ACCESS REQUESTS (Run in Supabase SQL Editor)
--
-- What this adds:
--   1. public.access_requests table (status: pending / approved / rejected)
--   2. Strict RLS: anyone can submit a PENDING request, ONLY admin can read/approve
--   3. Secure RPC approve_access_request(p_request_id, p_role)
--      -> verifies caller is admin (public.is_admin())
--      -> adds the official into public.staff_roles
--      -> marks the request as approved
--   4. Secure RPC reject_access_request(p_request_id)
-- =====================================================================

create table if not exists public.access_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete cascade,
  full_name text not null,
  email text not null unique,
  center_name text not null default '',
  status text not null check (status in ('pending', 'approved', 'rejected')) default 'pending',
  assigned_role text check (assigned_role in ('official', 'admin')),
  requested_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id)
);

alter table public.access_requests enable row level security;

grant usage on schema public to anon, authenticated;
grant insert on table public.access_requests to anon, authenticated;
grant select, update on table public.access_requests to authenticated;

drop policy if exists "anyone_can_request_access" on public.access_requests;
create policy "anyone_can_request_access" on public.access_requests
  for insert to anon, authenticated
  with check (status = 'pending');

drop policy if exists "admins_read_access_requests" on public.access_requests;
create policy "admins_read_access_requests" on public.access_requests
  for select to authenticated
  using (public.is_admin());

drop policy if exists "admins_update_access_requests" on public.access_requests;
create policy "admins_update_access_requests" on public.access_requests
  for update to authenticated
  using (public.is_admin());

create or replace function public.approve_access_request(
  p_request_id uuid,
  p_role text default 'official'
)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  v_req record;
  v_uid uuid;
begin
  if not public.is_admin() then
    raise exception 'Only the portal owner/admin can approve access requests.';
  end if;

  if p_role not in ('official', 'admin') then
    raise exception 'Invalid role: %', p_role;
  end if;

  select * into v_req from public.access_requests where id = p_request_id;
  if not found then
    raise exception 'Access request not found.';
  end if;

  v_uid := v_req.user_id;
  if v_uid is null then
    select id into v_uid from auth.users where lower(email) = lower(v_req.email) limit 1;
  end if;

  if v_uid is null then
    raise exception 'No Auth account found for % yet. Ask the official to submit the request again.', v_req.email;
  end if;

  insert into public.staff_roles (user_id, email, role)
  values (v_uid, lower(v_req.email), p_role)
  on conflict (user_id) do update set role = excluded.role;

  update public.access_requests
  set status = 'approved',
      assigned_role = p_role,
      user_id = v_uid,
      reviewed_at = now(),
      reviewed_by = auth.uid()
  where id = p_request_id;
end;
$$;

create or replace function public.reject_access_request(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'Only the portal owner/admin can reject access requests.';
  end if;

  update public.access_requests
  set status = 'rejected',
      reviewed_at = now(),
      reviewed_by = auth.uid()
  where id = p_request_id;
end;
$$;

grant execute on function public.approve_access_request(uuid, text) to authenticated;
grant execute on function public.reject_access_request(uuid) to authenticated;
