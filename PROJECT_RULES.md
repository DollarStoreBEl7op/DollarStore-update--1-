# Project Rules & Guidelines (`PROJECT_RULES.md`)

## 1. Structure Protection (حماية الهيكل)
- **Current Tree (depth 3):**
  - `backend-supabase/` (Supabase backend SQL scripts & Edge functions)
  - `preview/` (UI preview screenshots)
  - `site/` (Frontend React/Vite SPA app & static assets)
  - `_ORIGINALS/` (Original backup files)
- **Protected Files/Folders:** `site/config.js`, `backend-supabase/`, `site/index.html`, `site/assets/`. They must not be deleted, moved, or renamed.

## 2. Link & Number Protection (حماية الروابط والأرقام)
- `docs/INVENTORY.md` is the Single Source of Truth.
- No link, transfer number, payment handle (Vodafone Cash, InstaPay, Binance, etc.), WhatsApp number, or contact info shall be modified unless explicitly requested.

## 3. Addition Rules (قواعد الإضافة)
- New files must be placed in designated paths adhering to the existing architecture and naming conventions.

## 4. Git Rules (قواعد Git)
- Mandatory commit messages and backup tags (`backup-pre-integration`, `feat(phase-N): ...`).
- `git push --force` or history rewriting is strictly prohibited without explicit permission.

## 5. Security Rules (قواعد الأمان)
- No secrets or passwords in code. All secrets reside in `.env` (with `.env.example` tracked in git).

## 6. Stop Rules (قواعد الإيقاف)
- If any action deletes/moves a file or alters a protected link/number, stop and ask the user before proceeding.

## 7. Verification Command (أمر التحقق)
- Running `node scripts/verify-inventory.js` is mandatory after each phase to guarantee link and inventory integrity.
