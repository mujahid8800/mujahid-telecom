-- Mujahid Telecom: secure prepaid wallet and configurable manual payment workflow
-- Run this whole file in Supabase SQL Editor after creating the project.

create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text unique,
  role text not null default 'customer' check (role in ('admin','reseller','customer')),
  created_at timestamptz not null default now()
);

create table if not exists public.wallets (
  user_id uuid primary key references auth.users(id) on delete cascade,
  balance numeric(12,2) not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);

create table if not exists public.wallet_transactions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  kind text not null check (kind in ('topup','purchase','adjustment','refund')),
  amount numeric(12,2) not null check (amount > 0),
  reference text unique,
  note text,
  created_at timestamptz not null default now()
);

create table if not exists public.payment_methods (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  account_number text not null,
  account_type text not null default 'Personal',
  instructions text,
  enabled boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.topup_requests (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  amount numeric(12,2) not null check (amount > 0),
  payment_method_id uuid references public.payment_methods(id),
  sender_phone text not null,
  screenshot_path text,
  trx_id text not null unique,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  admin_note text,
  reviewed_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create table if not exists public.kyc_submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  legal_name text not null,
  date_of_birth date not null,
  id_front_path text not null,
  id_back_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  admin_note text,
  reviewed_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);

create table if not exists public.app_settings (
  setting_key text primary key,
  setting_value text not null,
  updated_at timestamptz not null default now()
);

alter table public.topup_requests add column if not exists screenshot_path text;

create table if not exists public.offers (
  id uuid primary key default gen_random_uuid(),
  operator text not null,
  title text not null,
  description text,
  price numeric(12,2) not null check (price > 0),
  active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.pack_orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id),
  offer_id uuid not null references public.offers(id),
  phone_number text not null,
  price numeric(12,2) not null check (price > 0),
  status text not null default 'pending' check (status in ('pending','processing','successful','failed','refunded')),
  created_at timestamptz not null default now()
);

create or replace function public.is_mujahid_admin()
returns boolean language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

create or replace function public.handle_new_mujahid_user()
returns trigger language plpgsql security definer
set search_path = public
as $$
begin
  insert into public.profiles(id, full_name, phone)
  values (new.id, coalesce(new.raw_user_meta_data->>'full_name',''), nullif(new.raw_user_meta_data->>'phone',''))
  on conflict (id) do nothing;
  insert into public.wallets(user_id) values (new.id) on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_mujahid_auth_user_created on auth.users;
create trigger on_mujahid_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_mujahid_user();

-- Backfill accounts that existed before this schema was installed.
insert into public.profiles(id, full_name)
select id, coalesce(raw_user_meta_data->>'full_name','')
from auth.users on conflict (id) do nothing;
insert into public.wallets(user_id)
select id from auth.users on conflict (user_id) do nothing;

alter table public.profiles enable row level security;
alter table public.wallets enable row level security;
alter table public.wallet_transactions enable row level security;
alter table public.topup_requests enable row level security;
alter table public.payment_methods enable row level security;
alter table public.kyc_submissions enable row level security;
alter table public.app_settings enable row level security;
alter table public.offers enable row level security;
alter table public.pack_orders enable row level security;

drop policy if exists "profile read own or admin" on public.profiles;
create policy "profile read own or admin" on public.profiles for select to authenticated
using (id = auth.uid() or public.is_mujahid_admin());

drop policy if exists "profile update own basic details" on public.profiles;
create policy "profile update own basic details" on public.profiles for update to authenticated
using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists "wallet read own or admin" on public.wallets;
create policy "wallet read own or admin" on public.wallets for select to authenticated
using (user_id = auth.uid() or public.is_mujahid_admin());

drop policy if exists "transactions read own or admin" on public.wallet_transactions;
create policy "transactions read own or admin" on public.wallet_transactions for select to authenticated
using (user_id = auth.uid() or public.is_mujahid_admin());

drop policy if exists "topup read own or admin" on public.topup_requests;
create policy "topup read own or admin" on public.topup_requests for select to authenticated
using (user_id = auth.uid() or public.is_mujahid_admin());

drop policy if exists "customer submit topup" on public.topup_requests;
create policy "customer submit topup" on public.topup_requests for insert to authenticated
with check (user_id = auth.uid() and status = 'pending' and reviewed_by is null and reviewed_at is null);

drop policy if exists "kyc read own or admin" on public.kyc_submissions;
create policy "kyc read own or admin" on public.kyc_submissions for select to authenticated
using (user_id = auth.uid() or public.is_mujahid_admin());
drop policy if exists "customer submit own kyc" on public.kyc_submissions;
create policy "customer submit own kyc" on public.kyc_submissions for insert to authenticated
with check (user_id = auth.uid() and status = 'pending' and reviewed_by is null);
drop policy if exists "admin review kyc" on public.kyc_submissions;
create policy "admin review kyc" on public.kyc_submissions for update to authenticated
using (public.is_mujahid_admin()) with check (public.is_mujahid_admin());
drop policy if exists "app settings public read" on public.app_settings;
create policy "app settings public read" on public.app_settings for select to anon, authenticated
using (setting_key in ('support_phone','developer_name'));
drop policy if exists "admin manage app settings" on public.app_settings;
create policy "admin manage app settings" on public.app_settings for all to authenticated using (public.is_mujahid_admin()) with check (public.is_mujahid_admin());

drop policy if exists "payment methods read enabled or admin" on public.payment_methods;
create policy "payment methods read enabled or admin" on public.payment_methods for select to authenticated
using (enabled = true or public.is_mujahid_admin());

drop policy if exists "admin manage payment methods" on public.payment_methods;
create policy "admin manage payment methods" on public.payment_methods for all to authenticated
using (public.is_mujahid_admin()) with check (public.is_mujahid_admin());

drop policy if exists "offers read active or admin" on public.offers;
create policy "offers read active or admin" on public.offers for select to authenticated
using (active = true or public.is_mujahid_admin());

drop policy if exists "admin manage offers" on public.offers;
create policy "admin manage offers" on public.offers for all to authenticated
using (public.is_mujahid_admin()) with check (public.is_mujahid_admin());

drop policy if exists "orders read own or admin" on public.pack_orders;
create policy "orders read own or admin" on public.pack_orders for select to authenticated
using (user_id = auth.uid() or public.is_mujahid_admin());

create or replace function public.admin_review_topup(p_request_id uuid, p_approve boolean, p_note text default null)
returns void language plpgsql security definer
set search_path = public
as $$
declare r public.topup_requests%rowtype;
begin
  if not public.is_mujahid_admin() then raise exception 'Admin permission required'; end if;
  select * into r from public.topup_requests where id = p_request_id for update;
  if not found then raise exception 'Top-up request not found'; end if;
  if r.status <> 'pending' then raise exception 'Request already reviewed'; end if;
  update public.topup_requests
  set status = case when p_approve then 'approved' else 'rejected' end,
      admin_note = p_note, reviewed_by = auth.uid(), reviewed_at = now()
  where id = r.id;
  if p_approve then
    update public.wallets set balance = balance + r.amount, updated_at = now() where user_id = r.user_id;
    insert into public.wallet_transactions(user_id, kind, amount, reference, note)
    values (r.user_id, 'topup', r.amount, 'topup:' || r.id::text, 'Admin approved wallet top-up');
  end if;
end;
$$;

create or replace function public.buy_mujahid_offer(p_offer_id uuid, p_phone_number text)
returns uuid language plpgsql security definer
set search_path = public
as $$
declare o public.offers%rowtype;
declare current_balance numeric(12,2);
declare new_order_id uuid;
begin
  if auth.uid() is null then raise exception 'Login required'; end if;
  if p_phone_number !~ '^(01)[3-9][0-9]{8}$' then raise exception 'Enter a valid Bangladesh mobile number'; end if;
  select * into o from public.offers where id = p_offer_id and active = true;
  if not found then raise exception 'Offer unavailable'; end if;
  select balance into current_balance from public.wallets where user_id = auth.uid() for update;
  if current_balance is null or current_balance < o.price then raise exception 'Insufficient wallet balance'; end if;
  update public.wallets set balance = balance - o.price, updated_at = now() where user_id = auth.uid();
  insert into public.pack_orders(user_id, offer_id, phone_number, price)
  values (auth.uid(), o.id, p_phone_number, o.price) returning id into new_order_id;
  insert into public.wallet_transactions(user_id, kind, amount, reference, note)
  values (auth.uid(), 'purchase', o.price, 'order:' || new_order_id::text, 'Offer purchase: ' || o.title);
  return new_order_id;
end;
$$;

revoke all on function public.admin_review_topup(uuid, boolean, text) from public;
grant execute on function public.admin_review_topup(uuid, boolean, text) to authenticated;
revoke all on function public.buy_mujahid_offer(uuid, text) from public;
grant execute on function public.buy_mujahid_offer(uuid, text) to authenticated;

grant select on public.profiles, public.wallets, public.wallet_transactions, public.topup_requests, public.payment_methods, public.kyc_submissions, public.app_settings, public.offers, public.pack_orders to authenticated;
grant insert on public.kyc_submissions to authenticated;
grant update on public.kyc_submissions to authenticated;
grant select on public.app_settings to anon;
grant insert on public.topup_requests to authenticated;
grant update (full_name, phone) on public.profiles to authenticated;
grant insert, update, delete on public.offers, public.payment_methods to authenticated;

-- Private bucket for payment proofs and identity documents.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('private-verification', 'private-verification', false, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

drop policy if exists "users upload own verification files" on storage.objects;
create policy "users upload own verification files" on storage.objects for insert to authenticated
with check (bucket_id = 'private-verification' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "users view own verification files" on storage.objects;
create policy "users view own verification files" on storage.objects for select to authenticated
using (bucket_id = 'private-verification' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_mujahid_admin()));

drop policy if exists "admins manage verification files" on storage.objects;
create policy "admins manage verification files" on storage.objects for delete to authenticated
using (bucket_id = 'private-verification' and public.is_mujahid_admin());

insert into public.app_settings(setting_key, setting_value) values
('support_phone', '01960405749'),
('developer_name', 'Black Cyber Security Bangladesh Team')
on conflict (setting_key) do update set setting_value = excluded.setting_value, updated_at = now();

-- Seed editable payment methods. Replace the sample account numbers from the admin panel before accepting payments.
insert into public.payment_methods(name, account_number, account_type, instructions) values
('bKash', 'ADMIN_SET_NUMBER', 'Personal', 'Send money, then submit the transaction ID.'),
('Nagad', 'ADMIN_SET_NUMBER', 'Personal', 'Send money, then submit the transaction ID.'),
('Rocket', 'ADMIN_SET_NUMBER', 'Personal', 'Send money, then submit the transaction ID.')
on conflict (name) do nothing;

-- IMPORTANT: after your first signup, promote your own profile to admin from SQL Editor:
-- update public.profiles set role = 'admin' where id = (select id from auth.users where email = 'YOUR_LOGIN_EMAIL');


-- Admin manually fulfills offer orders and sets a customer-visible status/note.
alter table public.pack_orders add column if not exists admin_note text;
alter table public.pack_orders add column if not exists admin_note text;
alter table public.pack_orders add column if not exists updated_at timestamptz not null default now();

create or replace function public.admin_update_pack_order(
  p_order_id uuid,
  p_status text,
  p_note text default null
)
returns void language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_mujahid_admin() then raise exception 'Admin permission required'; end if;
  if p_status not in ('processing','successful','failed') then
    raise exception 'Invalid order status';
  end if;
  update public.pack_orders
  set status = p_status,
      admin_note = nullif(trim(p_note),''),
      updated_at = now()
  where id = p_order_id;
  if not found then raise exception 'Order not found'; end if;
end;
$$;
revoke all on function public.admin_update_pack_order(uuid,text,text) from public;
grant execute on function public.admin_update_pack_order(uuid,text,text) to authenticated;


-- Latest safe manual-order workflow (also available as supabase/manual-order-refund.sql).
create or replace function public.admin_update_pack_order(
  p_order_id uuid, p_status text, p_note text default null
)
returns void language plpgsql security definer
set search_path = public
as $$
declare r public.pack_orders%rowtype;
begin
  if not public.is_mujahid_admin() then raise exception 'Admin permission required'; end if;
  if p_status not in ('processing','successful','failed') then raise exception 'Invalid order status'; end if;
  select * into r from public.pack_orders where id = p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if r.status in ('successful','failed','refunded') then raise exception 'This order has already been completed'; end if;
  if p_status = 'failed' then
    update public.wallets set balance = balance + r.price, updated_at = now() where user_id = r.user_id;
    insert into public.wallet_transactions(user_id, kind, amount, reference, note)
    values (r.user_id, 'refund', r.price, 'order-refund:' || r.id::text, 'Refund for failed manual offer order')
    on conflict (reference) do nothing;
  end if;
  update public.pack_orders set status = p_status, admin_note = nullif(trim(p_note),''), updated_at = now() where id = r.id;
end;
$$;
revoke all on function public.admin_update_pack_order(uuid,text,text) from public;
grant execute on function public.admin_update_pack_order(uuid,text,text) to authenticated;
