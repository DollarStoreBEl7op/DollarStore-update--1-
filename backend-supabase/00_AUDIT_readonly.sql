-- =====================================================================
-- DOLLAR STORE — 00_AUDIT_readonly.sql
-- READ-ONLY. Changes nothing. Run in the Supabase SQL editor FIRST and
-- look at the result table. It tells you what your project already has,
-- so you only add what is genuinely missing.
-- =====================================================================
with
want_tables(t) as (values ('profiles'),('seller_profiles'),('products'),('product_variants'),
                          ('categories'),('orders'),('order_items'),('notifications'),('vip_partners')),
want_fns(f) as (values ('get_marketplace_snapshot'),('is_username_available'),('get_seller_orders'),
  ('get_seller_keys'),('get_seller_earnings'),('save_seller_listing'),('update_listing'),('delete_listing'),
  ('set_listing_status'),('add_digital_keys'),('revoke_digital_key'),('submit_seller_application_with_documents'),
  ('review_seller_application'),('update_seller_profile'),('request_payout'),('review_payout'),
  ('submit_review'),('toggle_favorite'),('open_marketplace_ticket'),('reply_marketplace_ticket'),
  ('open_marketplace_dispute'),('report_marketplace_listing'),('marketplace_admin_action'),
  ('update_marketplace_settings')),
checks as (
  select 'table' cat, t item,
         case when to_regclass('public.'||t) is not null then 'OK' else 'MISSING' end status, '' detail
    from want_tables
  union all
  select 'function (rpc)', f,
         case when exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                            where n.nspname = 'public' and p.proname = f) then 'OK' else 'MISSING' end, ''
    from want_fns
  union all
  select 'profiles column', c.col,
         case when exists (select 1 from information_schema.columns
                            where table_schema='public' and table_name='profiles' and column_name = c.col)
              then 'OK' else 'MISSING' end, ''
    from (values ('id'),('username'),('display_name'),('full_name'),('phone'),('country'),('role'),('status')) c(col)
   where to_regclass('public.profiles') is not null
  union all
  select 'row level security', c.relname,
         case when c.relrowsecurity then 'OK' else 'WARNING' end,
         case when c.relrowsecurity then 'RLS enabled'
              else 'RLS DISABLED: any signed-in user may read/write every row' end
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r'
     and c.relname in ('profiles','orders','order_items','notifications','seller_profiles')
  union all
  select 'trigger on auth.users', tgname, 'INFO', pg_get_triggerdef(oid)
    from pg_trigger where tgrelid = 'auth.users'::regclass and not tgisinternal
  union all
  select 'storage bucket', 'seller-documents',
         case when not exists (select 1 from storage.buckets b where b.id = 'seller-documents') then 'MISSING'
              when exists (select 1 from storage.buckets b where b.id = 'seller-documents' and b.public) then 'WARNING'
              else 'OK' end,
         'must exist and be PRIVATE (it holds ID photos)'
  union all
  select 'privilege', 'client can UPDATE profiles.'||g.column_name,
         'WARNING', 'if a user can change role/status via the API they can make themselves admin, unless an RLS check or trigger blocks it'
    from information_schema.column_privileges g
   where g.table_schema='public' and g.table_name='profiles' and g.column_name in ('role','status')
     and g.privilege_type='UPDATE' and g.grantee in ('authenticated','anon','PUBLIC')
)
select * from checks order by cat, item;
