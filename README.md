# DollarStore-update

# Dollar Store - Marketplace & Support Tickets Integration

This repository contains the Dollar Store marketplace frontend and integrated backend services (Supabase & Discord-style support ticket system).

## Installation & Setup

1. Copy `.env.example` to `.env` and fill in your Supabase credentials.
2. Run database migrations from `backend-supabase/` (including `07_tickets_and_support.sql`).
3. Verify system integrity using the inventory script:
   ```bash
   python scripts/verify-inventory.py
   ```
4. Build and deploy as documented in `README-AR.md`.
