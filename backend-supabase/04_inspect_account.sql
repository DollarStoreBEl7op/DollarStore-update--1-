-- =====================================================================
-- DOLLAR STORE — 04_inspect_account.sql          READ-ONLY (changes nothing)
-- Shows EXACT column names + values for asdhossamhassan11@gmail.com in
-- auth.users, public.profiles and public.seller_profiles, plus every
-- column that exists in those tables. Everything is returned in ONE result
-- table (the Supabase editor only shows the last result set).
-- Uses to_jsonb(row) so it can never fail on a column-name mismatch.
-- =====================================================================
with me as (
  select id, email, email_confirmed_at, last_sign_in_at, created_at, banned_until,
         raw_app_meta_data, raw_user_meta_data
    from auth.users
   where lower(email) = lower('asdhossamhassan11@gmail.com')
),
rows_ as (
  select '1 auth.users' as section, 'row' as item,
         (to_jsonb(me) - 'raw_app_meta_data' - 'raw_user_meta_data')::text as value from me
  union all
  select '1 auth.users', 'app_metadata',  raw_app_meta_data::text  from me
  union all
  select '1 auth.users', 'user_metadata', raw_user_meta_data::text from me
  union all
  select '2 public.profiles', 'row', to_jsonb(p)::text
    from public.profiles p join me on me.id = p.id
  union all
  select '3 public.seller_profiles', 'row', to_jsonb(s)::text
    from public.seller_profiles s join me on to_jsonb(s)->>'user_id' = me.id::text
  union all
  select '3 public.seller_profiles', 'row (matched by id)', to_jsonb(s)::text
    from public.seller_profiles s join me on to_jsonb(s)->>'id' = me.id::text
  union all
  select '4 columns of ' || c.table_name,
         c.column_name,
         c.data_type || case when c.is_nullable = 'NO' then ' NOT NULL' else '' end
           || coalesce(' default ' || c.column_default, '')
    from information_schema.columns c
   where c.table_schema = 'public' and c.table_name in ('profiles', 'seller_profiles')
  union all
  select '5 seller-related tables', t.table_name, 'table'
    from information_schema.tables t
   where t.table_schema = 'public'
     and (t.table_name ilike '%seller%' or t.table_name ilike '%application%')
  union all
  select '6 checks', 'account found in auth.users?',
         case when exists (select 1 from me) then 'YES' else 'NO - sign up on the site first' end
  union all
  select '6 checks', 'profiles row exists?',
         case when exists (select 1 from public.profiles p join me on me.id = p.id) then 'YES' else 'NO' end
  union all
  select '6 checks', 'seller_profiles row exists?',
         case when exists (select 1 from public.seller_profiles s join me
                            on to_jsonb(s)->>'user_id' = me.id::text) then 'YES' else 'NO' end
)
select * from rows_ order by section, item;
