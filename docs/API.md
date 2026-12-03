# API Documentation (`docs/API.md`)

This document outlines the REST and Realtime API endpoints and services for Dollar Store backend integration (Supabase & Ticket system).

## Base URL
- Configured via `site/config.js` (`supabaseUrl` and `supabaseAnonKey`).

## 1. Authentication & Users
- **POST `/auth/v1/signup`** - Register new customer/seller account.
- **POST `/auth/v1/token?grant_type=password`** - User login (username or email).
- **POST `/auth/v1/logout`** - End active session.

## 2. Tickets API
- **GET `/rest/v1/tickets`** - Fetch tickets (filtered by customer_id or agent_id via RLS).
- **POST `/rest/v1/tickets`** - Create new support ticket.
- **PATCH `/rest/v1/tickets?id=eq.{id}`** - Update ticket status, priority, or rating.

## 3. Ticket Messages API
- **GET `/rest/v1/ticket_messages?ticket_id=eq.{id}`** - Fetch messages for a ticket.
- **POST `/rest/v1/ticket_messages`** - Send a new chat message in a ticket.

## 4. Notifications API
- **GET `/rest/v1/notifications`** - Fetch user notifications.
- **PATCH `/rest/v1/notifications?id=eq.{id}`** - Mark notification as read.
