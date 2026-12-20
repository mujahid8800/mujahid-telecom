-- Run once in Supabase SQL Editor for signup identity documents.
alter table public.kyc_submissions
  add column if not exists document_type text not null default 'nid'
    check (document_type in ('nid','birth_certificate')),
  add column if not exists birth_certificate_path text;

-- NID fields are optional only because birth registration is an alternative.
alter table public.kyc_submissions
  alter column id_front_path drop not null,
  alter column id_back_path drop not null;

-- Ensure exactly the required document paths are present for each type.
alter table public.kyc_submissions
  drop constraint if exists kyc_document_paths_check;
alter table public.kyc_submissions
  add constraint kyc_document_paths_check check (
    (document_type = 'nid' and id_front_path is not null and id_back_path is not null and birth_certificate_path is null)
    or
    (document_type = 'birth_certificate' and birth_certificate_path is not null and id_front_path is null and id_back_path is null)
  );

-- Private bucket and existing owner/admin-only policies are retained.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('private-verification','private-verification',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false, file_size_limit=5242880,
  allowed_mime_types=array['image/jpeg','image/png','image/webp'];
