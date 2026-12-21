-- Mujahid Telecom: make admin-published homepage content and offers visible to customers.
-- Run this file in Supabase SQL Editor. This does not expose customer/private records.

-- Public customers can read active offers; only admins can manage them.
alter table public.offers enable row level security;
drop policy if exists "offers read active or admin" on public.offers;
drop policy if exists "Public read active offers" on public.offers;
create policy "Public read active offers" on public.offers
for select to anon, authenticated
using (active = true or public.is_mujahid_admin());
grant select on public.offers to anon, authenticated;

-- Homepage notice/font settings are public-read, admin-write.
alter table public.homepage_design_settings enable row level security;
drop policy if exists "Public can read homepage design settings" on public.homepage_design_settings;
create policy "Public can read homepage design settings" on public.homepage_design_settings
for select to anon, authenticated using (true);
drop policy if exists "Admins manage homepage design settings" on public.homepage_design_settings;
create policy "Admins manage homepage design settings" on public.homepage_design_settings
for all to authenticated
using (public.is_mujahid_admin())
with check (public.is_mujahid_admin());
grant select on public.homepage_design_settings to anon, authenticated;
grant insert, update, delete on public.homepage_design_settings to authenticated;

-- Active homepage banners are visible to customers; admin retains management access.
alter table public.app_banners enable row level security;
drop policy if exists "Public can read active banners" on public.app_banners;
create policy "Public can read active banners" on public.app_banners
for select to anon, authenticated
using (active = true or public.is_mujahid_admin());
drop policy if exists "Admins manage banners" on public.app_banners;
create policy "Admins manage banners" on public.app_banners
for all to authenticated
using (public.is_mujahid_admin())
with check (public.is_mujahid_admin());
grant select on public.app_banners to anon, authenticated;
grant insert, update, delete on public.app_banners to authenticated;

-- Public banner image delivery.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('app-banners', 'app-banners', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true;

drop policy if exists "Public read app banners" on storage.objects;
create policy "Public read app banners" on storage.objects
for select to anon, authenticated using (bucket_id = 'app-banners');
