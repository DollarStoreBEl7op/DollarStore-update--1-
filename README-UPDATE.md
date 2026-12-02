# DOLLAR STORE — update (Nov 2026)

## Order of work
1. **Admin + seller fix (urgent)** — Supabase → SQL Editor:
   1. `backend-supabase/04_inspect_account.sql`  → read-only, shows exact columns/values for asdhossamhassan11@gmail.com
   2. `backend-supabase/05_admin_verified_seller.sql` → admin + email confirmed + verified/active seller (re-runnable)
   3. run 04 again to confirm: role = admin, seller_profiles.verified = true, status = active
2. Upload the **contents** of `site/` to the repo root (overwrites): changed files are
   `index.html`, `assets/AuthContext-DFEexI1f.js`, `assets/index-DXVlcFom.js`, new `ds-extras2.js`, `ds-extras2.css`.
   Originals of the two patched bundles are in `_ORIGINALS/`. Then Ctrl+Shift+R.
3. `backend-supabase/06_features.sql` (after 05) → metrics RPCs, tickets + chat, manual payments, ledger, manual orders, boosters.
   Real metrics appear on the homepage only after this is run; until then the board shows "—" (never fake numbers).
4. Log out / log in again so the app reloads your profile.

## Why you were asked to "verify"
The seller login and /seller/* guard require `profiles.role = 'seller'` AND `seller_profiles.verified = true` AND `seller_profiles.status = 'active'`.
Your admin account had role = admin, so it was treated as "not a seller". The frontend patch now lets an admin who has a verified
seller row enter the seller dashboard; the SQL creates/verifies that row. NOTE: the 24 seller RPCs live in your database and were not
visible to me — if one of them rejects role = admin, use a second normal seller account for seller testing.

## Not built yet (needs the app source, not just the compiled bundle)
The Manual Orders page, Boosting hub pages, group-ticket chat UI, owed-balance card and the admin payout sheet. Their backend is done
(06_features.sql: tables, RLS, RPCs, tamper-proof ledger) — the screens are the next step.

## Base path (blank page fix)
The app was built for the address `/Dollar-Store-/`. Your site is served at `/Dollar-Store/`, so the router matched nothing and the page stayed blank.
All paths in this package now use `/Dollar-Store/`. In Supabase -> Authentication -> URL Configuration use:
Site URL `https://dollarstorebel7op.github.io/Dollar-Store/` and Redirect URL `https://dollarstorebel7op.github.io/Dollar-Store/reset-password`.
Also make sure `site/config.js` has your full publishable key (not PASTE_FULL_PUBLISHABLE_KEY_HERE).
