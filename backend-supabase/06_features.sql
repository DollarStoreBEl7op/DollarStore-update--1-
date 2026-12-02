-- =====================================================================
-- DOLLAR STORE — 06_features.sql                              ADDITIVE ONLY
-- Backend for: real-time site metrics, group tickets + chat (Customer /
-- Seller-or-Booster / Admin), manual payments, tamper-evident per-ticket
-- ledger + owed balances (NO hold / freeze), Manual Orders, Booster role
-- and per-game Boosting hub.
--
-- Prerequisites: tables public.profiles and public.seller_profiles exist
-- (they do in your app). Run 05_admin_verified_seller.sql first if you
-- want your admin account to be able to use the seller features.
-- Everything is ds_-safe: create-if-not-exists, no drops, no data deletes.
-- Safe to re-run. Free-tier friendly: indexed, tiny rows, one cached
-- metrics call per minute, Realtime only on ticket_messages.
-- =====================================================================
do $$ begin
  if to_regclass('public.profiles') is null or to_regclass('public.seller_profiles') is null then
    raise exception 'public.profiles and public.seller_profiles must exist first.';
  end if;
end $$;

-- ---------- helpers ---------------------------------------------------
create or replace function public.ds_is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles p
                  where p.id = auth.uid() and p.role = 'admin' and p.status = 'active') $$;

-- a verified+active seller (an admin who also has a verified seller row counts)
create or replace function public.ds_is_seller(p_uid uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.seller_profiles s
                  join public.profiles p on p.id = s.user_id
                 where s.user_id = p_uid and s.verified = true and s.status = 'active'
                   and p.status = 'active' and p.role in ('seller','admin')) $$;

create table if not exists public.ds_booster_profiles (
  user_id       uuid primary key references auth.users(id) on delete cascade,
  status        text not null default 'pending' check (status in ('pending','approved','rejected','suspended')),
  rules_version text not null default 'v1',
  agreed_rules_at timestamptz,
  selfie_path   text,                      -- live-camera verification photo (private bucket)
  reviewed_by   uuid references auth.users(id),
  reviewed_at   timestamptz,
  created_at    timestamptz not null default now()
);
create or replace function public.ds_is_booster(p_uid uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.ds_booster_profiles b where b.user_id = p_uid and b.status = 'approved') $$;

grant execute on function public.ds_is_admin(), public.ds_is_seller(uuid), public.ds_is_booster(uuid) to authenticated;

-- ---------- settings --------------------------------------------------
create table if not exists public.ds_settings (key text primary key, value jsonb not null, updated_at timestamptz not null default now());
alter table public.ds_settings enable row level security;
insert into public.ds_settings(key, value) values ('commission_percent', '10'::jsonb) on conflict (key) do nothing;
drop policy if exists ds_settings_admin on public.ds_settings;
create policy ds_settings_admin on public.ds_settings for all to authenticated
  using (public.ds_is_admin()) with check (public.ds_is_admin());

-- =====================================================================
-- A) REAL METRICS  (visitors, buyers, sellers, customers, items sold, items listed)
-- =====================================================================
create table if not exists public.ds_site_visits (
  id         bigint generated always as identity primary key,
  visitor_id text not null check (length(visitor_id) between 8 and 64),
  path       text,
  created_at timestamptz not null default now()
);
create index if not exists ds_site_visits_visitor_idx on public.ds_site_visits (visitor_id, created_at desc);
alter table public.ds_site_visits enable row level security;          -- no policies: RPC only

create or replace function public.ds_record_visit(p_visitor text, p_path text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_visitor is null or length(p_visitor) not between 8 and 64 then return; end if;
  -- at most one entry per visitor per 30 minutes (keeps the free tier tiny)
  if exists (select 1 from public.ds_site_visits where visitor_id = p_visitor and created_at > now() - interval '30 minutes') then
    return;
  end if;
  insert into public.ds_site_visits(visitor_id, path) values (p_visitor, left(p_path, 200));
end $$;
grant execute on function public.ds_record_visit(text, text) to anon, authenticated;

create table if not exists public.ds_metrics_cache (id int primary key default 1 check (id = 1), data jsonb not null, computed_at timestamptz not null);
alter table public.ds_metrics_cache enable row level security;

create or replace function public.ds_compute_metrics() returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_visitors bigint := 0; v_entries bigint := 0; v_customers bigint := 0; v_buyers bigint := 0;
  v_sellers bigint := 0; v_sold bigint := 0; v_listed bigint := 0; v_n bigint;
begin
  begin select count(distinct visitor_id), count(*) into v_visitors, v_entries from public.ds_site_visits; exception when others then null; end;
  -- customers = real accounts with the customer role that have signed in at least once
  begin select count(*) into v_customers from public.profiles p join auth.users u on u.id = p.id
         where p.role = 'customer' and u.last_sign_in_at is not null; exception when others then null; end;
  -- sellers = verified + active
  begin select count(*) into v_sellers from public.seller_profiles where verified = true and status = 'active'; exception when others then null; end;
  -- buyers = distinct customers with a paid / delivered marketplace order or a completed manual order
  begin
    select count(*) into v_buyers from (
      select user_id as u from public.orders where payment_status = 'paid' or status in ('paid','delivered','completed')
      union
      select customer_id from public.manual_orders where status in ('paid','in_progress','delivered','completed')
    ) b where u is not null;
  exception when others then
    begin select count(distinct customer_id) into v_buyers from public.manual_orders where status in ('paid','in_progress','delivered','completed'); exception when others then null; end;
  end;
  -- items sold = quantity of delivered/paid marketplace order lines + completed manual orders
  begin
    select coalesce(sum(coalesce((to_jsonb(oi)->>'quantity')::bigint, 1)), 0) into v_n
      from public.order_items oi join public.orders o on o.id = oi.order_id
     where o.payment_status = 'paid' or o.status in ('paid','delivered','completed');
    v_sold := v_sold + v_n;
  exception when others then null; end;
  begin select count(*) into v_n from public.manual_orders where status = 'completed'; v_sold := v_sold + v_n; exception when others then null; end;
  -- items listed = active marketplace listings (first table that exists) + active manual services
  begin
    if to_regclass('public.listings') is not null then
      select count(*) into v_n from public.listings where coalesce(to_jsonb(listings)->>'status','active') = 'active';
    elsif to_regclass('public.products') is not null then
      select count(*) into v_n from public.products where coalesce(to_jsonb(products)->>'status','active') in ('active','published');
    else v_n := 0; end if;
    v_listed := v_listed + v_n;
  exception when others then null; end;
  begin select count(*) into v_n from public.manual_services where active; v_listed := v_listed + v_n; exception when others then null; end;

  return jsonb_build_object('visitors', v_visitors, 'entries', v_entries, 'customers', v_customers, 'buyers', v_buyers,
                            'sellers', v_sellers, 'items_sold', v_sold, 'items_listed', v_listed, 'as_of', now());
end $$;
revoke all on function public.ds_compute_metrics() from public, anon, authenticated;

create or replace function public.get_site_metrics() returns jsonb
language plpgsql security definer set search_path = public as $$
declare v jsonb; t timestamptz;
begin
  select data, computed_at into v, t from public.ds_metrics_cache where id = 1;
  if v is null or t < now() - interval '60 seconds' then
    v := public.ds_compute_metrics();
    insert into public.ds_metrics_cache(id, data, computed_at) values (1, v, now())
      on conflict (id) do update set data = excluded.data, computed_at = excluded.computed_at;
  end if;
  return v;
end $$;
grant execute on function public.get_site_metrics() to anon, authenticated;

-- =====================================================================
-- B) MANUAL SERVICES / MANUAL ORDERS / BOOSTING HUB
-- =====================================================================
create table if not exists public.ds_games (slug text primary key, name text not null, sort int not null default 100, active boolean not null default true);
alter table public.ds_games enable row level security;
drop policy if exists ds_games_read on public.ds_games;
create policy ds_games_read on public.ds_games for select to anon, authenticated using (active);
drop policy if exists ds_games_admin on public.ds_games;
create policy ds_games_admin on public.ds_games for all to authenticated using (public.ds_is_admin()) with check (public.ds_is_admin());
insert into public.ds_games(slug, name, sort) values
  ('league-of-legends','League of Legends',1),('valorant','Valorant',2),('cs2','Counter-Strike 2',3),('dota-2','Dota 2',4),
  ('fortnite','Fortnite',5),('apex-legends','Apex Legends',6),('overwatch-2','Overwatch 2',7),('rocket-league','Rocket League',8),
  ('call-of-duty','Call of Duty',9),('pubg-mobile','PUBG Mobile',10),('mobile-legends','Mobile Legends',11),('other','Other / أخرى',99)
on conflict (slug) do nothing;

-- Booster main accounts (screenshot + in-game name for OP.GG-style lookup), per game
create table if not exists public.ds_booster_accounts (
  id            uuid primary key default gen_random_uuid(),
  booster_id    uuid not null references auth.users(id) on delete cascade,
  game_slug     text not null references public.ds_games(slug),
  ingame_name   text not null check (length(ingame_name) between 2 and 60),   -- e.g. Riot ID  Name#TAG
  region        text,
  screenshot_path text,                    -- Main Account screenshot (private bucket)
  status        text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_by   uuid references auth.users(id),
  reviewed_at   timestamptz,
  created_at    timestamptz not null default now(),
  unique (booster_id, game_slug)
);
-- one table for both: category 'manual' (sellers) and 'boost' (boosters)
create table if not exists public.manual_services (
  id          uuid primary key default gen_random_uuid(),
  lister_id   uuid not null references auth.users(id) on delete cascade,
  category    text not null default 'manual' check (category in ('manual','boost')),
  game_slug   text not null references public.ds_games(slug),
  service_type text not null check (service_type in ('leveling','rank_boost','custom')),
  title       text not null check (length(title) between 3 and 120),
  description text check (length(description) <= 2000),
  est_hours   numeric(7,1) check (est_hours is null or est_hours > 0),
  price_egp   numeric(12,2) not null check (price_egp > 0),
  active      boolean not null default true,
  created_at  timestamptz not null default now()
);
create index if not exists manual_services_game_idx on public.manual_services (category, game_slug) where active;
create index if not exists manual_services_lister_idx on public.manual_services (lister_id);
alter table public.manual_services enable row level security;
drop policy if exists ms_read on public.manual_services;
create policy ms_read on public.manual_services for select to anon, authenticated
  using ((active and (public.ds_is_seller(lister_id) or public.ds_is_booster(lister_id))) or lister_id = auth.uid() or public.ds_is_admin());
drop policy if exists ms_insert on public.manual_services;
create policy ms_insert on public.manual_services for insert to authenticated
  with check (lister_id = auth.uid() and (
      (category = 'manual' and public.ds_is_seller())
   or (category = 'boost'  and public.ds_is_booster() and exists (
         select 1 from public.ds_booster_accounts a where a.booster_id = auth.uid() and a.game_slug = manual_services.game_slug and a.status = 'approved'))));
drop policy if exists ms_update on public.manual_services;
create policy ms_update on public.manual_services for update to authenticated
  using (lister_id = auth.uid() or public.ds_is_admin()) with check (lister_id = auth.uid() or public.ds_is_admin());
drop policy if exists ms_delete on public.manual_services;
create policy ms_delete on public.manual_services for delete to authenticated using (lister_id = auth.uid() or public.ds_is_admin());

alter table public.ds_booster_accounts enable row level security;
alter table public.ds_booster_profiles enable row level security;
drop policy if exists bp_read on public.ds_booster_profiles;
create policy bp_read on public.ds_booster_profiles for select to authenticated using (user_id = auth.uid() or public.ds_is_admin());
drop policy if exists ba_read on public.ds_booster_accounts;
create policy ba_read on public.ds_booster_accounts for select to authenticated using (booster_id = auth.uid() or public.ds_is_admin());
-- writes only through the RPCs below (no insert/update policies)

create or replace function public.apply_booster(p_agree boolean, p_selfie_path text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  if p_agree is not true then raise exception 'rules_not_accepted'; end if;
  if p_selfie_path is null or length(p_selfie_path) < 5 then raise exception 'selfie_required'; end if;
  insert into public.ds_booster_profiles(user_id, status, agreed_rules_at, selfie_path)
  values (auth.uid(), 'pending', now(), p_selfie_path)
  on conflict (user_id) do update
     set agreed_rules_at = now(), selfie_path = excluded.selfie_path,
         status = case when ds_booster_profiles.status = 'approved' then 'approved' else 'pending' end;
end $$;

create or replace function public.add_booster_account(p_game text, p_ingame_name text, p_region text, p_screenshot_path text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_id uuid;
begin
  if not exists (select 1 from public.ds_booster_profiles where user_id = auth.uid() and status in ('pending','approved')) then
    raise exception 'apply_first'; end if;
  if p_screenshot_path is null or length(p_screenshot_path) < 5 then raise exception 'screenshot_required'; end if;
  insert into public.ds_booster_accounts(booster_id, game_slug, ingame_name, region, screenshot_path)
  values (auth.uid(), p_game, trim(p_ingame_name), p_region, p_screenshot_path)
  on conflict (booster_id, game_slug) do update
     set ingame_name = excluded.ingame_name, region = excluded.region, screenshot_path = excluded.screenshot_path, status = 'pending',
         reviewed_by = null, reviewed_at = null
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.admin_review_booster(p_user uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.ds_is_admin() then raise exception 'forbidden'; end if;
  if p_status not in ('approved','rejected','suspended') then raise exception 'bad_status'; end if;
  update public.ds_booster_profiles set status = p_status, reviewed_by = auth.uid(), reviewed_at = now() where user_id = p_user;
  if not found then raise exception 'not_found'; end if;
end $$;

create or replace function public.admin_review_booster_account(p_account uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.ds_is_admin() then raise exception 'forbidden'; end if;
  if p_status not in ('approved','rejected') then raise exception 'bad_status'; end if;
  update public.ds_booster_accounts set status = p_status, reviewed_by = auth.uid(), reviewed_at = now() where id = p_account;
  if not found then raise exception 'not_found'; end if;
end $$;

-- =====================================================================
-- C) TICKETS + GROUP CHAT   (Customer + Seller/Booster + Admin)
-- =====================================================================
create table if not exists public.ds_tickets (
  id          uuid primary key default gen_random_uuid(),
  kind        text not null default 'support' check (kind in ('support','manual_order','boost')),
  title       text not null,
  customer_id uuid not null references auth.users(id) on delete cascade,
  provider_id uuid references auth.users(id) on delete set null,     -- seller or booster
  status      text not null default 'open' check (status in ('open','closed')),
  created_at  timestamptz not null default now(),
  closed_at   timestamptz
);
create index if not exists ds_tickets_customer_idx on public.ds_tickets (customer_id, created_at desc);
create index if not exists ds_tickets_provider_idx on public.ds_tickets (provider_id, created_at desc);
create table if not exists public.ds_ticket_messages (
  id         bigint generated always as identity primary key,
  ticket_id  uuid not null references public.ds_tickets(id) on delete cascade,
  sender_id  uuid references auth.users(id) on delete set null,       -- null = system message
  body       text not null check (length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists ds_ticket_messages_idx on public.ds_ticket_messages (ticket_id, id);
alter table public.ds_tickets enable row level security;
alter table public.ds_ticket_messages enable row level security;

create or replace function public.ds_ticket_member(p_ticket uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.ds_is_admin() or exists (select 1 from public.ds_tickets t
          where t.id = p_ticket and auth.uid() in (t.customer_id, t.provider_id)) $$;
grant execute on function public.ds_ticket_member(uuid) to authenticated;

drop policy if exists tk_read on public.ds_tickets;
create policy tk_read on public.ds_tickets for select to authenticated using (public.ds_ticket_member(id));
drop policy if exists tk_insert on public.ds_tickets;
create policy tk_insert on public.ds_tickets for insert to authenticated
  with check (customer_id = auth.uid() and kind = 'support' and provider_id is null);
drop policy if exists tm_read on public.ds_ticket_messages;
create policy tm_read on public.ds_ticket_messages for select to authenticated using (public.ds_ticket_member(ticket_id));
drop policy if exists tm_insert on public.ds_ticket_messages;
create policy tm_insert on public.ds_ticket_messages for insert to authenticated
  with check (sender_id = auth.uid() and public.ds_ticket_member(ticket_id)
              and exists (select 1 from public.ds_tickets t where t.id = ticket_id and t.status = 'open'));

create or replace function public.close_ticket(p_ticket uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.ds_ticket_member(p_ticket) then raise exception 'forbidden'; end if;
  update public.ds_tickets set status = 'closed', closed_at = now() where id = p_ticket and status = 'open';
end $$;

-- Realtime on messages only (free tier: keep the publication small)
do $$ begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables where pubname = 'supabase_realtime' and tablename = 'ds_ticket_messages') then
    alter publication supabase_realtime add table public.ds_ticket_messages;
  end if;
exception when others then raise notice 'Realtime publication skipped: %', sqlerrm; end $$;

-- =====================================================================
-- D) MANUAL ORDERS + MANUAL PAYMENTS (admin confirms) + LEDGER
-- =====================================================================
create table if not exists public.manual_orders (
  id           uuid primary key default gen_random_uuid(),
  service_id   uuid references public.manual_services(id) on delete set null,
  customer_id  uuid not null references auth.users(id),
  provider_id  uuid not null references auth.users(id),
  ticket_id    uuid references public.ds_tickets(id),
  title        text not null,                       -- snapshot at order time
  game_slug    text,
  price_egp    numeric(12,2) not null check (price_egp > 0),
  commission_percent numeric(5,2) not null default 10,
  status       text not null default 'awaiting_payment'
               check (status in ('awaiting_payment','paid','in_progress','delivered','completed','cancelled','disputed')),
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  completed_at timestamptz,
  check (customer_id <> provider_id)
);
create index if not exists manual_orders_customer_idx on public.manual_orders (customer_id, created_at desc);
create index if not exists manual_orders_provider_idx on public.manual_orders (provider_id, created_at desc);
alter table public.manual_orders enable row level security;
drop policy if exists mo_read on public.manual_orders;
create policy mo_read on public.manual_orders for select to authenticated
  using (auth.uid() in (customer_id, provider_id) or public.ds_is_admin());

create table if not exists public.manual_payments (
  id          uuid primary key default gen_random_uuid(),
  order_id    uuid not null references public.manual_orders(id) on delete cascade,
  customer_id uuid not null references auth.users(id),
  amount_egp  numeric(12,2) not null check (amount_egp > 0),
  method      text not null check (method in ('vodafone_cash','instapay','binance','bank','other')),
  reference   text check (length(reference) <= 200),
  status      text not null default 'pending' check (status in ('pending','confirmed','rejected')),
  confirmed_by uuid references auth.users(id),
  confirmed_at timestamptz,
  created_at  timestamptz not null default now()
);
create index if not exists manual_payments_order_idx on public.manual_payments (order_id);
alter table public.manual_payments enable row level security;
drop policy if exists mp_read on public.manual_payments;
create policy mp_read on public.manual_payments for select to authenticated
  using (customer_id = auth.uid() or public.ds_is_admin()
         or exists (select 1 from public.manual_orders o where o.id = order_id and o.provider_id = auth.uid()));

-- Append-only, hash-chained ledger. amount_egp > 0 = platform owes the seller; < 0 = reduces what is owed.
create table if not exists public.ds_seller_ledger (
  id          bigint generated always as identity primary key,
  seller_id   uuid not null references auth.users(id),
  ticket_id   uuid references public.ds_tickets(id),
  order_id    uuid references public.manual_orders(id),
  kind        text not null check (kind in ('sale','commission','adjustment','payout')),
  amount_egp  numeric(12,2) not null check (amount_egp <> 0),
  note        text check (length(note) <= 500),
  created_by  uuid references auth.users(id),
  created_at  timestamptz not null default clock_timestamp(),     -- exact date/hour/minute/second
  prev_hash   text,
  row_hash    text not null
);
create index if not exists ds_ledger_seller_idx on public.ds_seller_ledger (seller_id, id);
create unique index if not exists ds_ledger_once_idx on public.ds_seller_ledger (order_id, kind) where kind in ('sale','commission');
alter table public.ds_seller_ledger enable row level security;
drop policy if exists led_read on public.ds_seller_ledger;
create policy led_read on public.ds_seller_ledger for select to authenticated using (seller_id = auth.uid() or public.ds_is_admin());

create or replace function public.ds_ledger_before_insert() returns trigger
language plpgsql set search_path = public as $$
declare v_prev text;
begin
  perform pg_advisory_xact_lock(hashtextextended(new.seller_id::text, 0));
  select row_hash into v_prev from public.ds_seller_ledger where seller_id = new.seller_id order by id desc limit 1;
  new.prev_hash := v_prev;
  new.row_hash := encode(sha256(convert_to(
      coalesce(v_prev,'') || '|' || new.seller_id::text || '|' || coalesce(new.ticket_id::text,'') || '|' ||
      coalesce(new.order_id::text,'') || '|' || new.kind || '|' || new.amount_egp::text || '|' ||
      coalesce(new.note,'') || '|' || new.created_at::text, 'UTF8')), 'hex');
  return new;
end $$;
drop trigger if exists ds_ledger_bi on public.ds_seller_ledger;
create trigger ds_ledger_bi before insert on public.ds_seller_ledger for each row execute function public.ds_ledger_before_insert();

create or replace function public.ds_ledger_immutable() returns trigger
language plpgsql as $$ begin raise exception 'ledger_is_append_only (add a compensating adjustment instead)'; end $$;
drop trigger if exists ds_ledger_nomod on public.ds_seller_ledger;
create trigger ds_ledger_nomod before update or delete on public.ds_seller_ledger for each row execute function public.ds_ledger_immutable();
drop trigger if exists ds_ledger_notrunc on public.ds_seller_ledger;
create trigger ds_ledger_notrunc before truncate on public.ds_seller_ledger for each statement execute function public.ds_ledger_immutable();

-- ---- seller-facing: what am I owed? -----------------------------------
create or replace function public.get_my_owed_balance() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'owed_egp',        coalesce(sum(amount_egp), 0),
    'total_sales_egp', coalesce(sum(amount_egp) filter (where kind = 'sale'), 0),
    'commission_egp',  coalesce(-sum(amount_egp) filter (where kind = 'commission'), 0),
    'paid_out_egp',    coalesce(-sum(amount_egp) filter (where kind = 'payout'), 0),
    'last_payout_at',  max(created_at) filter (where kind = 'payout'))
  from public.ds_seller_ledger where seller_id = auth.uid() $$;

create or replace function public.get_my_ledger(p_limit int default 100) returns setof public.ds_seller_ledger
language sql stable security definer set search_path = public as $$
  select * from public.ds_seller_ledger where seller_id = auth.uid() order by id desc limit least(greatest(p_limit,1), 500) $$;

-- ---- admin: weekly payout sheet ---------------------------------------
create or replace function public.admin_owed_balances() returns table (seller_id uuid, store_name text, owed_egp numeric, last_payout_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.ds_is_admin() then raise exception 'forbidden'; end if;
  return query
    select l.seller_id, coalesce(to_jsonb(sp)->>'store_name', p.display_name, p.username, l.seller_id::text),
           sum(l.amount_egp), max(l.created_at) filter (where l.kind = 'payout')
      from public.ds_seller_ledger l
      left join public.profiles p on p.id = l.seller_id
      left join public.seller_profiles sp on sp.user_id = l.seller_id
     group by l.seller_id, to_jsonb(sp)->>'store_name', p.display_name, p.username
     order by sum(l.amount_egp) desc;
end $$;

create or replace function public.admin_record_payout(p_seller uuid, p_amount numeric, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare v_owed numeric;
begin
  if not public.ds_is_admin() then raise exception 'forbidden'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'bad_amount'; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_seller::text, 1));
  select coalesce(sum(amount_egp),0) into v_owed from public.ds_seller_ledger where seller_id = p_seller;
  if p_amount > v_owed then raise exception 'insufficient_balance'; end if;
  insert into public.ds_seller_ledger(seller_id, kind, amount_egp, note, created_by) values (p_seller, 'payout', -p_amount, p_note, auth.uid());
end $$;

create or replace function public.admin_adjust_balance(p_seller uuid, p_amount numeric, p_note text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.ds_is_admin() then raise exception 'forbidden'; end if;
  if p_amount is null or p_amount = 0 then raise exception 'bad_amount'; end if;
  if p_note is null or length(trim(p_note)) < 3 then raise exception 'note_required'; end if;
  insert into public.ds_seller_ledger(seller_id, kind, amount_egp, note, created_by) values (p_seller, 'adjustment', p_amount, p_note, auth.uid());
end $$;

-- ---- ordering a manual / boost service ---------------------------------
create or replace function public.order_manual_service(p_service uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare s public.manual_services%rowtype; v_ticket uuid; v_order uuid; v_comm numeric;
begin
  if auth.uid() is null then raise exception 'auth_required'; end if;
  select * into s from public.manual_services where id = p_service and active;
  if not found then raise exception 'not_found'; end if;
  if s.lister_id = auth.uid() then raise exception 'own_service'; end if;
  if not (public.ds_is_seller(s.lister_id) or public.ds_is_booster(s.lister_id)) then raise exception 'provider_not_active'; end if;
  select coalesce((value #>> '{}')::numeric, 10) into v_comm from public.ds_settings where key = 'commission_percent';
  insert into public.ds_tickets(kind, title, customer_id, provider_id)
    values (case when s.category = 'boost' then 'boost' else 'manual_order' end, s.title, auth.uid(), s.lister_id) returning id into v_ticket;
  insert into public.manual_orders(service_id, customer_id, provider_id, ticket_id, title, game_slug, price_egp, commission_percent)
    values (s.id, auth.uid(), s.lister_id, v_ticket, s.title, s.game_slug, s.price_egp, coalesce(v_comm,10)) returning id into v_order;
  insert into public.ds_ticket_messages(ticket_id, sender_id, body)
    values (v_ticket, null, 'Order opened: ' || s.title || ' — ' || s.price_egp || ' EGP. Customer: send your payment to the admin and submit the reference. / تم فتح الطلب. ادفع للأدمن ثم أرسل رقم العملية.');
  return v_order;
end $$;

create or replace function public.submit_manual_payment(p_order uuid, p_method text, p_reference text) returns uuid
language plpgsql security definer set search_path = public as $$
declare o public.manual_orders%rowtype; v_id uuid;
begin
  select * into o from public.manual_orders where id = p_order and customer_id = auth.uid();
  if not found then raise exception 'not_found'; end if;
  if o.status <> 'awaiting_payment' then raise exception 'bad_state'; end if;
  insert into public.manual_payments(order_id, customer_id, amount_egp, method, reference)
    values (o.id, auth.uid(), o.price_egp, p_method, left(p_reference, 200)) returning id into v_id;
  insert into public.ds_ticket_messages(ticket_id, sender_id, body) values (o.ticket_id, null, 'Payment submitted (' || p_method || ') — waiting for admin confirmation. / تم إرسال الدفع بانتظار تأكيد الأدمن.');
  return v_id;
end $$;

create or replace function public.admin_review_payment(p_payment uuid, p_confirm boolean) returns void
language plpgsql security definer set search_path = public as $$
declare pm public.manual_payments%rowtype; o public.manual_orders%rowtype;
begin
  if not public.ds_is_admin() then raise exception 'forbidden'; end if;
  select * into pm from public.manual_payments where id = p_payment for update;
  if not found or pm.status <> 'pending' then raise exception 'bad_state'; end if;
  select * into o from public.manual_orders where id = pm.order_id for update;
  update public.manual_payments set status = case when p_confirm then 'confirmed' else 'rejected' end,
         confirmed_by = auth.uid(), confirmed_at = now() where id = pm.id;
  if p_confirm then
    update public.manual_orders set status = 'paid', updated_at = now() where id = o.id and status = 'awaiting_payment';
    insert into public.ds_ticket_messages(ticket_id, sender_id, body) values (o.ticket_id, null, 'Payment confirmed by admin — seller/booster may start. / تم تأكيد الدفع، يمكن البدء.');
  else
    insert into public.ds_ticket_messages(ticket_id, sender_id, body) values (o.ticket_id, null, 'Payment rejected by admin — please resubmit. / تم رفض الدفع، أعد الإرسال.');
  end if;
end $$;

-- status machine:  paid -> in_progress -> delivered (provider)  -> completed (customer or admin)
create or replace function public.set_manual_order_status(p_order uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare o public.manual_orders%rowtype; v_admin boolean := public.ds_is_admin(); v_gross numeric; v_comm numeric; v_ok boolean := false;
begin
  select * into o from public.manual_orders where id = p_order for update;
  if not found then raise exception 'not_found'; end if;
  if auth.uid() = o.provider_id and ((o.status='paid' and p_status='in_progress') or (o.status='in_progress' and p_status='delivered')) then v_ok := true; end if;
  if auth.uid() = o.customer_id and o.status = 'delivered' and p_status in ('completed','disputed') then v_ok := true; end if;
  if auth.uid() in (o.customer_id, o.provider_id) and o.status = 'awaiting_payment' and p_status = 'cancelled' then v_ok := true; end if;
  if v_admin then v_ok := true; end if;
  if not v_ok then raise exception 'forbidden'; end if;

  update public.manual_orders set status = p_status, updated_at = now(),
         completed_at = case when p_status = 'completed' then now() else completed_at end where id = o.id;

  if p_status = 'completed' and o.status <> 'completed' then
    -- credit the seller's owed balance (no hold): sale at gross, commission as a negative line
    v_gross := o.price_egp; v_comm := round(o.price_egp * o.commission_percent / 100, 2);
    insert into public.ds_seller_ledger(seller_id, ticket_id, order_id, kind, amount_egp, note, created_by)
      values (o.provider_id, o.ticket_id, o.id, 'sale', v_gross, o.title, auth.uid());
    if v_comm > 0 then
      insert into public.ds_seller_ledger(seller_id, ticket_id, order_id, kind, amount_egp, note, created_by)
        values (o.provider_id, o.ticket_id, o.id, 'commission', -v_comm, o.commission_percent || '% platform commission', auth.uid());
    end if;
  end if;
  insert into public.ds_ticket_messages(ticket_id, sender_id, body) values (o.ticket_id, null, 'Status: ' || p_status);
  if p_status in ('completed','cancelled') then
    update public.ds_tickets set status = 'closed', closed_at = now() where id = o.ticket_id;
  end if;
end $$;

-- ---- grants: everything is RPC / RLS driven ---------------------------
revoke all on public.ds_site_visits, public.ds_metrics_cache, public.ds_seller_ledger, public.manual_payments from anon, authenticated;
grant select on public.ds_seller_ledger, public.manual_payments to authenticated;
grant select on public.ds_games to anon, authenticated;
grant select, insert, update, delete on public.manual_services to authenticated;
grant select on public.manual_services to anon;
grant select on public.ds_tickets, public.ds_booster_profiles, public.ds_booster_accounts, public.manual_orders to authenticated;
grant insert on public.ds_tickets to authenticated;
grant select, insert on public.ds_ticket_messages to authenticated;
grant usage on all sequences in schema public to authenticated;
grant execute on function
  public.apply_booster(boolean,text), public.add_booster_account(text,text,text,text), public.admin_review_booster(uuid,text),
  public.admin_review_booster_account(uuid,text), public.close_ticket(uuid), public.get_my_owed_balance(), public.get_my_ledger(int),
  public.admin_owed_balances(), public.admin_record_payout(uuid,numeric,text), public.admin_adjust_balance(uuid,numeric,text),
  public.order_manual_service(uuid), public.submit_manual_payment(uuid,text,text), public.admin_review_payment(uuid,boolean),
  public.set_manual_order_status(uuid,text) to authenticated;

-- ---- private storage for booster verification photos / screenshots -----
do $$ begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets (id, name, public) values ('booster-docs', 'booster-docs', false) on conflict (id) do nothing;
    drop policy if exists ds_booster_docs_insert on storage.objects;
    create policy ds_booster_docs_insert on storage.objects for insert to authenticated
      with check (bucket_id = 'booster-docs' and (storage.foldername(name))[1] = auth.uid()::text);
    drop policy if exists ds_booster_docs_read on storage.objects;
    create policy ds_booster_docs_read on storage.objects for select to authenticated
      using (bucket_id = 'booster-docs' and ((storage.foldername(name))[1] = auth.uid()::text or public.ds_is_admin()));
  end if;
exception when others then raise notice 'Storage bucket/policies skipped: %', sqlerrm; end $$;
