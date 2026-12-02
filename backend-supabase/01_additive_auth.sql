-- =====================================================================
-- DOLLAR STORE — 01_additive_auth.sql      ADDITIVE ONLY
-- Never drops, never replaces an existing function/trigger/policy, never
-- revokes a grant, never enables RLS, never deletes data. Every step
-- checks whether the thing already exists and skips it if so.
-- Run 00_AUDIT_readonly.sql first. Safe to re-run.
-- =====================================================================

-- 1) profiles: create (hardened) only if absent; add only missing columns ----------
do $$
begin
  if to_regclass('public.profiles') is null then
    create table public.profiles (
      id           uuid primary key references auth.users(id) on delete cascade,
      username     text,
      display_name text,
      full_name    text,
      phone        text,
      country      text,
      role         text not null default 'customer' check (role in ('customer','seller','admin')),
      status       text not null default 'active',
      created_at   timestamptz not null default now()
    );
    -- Brand-new table => safe to lock it down (nothing else depends on it yet).
    -- Without this, anyone holding the public key could set their own role to admin.
    alter table public.profiles enable row level security;
    create policy ds_profiles_select_own on public.profiles for select to authenticated
      using (id = auth.uid());
    create policy ds_profiles_update_own on public.profiles for update to authenticated
      using (id = auth.uid()) with check (id = auth.uid());
    revoke all on public.profiles from anon, authenticated;
    grant select on public.profiles to authenticated;
    grant update (full_name, display_name, phone, country) on public.profiles to authenticated;
    raise notice 'Created profiles with RLS + column protection (users cannot change role/status).';
  else
    raise notice 'profiles already exists - left as is (check the audit for RLS/privilege warnings).';
  end if;
end $$;
alter table public.profiles add column if not exists username     text;
alter table public.profiles add column if not exists display_name text;
alter table public.profiles add column if not exists full_name    text;
alter table public.profiles add column if not exists phone        text;
alter table public.profiles add column if not exists country      text;
alter table public.profiles add column if not exists role   text not null default 'customer';
alter table public.profiles add column if not exists status text not null default 'active';

-- 2) case-insensitive unique usernames (skipped with a notice if existing data has duplicates)
do $$ begin
  create unique index if not exists profiles_username_lower_key
    on public.profiles (lower(username)) where username is not null;
exception when others then
  raise notice 'Skipped unique username index: %  (fix duplicate usernames, then re-run)', sqlerrm;
end $$;

-- 3) is_username_available(p_username) — only if the project has no such function
do $$ begin
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                  where n.nspname = 'public' and p.proname = 'is_username_available') then
    execute $f$
      create function public.is_username_available(p_username text) returns boolean
      language sql stable security definer set search_path = public as $b$
        select lower(trim(coalesce(p_username,''))) ~ '^[a-z0-9_]{3,24}$'
           and lower(trim(p_username)) <> all (array['admin','administrator','dollaradmin','dollarstore',
                                                     'owner','support','system','root','moderator'])
           and not exists (select 1 from public.profiles where lower(username) = lower(trim(p_username)))
      $b$ $f$;
    execute 'revoke all on function public.is_username_available(text) from public';
    execute 'grant execute on function public.is_username_available(text) to anon, authenticated';
    raise notice 'Created is_username_available';
  else
    raise notice 'is_username_available already exists — left untouched';
  end if;
end $$;

-- 4) profile-on-signup trigger — ONLY if auth.users has no custom trigger yet.
--    Role is always 'customer'; sign-up metadata can never grant seller/admin.
create or replace function public.ds_handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_username text := nullif(lower(trim(coalesce(new.raw_user_meta_data->>'username',''))),'');
  v_name     text := nullif(trim(coalesce(new.raw_user_meta_data->>'display_name',
                                          new.raw_user_meta_data->>'full_name','')),'');
begin
  if v_username is not null and v_username !~ '^[a-z0-9_]{3,24}$' then
    raise exception 'invalid_username';
  end if;
  insert into public.profiles (id, username, display_name, full_name, role, status)
  values (new.id, v_username, v_name, v_name, 'customer', 'active')
  on conflict (id) do nothing;
  return new;
end $$;

do $$ begin
  if (select count(*) from pg_trigger where tgrelid = 'auth.users'::regclass and not tgisinternal) = 0 then
    create trigger ds_on_auth_user_created after insert on auth.users
      for each row execute function public.ds_handle_new_user();
    raise notice 'Created trigger ds_on_auth_user_created';
  else
    raise notice 'auth.users already has trigger(s) — NOT adding another. Confirm yours creates a profiles row.';
  end if;
end $$;

-- 5) backfill profiles for existing auth users that have none (skipped if your table has extra NOT NULL columns)
do $$ begin
  insert into public.profiles (id, display_name, full_name)
  select u.id, split_part(u.email,'@',1), split_part(u.email,'@',1)
    from auth.users u left join public.profiles p on p.id = u.id
   where p.id is null;
exception when others then
  raise notice 'Backfill skipped: %', sqlerrm;
end $$;

-- 6) rate-limit storage for the edge functions (all new, ds_-prefixed, service-role only)
create table if not exists public.ds_login_attempts (
  id bigint generated always as identity primary key,
  key text not null,
  created_at timestamptz not null default now()
);
create index if not exists ds_login_attempts_key_idx on public.ds_login_attempts (key, created_at desc);
alter table public.ds_login_attempts enable row level security;   -- no policies = no client access

create or replace function public.ds_check_login_rate(p_key text, p_max int, p_window_seconds int)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  delete from public.ds_login_attempts where created_at < now() - interval '1 day';
  return (select count(*) from public.ds_login_attempts
           where key = p_key and created_at > now() - make_interval(secs => p_window_seconds)) < p_max;
end $$;
create or replace function public.ds_record_login_failure(p_key text) returns void
language sql security definer set search_path = public as $$
  insert into public.ds_login_attempts (key) values (p_key) $$;
create or replace function public.ds_clear_login_attempts(p_key text) returns void
language sql security definer set search_path = public as $$
  delete from public.ds_login_attempts where key = p_key $$;
revoke all on function public.ds_check_login_rate(text,int,int), public.ds_record_login_failure(text),
                       public.ds_clear_login_attempts(text) from public, anon, authenticated;
grant execute on function public.ds_check_login_rate(text,int,int), public.ds_record_login_failure(text),
                          public.ds_clear_login_attempts(text) to service_role;

-- 7) ADMIN BOOTSTRAP — run manually, only AFTER that person has signed up on the site
-- update public.profiles set role = 'admin'
--  where id = (select id from auth.users where lower(email) = lower('YOUR-ADMIN-EMAIL'));

-- =====================================================================
-- OPTIONAL HARDENING — commented out on purpose. Use ONLY if the audit
-- shows 'privilege' or 'row level security' WARNINGs on profiles, and
-- you have confirmed nothing else in your project relies on the current
-- behaviour. Enabling RLS changes what every query can see.
-- =====================================================================
-- alter table public.profiles enable row level security;
-- create policy ds_profiles_select_own on public.profiles for select to authenticated using (id = auth.uid());
-- create policy ds_profiles_update_own on public.profiles for update to authenticated
--   using (id = auth.uid()) with check (id = auth.uid());
-- revoke update on public.profiles from authenticated;            -- then re-grant only safe columns:
-- grant  update (full_name, display_name, phone, country) on public.profiles to authenticated;
