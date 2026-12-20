-- Mujahid Telecom: separate homepage design settings; preserves existing app_settings data
create table if not exists public.homepage_design_settings (
  id boolean primary key default true check (id = true),
  notice_text text not null default 'Mujahid Telecom-এ স্বাগতম!',
  font_family text not null default 'Hind Siliguri',
  updated_at timestamptz not null default now()
);
insert into public.homepage_design_settings (id) values (true)
on conflict (id) do nothing;

create table if not exists public.app_banners (
  id uuid primary key default gen_random_uuid(),
  image_path text not null,
  sort_order integer not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.homepage_design_settings enable row level security;
alter table public.app_banners enable row level security;

drop policy if exists "Public can read homepage design settings" on public.homepage_design_settings;
create policy "Public can read homepage design settings"
on public.homepage_design_settings for select to anon, authenticated using (true);

drop policy if exists "Admins manage homepage design settings" on public.homepage_design_settings;
create policy "Admins manage homepage design settings"
on public.homepage_design_settings for all to authenticated
using (exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'))
with check (exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));

drop policy if exists "Public can read active banners" on public.app_banners;
create policy "Public can read active banners"
on public.app_banners for select to anon, authenticated
using (active=true or exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));

drop policy if exists "Admins manage banners" on public.app_banners;
create policy "Admins manage banners"
on public.app_banners for all to authenticated
using (exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'))
with check (exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('app-banners','app-banners',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "Public read app banners" on storage.objects;
create policy "Public read app banners" on storage.objects for select to anon, authenticated
using (bucket_id='app-banners');

drop policy if exists "Admins upload app banners" on storage.objects;
create policy "Admins upload app banners" on storage.objects for insert to authenticated
with check (bucket_id='app-banners' and exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));

drop policy if exists "Admins update app banners" on storage.objects;
create policy "Admins update app banners" on storage.objects for update to authenticated
using (bucket_id='app-banners' and exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'))
with check (bucket_id='app-banners' and exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));

drop policy if exists "Admins delete app banners" on storage.objects;
create policy "Admins delete app banners" on storage.objects for delete to authenticated
using (bucket_id='app-banners' and exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'));
