-- =====================================================================
-- DOLLAR STORE — 05_admin_verified_seller.sql
-- Makes asdhossamhassan11@gmail.com:
--   * ADMIN            (profiles.role = 'admin', status 'active')
--   * email CONFIRMED  (auth.users.email_confirmed_at)
--   * a fully VERIFIED + ACTIVE SELLER (seller_profiles.verified = true,
--     status = 'active') — the two columns the app checks.
-- Safe to re-run. Column-aware: it reads information_schema and only
-- touches columns that really exist, so it cannot fail on a name mismatch.
-- Run in Supabase -> SQL Editor (runs as postgres, so no role-change guard
-- blocks it). Then run 04_inspect_account.sql to confirm.
-- =====================================================================
do $$
declare
  v_email text := 'asdhossamhassan11@gmail.com';
  v_id    uuid;
  v_name  text;
  r       record;
  v_cols  text;
  v_vals  text;
  v_has_sp boolean := to_regclass('public.seller_profiles') is not null;
begin
  select id, coalesce(nullif(raw_user_meta_data->>'display_name',''), split_part(email,'@',1))
    into v_id, v_name
    from auth.users where lower(email) = lower(v_email);
  if v_id is null then
    raise exception 'No auth.users account for %. Sign up on the site (or Authentication > Users > Add user) first, then re-run.', v_email;
  end if;

  -- 1) confirm the email (admin explicitly asked for this account)
  update auth.users set email_confirmed_at = coalesce(email_confirmed_at, now()) where id = v_id;
  begin  -- clear any ban flag if the column exists
    update auth.users set banned_until = null where id = v_id and banned_until is not null;
  exception when others then null; end;

  -- 2) profiles: make sure a row exists, then set admin + active
  if not exists (select 1 from public.profiles where id = v_id) then
    insert into public.profiles (id) values (v_id);
  end if;
  update public.profiles set role = 'admin', status = 'active' where id = v_id;

  -- 2b) any extra verification-style flags that exist on profiles (best effort, one by one)
  for r in
    select column_name, data_type from information_schema.columns
     where table_schema = 'public' and table_name = 'profiles'
       and column_name in ('verified','is_verified','email_verified','is_active','is_approved','approved','is_seller','active')
  loop
    begin
      if r.data_type = 'boolean' then
        execute format('update public.profiles set %I = true where id = $1', r.column_name) using v_id;
      end if;
    exception when others then
      raise notice 'profiles.% skipped: %', r.column_name, sqlerrm;
    end;
  end loop;
  for r in
    select column_name, data_type from information_schema.columns
     where table_schema = 'public' and table_name = 'profiles'
       and column_name in ('verified_at','email_verified_at','approved_at')
       and data_type like 'timestamp%'
  loop
    begin
      execute format('update public.profiles set %I = coalesce(%I, now()) where id = $1', r.column_name, r.column_name) using v_id;
    exception when others then
      raise notice 'profiles.% skipped: %', r.column_name, sqlerrm;
    end;
  end loop;

  -- 3) seller_profiles: verified + active
  if not v_has_sp then
    raise notice 'public.seller_profiles does not exist in this project - seller step skipped.';
  else
    if not exists (select 1 from public.seller_profiles where to_jsonb(seller_profiles)->>'user_id' = v_id::text) then
      -- Build an INSERT from the real columns: user_id, id (if uuid without a
      -- default we reuse the user id, which is what the app expects), names,
      -- and a safe filler for any other NOT NULL column that has no default.
      v_cols := ''; v_vals := '';
      for r in
        select column_name, data_type, is_nullable, column_default, is_generated, is_identity
          from information_schema.columns
         where table_schema = 'public' and table_name = 'seller_profiles'
         order by ordinal_position
      loop
        continue when r.is_generated = 'ALWAYS' or r.is_identity = 'YES';
        if r.column_name = 'user_id' then
          v_cols := v_cols || ',' || quote_ident(r.column_name); v_vals := v_vals || ',' || quote_literal(v_id::text) || '::uuid';
        elsif r.column_name = 'id' and r.data_type = 'uuid' then
          v_cols := v_cols || ',id'; v_vals := v_vals || ',' || quote_literal(v_id::text) || '::uuid';
        elsif r.column_name in ('store_name','display_name','name') and r.data_type in ('text','character varying') then
          v_cols := v_cols || ',' || quote_ident(r.column_name); v_vals := v_vals || ',' || quote_literal('Dollar Store Admin Shop');
        elsif r.column_name = 'verified' and r.data_type = 'boolean' then
          v_cols := v_cols || ',verified'; v_vals := v_vals || ',true';
        elsif r.column_name = 'status' and r.data_type in ('text','character varying') then
          v_cols := v_cols || ',status'; v_vals := v_vals || ',' || quote_literal('active');
        elsif r.is_nullable = 'NO' and r.column_default is null then
          v_cols := v_cols || ',' || quote_ident(r.column_name);
          v_vals := v_vals || ',' || case
            when r.data_type in ('text','character varying') then quote_literal('')
            when r.data_type in ('integer','bigint','smallint','numeric','real','double precision') then '0'
            when r.data_type = 'boolean' then 'false'
            when r.data_type in ('jsonb','json') then quote_literal('{}') || '::' || r.data_type
            when r.data_type like 'timestamp%' then 'now()'
            when r.data_type = 'date' then 'current_date'
            when r.data_type = 'ARRAY' then 'null'
            else 'null' end;
        end if;
      end loop;
      execute format('insert into public.seller_profiles (%s) values (%s)', substr(v_cols, 2), substr(v_vals, 2));
      raise notice 'Created a seller_profiles row for %.', v_email;
    end if;

    -- verified + active, then optional extras (each independent, best effort)
    update public.seller_profiles set verified = true, status = 'active'
     where to_jsonb(seller_profiles)->>'user_id' = v_id::text;
    for r in
      select column_name, data_type from information_schema.columns
       where table_schema = 'public' and table_name = 'seller_profiles'
         and column_name in ('is_verified','is_active','approved','is_approved','suspended')
         and data_type = 'boolean'
    loop
      begin
        execute format('update public.seller_profiles set %I = %s where to_jsonb(seller_profiles)->>''user_id'' = $1',
                       r.column_name, case when r.column_name = 'suspended' then 'false' else 'true' end) using v_id::text;
      exception when others then raise notice 'seller_profiles.% skipped: %', r.column_name, sqlerrm; end;
    end loop;
    for r in
      select column_name from information_schema.columns
       where table_schema = 'public' and table_name = 'seller_profiles'
         and column_name in ('verified_at','approved_at') and data_type like 'timestamp%'
    loop
      begin
        execute format('update public.seller_profiles set %I = coalesce(%I, now()) where to_jsonb(seller_profiles)->>''user_id'' = $1',
                       r.column_name, r.column_name) using v_id::text;
      exception when others then raise notice 'seller_profiles.% skipped: %', r.column_name, sqlerrm; end;
    end loop;
  end if;

  raise notice 'DONE: % (id=%) is admin, email-confirmed, active%.', v_email, v_id,
               case when v_has_sp then ' and a verified active seller' else '' end;
end $$;

-- Verification (shows one row):
select u.email, u.email_confirmed_at is not null as email_confirmed,
       p.role, p.status as profile_status,
       s.verified as seller_verified, s.status as seller_status
  from auth.users u
  left join public.profiles p on p.id = u.id
  left join public.seller_profiles s on to_jsonb(s)->>'user_id' = u.id::text
 where lower(u.email) = lower('asdhossamhassan11@gmail.com');
