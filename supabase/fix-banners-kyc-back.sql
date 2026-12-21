-- Mujahid Telecom: repair public homepage banner delivery and identity-document review.
-- Safe to run more than once. Does not delete customer data.

-- 1) Banner images: getPublicUrl() requires a public bucket.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('app-banners','app-banners',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=true,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "Public read app banners" on storage.objects;
create policy "Public read app banners" on storage.objects
for select to anon, authenticated using (bucket_id='app-banners');

drop policy if exists "Admins upload app banners" on storage.objects;
create policy "Admins upload app banners" on storage.objects
for insert to authenticated with check (
  bucket_id='app-banners' and exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'
  )
);

drop policy if exists "Admins update app banners" on storage.objects;
create policy "Admins update app banners" on storage.objects
for update to authenticated using (
  bucket_id='app-banners' and exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'
  )
) with check (
  bucket_id='app-banners' and exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'
  )
);

drop policy if exists "Admins delete app banners" on storage.objects;
create policy "Admins delete app banners" on storage.objects
for delete to authenticated using (
  bucket_id='app-banners' and exists (
    select 1 from public.profiles p where p.id=auth.uid() and p.role='admin'
  )
);

-- 2) NID and birth-certificate documents must both be supported.
alter table public.kyc_submissions
  add column if not exists document_type text not null default 'nid',
  add column if not exists birth_certificate_path text;

alter table public.kyc_submissions
  alter column id_front_path drop not null,
  alter column id_back_path drop not null;

alter table public.kyc_submissions
  drop constraint if exists kyc_document_paths_check;

alter table public.kyc_submissions
  add constraint kyc_document_paths_check check (
    (document_type='nid' and id_front_path is not null and id_back_path is not null and birth_certificate_path is null)
    or
    (document_type='birth_certificate' and birth_certificate_path is not null and id_front_path is null and id_back_path is null)
  );

grant select, insert, update on public.kyc_submissions to authenticated;

drop policy if exists "kyc read own or admin" on public.kyc_submissions;
create policy "kyc read own or admin" on public.kyc_submissions
for select to authenticated using (user_id=auth.uid() or public.is_mujahid_admin());

drop policy if exists "customer submit own kyc" on public.kyc_submissions;
create policy "customer submit own kyc" on public.kyc_submissions
for insert to authenticated with check (user_id=auth.uid() and status='pending' and reviewed_by is null);

drop policy if exists "customer update own pending kyc" on public.kyc_submissions;
create policy "customer update own pending kyc" on public.kyc_submissions
for update to authenticated using (user_id=auth.uid() and status in ('pending','rejected'))
with check (user_id=auth.uid() and status='pending' and reviewed_by is null);

drop policy if exists "admin review kyc" on public.kyc_submissions;
create policy "admin review kyc" on public.kyc_submissions
for update to authenticated using (public.is_mujahid_admin())
with check (public.is_mujahid_admin());

-- Ensure KYC images stay private and are accessible only to their owner and admins.
insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('private-verification','private-verification',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "users upload own verification files" on storage.objects;
create policy "users upload own verification files" on storage.objects
for insert to authenticated with check (
  bucket_id='private-verification' and (storage.foldername(name))[1]=auth.uid()::text
);

drop policy if exists "users view own verification files" on storage.objects;
create policy "users view own verification files" on storage.objects
for select to authenticated using (
  bucket_id='private-verification' and (
    (storage.foldername(name))[1]=auth.uid()::text or public.is_mujahid_admin()
  )
);
