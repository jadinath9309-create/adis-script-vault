-- ADI'S SCRIPT VAULT: accounts, admin, music. REPLACES 001 (do not run 001).
-- Uses your existing public.admins table. Drops and deletes nothing. All or nothing.
begin;

do $$ begin
  if to_regclass('public.admins') is null or to_regclass('public.scripts') is null then
    raise exception 'admins or scripts table not found. Is this the right project?';
  end if;
  if to_regclass('public.profiles') is not null or to_regclass('public.music_tracks') is not null then
    raise exception 'profiles or music_tracks already exists. Nothing was changed.';
  end if;
end $$;

create function public.asv_is_admin() returns boolean
language sql stable security definer set search_path = '' as
$$ select exists (select 1 from public.admins where id = auth.uid()) $$;

create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  player_id text not null unique
    default 'ADI-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,10)),
  username text not null check (username ~ '^[A-Za-z][A-Za-z0-9_]{2,19}$'),
  avatar smallint not null default 1 check (avatar between 1 and 12),
  status text not null default 'active' check (status in ('active','suspended')),
  username_changed_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index profiles_username_ci on public.profiles (lower(username));

create function public.asv_username_ok(n text) returns boolean
language sql immutable set search_path = '' as $$
  select coalesce(n ~ '^[A-Za-z][A-Za-z0-9_]{2,19}$'
    and lower(n) !~ '^(admin|administrator|moderator|mod|owner|support|staff|system|adi|root|official)$'
    and lower(n) !~ '^player_|fuck|shit|bitch|porn', false)
$$;

create function public.username_available(n text) returns boolean
language sql stable security definer set search_path = '' as $$
  select public.asv_username_ok(n)
    and not exists (select 1 from public.profiles where lower(username) = lower(n))
$$;

create function public.asv_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  fallback text := 'player_' || substr(md5(new.id::text),1,10);
  wanted text := new.raw_user_meta_data->>'username';
begin
  if not public.asv_username_ok(wanted) then wanted := fallback; end if;
  begin
    insert into public.profiles (id, username) values (new.id, wanted);
  exception when unique_violation then
    insert into public.profiles (id, username) values (new.id, fallback);
  end;
  return new;
end $$;

create trigger asv_on_auth_user_created after insert on auth.users
  for each row execute function public.asv_new_user();

insert into public.profiles (id, username, created_at)
select id, 'player_' || substr(md5(id::text),1,10), created_at from auth.users;

create function public.change_username(n text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.asv_username_ok(n) then raise exception 'That username is not allowed'; end if;
  update public.profiles set username = n, username_changed_at = now()
   where id = auth.uid() and status = 'active'
     and (username_changed_at is null or username_changed_at < now() - interval '30 days');
  if not found then raise exception 'You can change your username once every 30 days'; end if;
exception when unique_violation then raise exception 'That username is taken';
end $$;

create function public.admin_set_status(target uuid, new_status text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not public.asv_is_admin() then raise exception 'Admins only'; end if;
  update public.profiles set status = new_status
   where id = target and not exists (select 1 from public.admins where id = target);
  if not found then raise exception 'Admins cannot be suspended'; end if;
end $$;

-- Requires a password sign-in within the last 5 minutes, read from the signed token.
create function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
begin
  if public.asv_is_admin() or not exists
     (select 1 from public.profiles where id = auth.uid() and status = 'active') then
    raise exception 'This account cannot be deleted here';
  end if;
  if not exists (
    select 1 from jsonb_array_elements(coalesce(auth.jwt()->'amr', '[]'::jsonb)) a
    where a->>'method' = 'password'
      and (a->>'timestamp')::bigint > extract(epoch from now()) - 300
  ) then
    raise exception 'Enter your password again, then retry';
  end if;
  delete from auth.users where id = auth.uid();
end $$;

alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (avatar) on public.profiles to authenticated;
create policy profiles_read on public.profiles for select to authenticated
  using (id = auth.uid() or public.asv_is_admin());
create policy profiles_avatar on public.profiles for update to authenticated
  using (id = auth.uid() and status = 'active') with check (id = auth.uid());

-- Music tracks (the player and manager arrive in the next part).
create table public.music_tracks (
  id bigint generated always as identity primary key,
  title text not null check (char_length(title) between 1 and 100),
  url text not null check (url ~ '^https://[^[:space:]]+$'),
  enabled boolean not null default true,
  position int not null default 0
);
alter table public.music_tracks enable row level security;
create policy music_read on public.music_tracks for select using (enabled or public.asv_is_admin());
create policy music_admin on public.music_tracks for all to authenticated
  using (public.asv_is_admin()) with check (public.asv_is_admin());

-- Lock down your content before public sign-up. "Restrictive" rules apply on top
-- of any older rule, so only admins can write even if an old rule was too open.
do $$
declare t text;
begin
  foreach t in array array['scripts','executors','games'] loop
    if to_regclass('public.'||t) is null then continue; end if;
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy asv_read on public.%I for select using (true)', t);
    execute format('create policy asv_admin on public.%I for all to authenticated using (public.asv_is_admin()) with check (public.asv_is_admin())', t);
    execute format('create policy asv_gate_ins on public.%I as restrictive for insert with check (public.asv_is_admin())', t);
    execute format('create policy asv_gate_upd on public.%I as restrictive for update using (public.asv_is_admin())', t);
    execute format('create policy asv_gate_del on public.%I as restrictive for delete using (public.asv_is_admin())', t);
  end loop;
end $$;

alter table public.admins enable row level security;
create policy asv_admin_self on public.admins for select to authenticated using (id = auth.uid());
revoke insert, update, delete on public.admins from anon, authenticated;

create policy asv_img_ins on storage.objects as restrictive for insert
  with check (bucket_id <> 'script-images' or public.asv_is_admin());
create policy asv_img_upd on storage.objects as restrictive for update
  using (bucket_id <> 'script-images' or public.asv_is_admin());
create policy asv_img_del on storage.objects as restrictive for delete
  using (bucket_id <> 'script-images' or public.asv_is_admin());

revoke execute on function public.asv_is_admin(), public.asv_username_ok(text),
  public.username_available(text), public.asv_new_user(), public.change_username(text),
  public.admin_set_status(uuid,text), public.delete_my_account()
  from public, anon, authenticated;
grant execute on function public.asv_is_admin(), public.username_available(text) to anon, authenticated;
grant execute on function public.change_username(text), public.admin_set_status(uuid,text),
  public.delete_my_account() to authenticated;

commit;
