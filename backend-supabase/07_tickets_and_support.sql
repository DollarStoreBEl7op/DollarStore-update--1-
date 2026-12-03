/**
 * backend-supabase/07_tickets_and_support.sql (Part 1)
 * Additive schema for support tickets, categories, messages, attachments, notifications, audit logs.
 */

create table if not exists public.ticket_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null unique,
  description text,
  created_at timestamptz not null default now()
);

insert into public.ticket_categories (name, description) values
  ('Payments & Deposits', 'Issues regarding Vodafone Cash, InstaPay, Binance, or wallet deposits'),
  ('Order Delivery', 'Inquiries or delays regarding game keys, gift cards, or accounts'),
  ('Account & Login', 'Password reset, username login, or profile updates'),
  ('Seller Support', 'Assistance for verified vendors and listing management'),
  ('Other', 'General inquiries and feedback')
on conflict (name) do nothing;

create table if not exists public.tickets (
  id uuid primary key default gen_random_uuid(),
  ticket_number serial unique,
  customer_id uuid not null references auth.users(id) on delete cascade,
  assigned_agent_id uuid references auth.users(id) on delete set null,
  category_id uuid references public.ticket_categories(id) on delete set null,
  subject text not null check (length(subject) >= 3 and length(subject) <= 200),
  status text not null default 'open' check (status in ('open', 'in_progress', 'waiting_customer', 'resolved', 'closed')),
  priority text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  rating smallint check (rating >= 1 and rating <= 5),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_tickets_customer on public.tickets(customer_id);
create index if not exists idx_tickets_agent on public.tickets(assigned_agent_id);
create index if not exists idx_tickets_status on public.tickets(status);


create table if not exists public.ticket_messages (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.tickets(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  message text not null check (length(message) >= 1 and length(message) <= 5000),
  is_internal boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_ticket_messages_ticket on public.ticket_messages(ticket_id);

create table if not exists public.ticket_attachments (
  id uuid primary key default gen_random_uuid(),
  ticket_id uuid not null references public.tickets(id) on delete cascade,
  message_id uuid references public.ticket_messages(id) on delete cascade,
  file_name text not null,
  file_url text not null,
  file_size integer,
  created_at timestamptz not null default now()
);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  body text not null,
  link text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create index if not exists idx_notifications_user on public.notifications(user_id, is_read);

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id) on delete set null,
  action text not null,
  details jsonb,
  ip_address text,
  created_at timestamptz not null default now()
);

create index if not exists idx_audit_logs_actor on public.audit_logs(actor_id);
