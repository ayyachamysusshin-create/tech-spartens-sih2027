-- =====================================================================
-- Smart India Hackathon 2026 · PS ID: SIH26032 · Team TECH SPARTENS
-- Shared Supabase Schema for:
--   1. crop-booking-portal-sih2026.html (Officials Portal)
--   2. kisan-ivr-sih2026.html           (Kisan Helpline IVR Studio)
--
-- HOW TO USE:
--   1. Create a free project at https://supabase.com
--   2. Open SQL Editor → New Query → Paste this entire file → Run
--   3. Go to Project Settings → API → Copy:
--        - Project URL (https://xxxxx.supabase.co)
--        - anon / public key
--   4. Paste both into "Supabase Cloud Sync" inside BOTH HTML apps!
-- =====================================================================

-- 1. FARMERS TABLE (Shared Agri Stack Registry)
create table if not exists public.farmers (
  id text primary key,                       -- 11-digit or Agri Stack ID
  phone text not null,
  name text not null,
  father text default '',
  village text not null default '',
  taluk text default 'Demo Taluk',
  district text default 'Sample District',
  state text default 'Bihar',
  acres numeric default 0,
  crop text default 'Paddy',
  est_qty numeric default 0,
  center text default 'Central Mandi',
  priority text default 'Standard',
  aadhaar text default 'XXXX XXXX 0000',
  updated_at timestamptz default now()
);

-- 2. CROPS & MSP / FRP REFERENCE RATES
create table if not exists public.crops (
  id text primary key,
  name_en text not null,
  name_hi text default '',
  name_ta text default '',
  base_price numeric,
  season text default '2026–27',
  note text default 'MSP',
  updated_at timestamptz default now()
);

-- 3. BOOKINGS & TOKENS (Synced across Officials Portal & IVR)
create table if not exists public.bookings (
  id text primary key,
  token integer,
  ref text,
  farmer_id text references public.farmers(id) on delete set null,
  farmer_name text not null,
  village text default '',
  mandi text default 'Central Mandi',
  crop text not null,
  quantity numeric default 0,
  booking_date text not null,
  slot_label text not null,
  status text not null default 'Confirmed',  -- Confirmed, Pending, Waitlisted, Completed, Cancelled, No-show
  priority text default 'Standard',
  source text default 'IVR',                 -- IVR or Portal
  buyer text default '',
  buyer_price numeric,
  vehicle text default '',
  driver text default '',
  notes text default '',
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);

-- 4. SMS DISPATCH LOGS
create table if not exists public.sms_logs (
  id text primary key,
  farmer_name text not null,
  message text not null,
  created_at timestamptz default now()
);

-- =====================================================================
-- DEMO ROW LEVEL SECURITY (RLS) POLICIES
-- Note: Allows the anon key in both local HTML demos to read/write.
-- Lock down with Supabase Auth before deploying to production!
-- =====================================================================
alter table public.farmers enable row level security;
alter table public.crops enable row level security;
alter table public.bookings enable row level security;
alter table public.sms_logs enable row level security;

drop policy if exists "demo_all_farmers" on public.farmers;
create policy "demo_all_farmers" on public.farmers for all using (true) with check (true);

drop policy if exists "demo_all_crops" on public.crops;
create policy "demo_all_crops" on public.crops for all using (true) with check (true);

drop policy if exists "demo_all_bookings" on public.bookings;
create policy "demo_all_bookings" on public.bookings for all using (true) with check (true);

drop policy if exists "demo_all_sms" on public.sms_logs;
create policy "demo_all_sms" on public.sms_logs for all using (true) with check (true);

-- =====================================================================
-- SAMPLE SEED DATA (Safe to re-run)
-- =====================================================================
insert into public.crops (id, name_en, name_hi, name_ta, base_price, season, note) values
  ('c1', 'Paddy (Common)', 'धान', 'நெல்', 2369, 'Kharif 2025–26', 'MSP (common grade)'),
  ('c2', 'Wheat', 'गेहूं', 'கோதுமை', 2585, 'Rabi 2026–27', 'MSP'),
  ('c3', 'Maize', 'मक्का', 'மக்காச்சோளம்', 2400, 'Kharif 2025–26', 'MSP'),
  ('c4', 'Mustard', 'सरसों', 'கடுகு', 6200, 'Rabi 2026–27', 'MSP'),
  ('c5', 'Sugarcane (FRP)', 'गन्ना', 'கரும்பு', 355, '2025–26', 'FRP'),
  ('c6', 'Groundnut', 'मूंगफली', 'நிலக்கடலை', 6783, 'Kharif 2025–26', 'MSP')
on conflict (id) do nothing;

insert into public.farmers (id, phone, name, village, district, state, crop, est_qty, center, priority) values
  ('10020030001', '9876541001', 'Savitri Devi', 'Rampur', 'Thanjavur', 'Tamil Nadu', 'Paddy (Common)', 18, 'Shikrapur Procurement Centre', 'Woman Farmer'),
  ('10020030002', '9876541002', 'Raghunath Paswan', 'Greenfield', 'Salem', 'Tamil Nadu', 'Wheat', 24, 'Central Mandi', 'Small / Marginal'),
  ('10020030003', '9876541003', 'Meena Kumari', 'Kaveri Nagar', 'Mysuru', 'Karnataka', 'Maize', 12.5, 'Kaveri Collection Point', 'Standard'),
  ('10020030004', '9876541004', 'Nirmal Yadav', 'Market Road', 'Nashik', 'Maharashtra', 'Mustard', 16, 'Central Mandi', 'Senior Citizen')
on conflict (id) do nothing;


-- Required PostgreSQL role permissions for anon/authenticated API access
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on table
  public.farmers,
  public.crops,
  public.bookings,
  public.sms_logs
to anon, authenticated;
