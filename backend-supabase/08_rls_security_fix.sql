/**
 * =====================================================================
 * DOLLAR STORE — 08_rls_security_fix.sql
 * Enables RLS on tables flagged by Supabase Security Advisor and adds
 * appropriate policies for Admins, Vendors/Sellers, and Customers.
 * =====================================================================
 */

-- 1. legacy_orders
alter table if exists public.legacy_orders enable row level security;
drop policy if exists legacy_orders_all_admin on public.legacy_orders;
create policy legacy_orders_all_admin on public.legacy_orders
  for all to authenticated
  using (public.ds_is_admin())
  with check (public.ds_is_admin());

drop policy if exists legacy_orders_select_owner on public.legacy_orders;
create policy legacy_orders_select_owner on public.legacy_orders
  for select to authenticated
  using (auth.uid() = customer_id or public.ds_is_admin());


-- 2. vendors
alter table if exists public.vendors enable row level security;
drop policy if exists vendors_read_all on public.vendors;
create policy vendors_read_all on public.vendors
  for select to anon, authenticated
  using (true);

drop policy if exists vendors_modify_admin on public.vendors;
create policy vendors_modify_admin on public.vendors
  for all to authenticated
  using (public.ds_is_admin())
  with check (public.ds_is_admin());

drop policy if exists vendors_update_self on public.vendors;
create policy vendors_update_self on public.vendors
  for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);


-- 3. trade_tickets
alter table if exists public.trade_tickets enable row level security;
drop policy if exists trade_tickets_select_member on public.trade_tickets;
create policy trade_tickets_select_member on public.trade_tickets
  for select to authenticated
  using (auth.uid() in (customer_id, provider_id) or public.ds_is_admin());

drop policy if exists trade_tickets_insert_customer on public.trade_tickets;
create policy trade_tickets_insert_customer on public.trade_tickets
  for insert to authenticated
  with check (auth.uid() = customer_id);

drop policy if exists trade_tickets_update_member on public.trade_tickets;
create policy trade_tickets_update_member on public.trade_tickets
  for update to authenticated
  using (auth.uid() in (customer_id, provider_id) or public.ds_is_admin());


-- 4. legacy_products
alter table if exists public.legacy_products enable row level security;
drop policy if exists legacy_products_read_all on public.legacy_products;
create policy legacy_products_read_all on public.legacy_products
  for select to anon, authenticated
  using (true);

drop policy if exists legacy_products_modify_seller on public.legacy_products;
create policy legacy_products_modify_seller on public.legacy_products
  for all to authenticated
  using (auth.uid() = seller_id or public.ds_is_admin())
  with check (auth.uid() = seller_id or public.ds_is_admin());


-- 5. ticket_messages
alter table if exists public.ticket_messages enable row level security;
drop policy if exists ticket_messages_select on public.ticket_messages;
create policy ticket_messages_select on public.ticket_messages
  for select to authenticated
  using (
    exists (
      select 1 from public.tickets t 
      where t.id = ticket_messages.ticket_id 
        and (t.customer_id = auth.uid() or t.assigned_agent_id = auth.uid() or public.ds_is_admin())
    )
    or sender_id = auth.uid()
    or public.ds_is_admin()
  );

drop policy if exists ticket_messages_insert on public.ticket_messages;
create policy ticket_messages_insert on public.ticket_messages
  for insert to authenticated
  with check (
    sender_id = auth.uid()
    and (
      exists (
        select 1 from public.tickets t 
        where t.id = ticket_messages.ticket_id 
          and (t.customer_id = auth.uid() or t.assigned_agent_id = auth.uid() or public.ds_is_admin())
      )
      or public.ds_is_admin()
    )
  );

-- Grant appropriate permissions to roles
grant select on public.legacy_orders, public.vendors, public.trade_tickets, public.legacy_products, public.ticket_messages to anon, authenticated;
grant insert, update on public.legacy_orders, public.vendors, public.trade_tickets, public.legacy_products, public.ticket_messages to authenticated;
