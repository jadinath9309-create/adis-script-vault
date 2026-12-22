-- ADI'S SCRIPT VAULT — Supabase setup SQL
-- Run in Supabase Dashboard > SQL Editor after checking your existing table column types.
-- This script assumes scripts.id is UUID or integer (either is fine) and admins.id is UUID.
-- Do not put a service_role key in the website.

-- 1) Enable RLS.
alter table public.scripts enable row level security;
alter table public.admins enable row level security;

-- 2) Remove/replace older policies with these names if you previously created them.
drop policy if exists "Public can read scripts" on public.scripts;
drop policy if exists "Admins can insert scripts" on public.scripts;
drop policy if exists "Admins can update scripts" on public.scripts;
drop policy if exists "Admins can delete scripts" on public.scripts;
drop policy if exists "Admin can read own admin row" on public.admins;

-- Admins can read only their own authorization row.
create policy "Admin can read own admin row"
on public.admins for select to authenticated
using (id = (select auth.uid()));

-- Public visitors can read the library.
create policy "Public can read scripts"
on public.scripts for select to anon, authenticated
using (true);

-- Only UUIDs present in admins can mutate scripts.
create policy "Admins can insert scripts"
on public.scripts for insert to authenticated
with check (exists (select 1 from public.admins a where a.id = (select auth.uid())));

create policy "Admins can update scripts"
on public.scripts for update to authenticated
using (exists (select 1 from public.admins a where a.id = (select auth.uid())))
with check (exists (select 1 from public.admins a where a.id = (select auth.uid())));

create policy "Admins can delete scripts"
on public.scripts for delete to authenticated
using (exists (select 1 from public.admins a where a.id = (select auth.uid())));

-- 3) Storage bucket. Public read is needed because visitors are not logged in.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('script-images', 'script-images', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = true, file_size_limit = 5242880,
allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "Public can view script images" on storage.objects;
drop policy if exists "Admins can upload script images" on storage.objects;
drop policy if exists "Admins can update script images" on storage.objects;
drop policy if exists "Admins can delete script images" on storage.objects;

create policy "Public can view script images"
on storage.objects for select to anon, authenticated
using (bucket_id = 'script-images');

create policy "Admins can upload script images"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'script-images'
  and exists (select 1 from public.admins a where a.id = (select auth.uid()))
);

create policy "Admins can update script images"
on storage.objects for update to authenticated
using (
  bucket_id = 'script-images'
  and exists (select 1 from public.admins a where a.id = (select auth.uid()))
)
with check (
  bucket_id = 'script-images'
  and exists (select 1 from public.admins a where a.id = (select auth.uid()))
);

create policy "Admins can delete script images"
on storage.objects for delete to authenticated
using (
  bucket_id = 'script-images'
  and exists (select 1 from public.admins a where a.id = (select auth.uid()))
);

-- 4) After creating the admin account in Authentication > Users, add its UUID:
-- insert into public.admins (id) values ('PASTE_AUTH_USER_UUID_HERE');
-- Never insert an email here. The value must be the exact Auth user UUID.
