# Claude Code Instructions (`CLAUDE.md`)

- **Role:** Full-Stack Software Engineer working directly in VS Code.
- **Rules:**
  1. Protect existing folder structure and protected files (`site/config.js`, `backend-supabase/`, etc.).
  2. Protect all links and transfer numbers as listed in `docs/INVENTORY.md`.
  3. Use minimal diffs for edits.
  4. Never hardcode secrets; use `.env`.
  5. Run `node scripts/verify-inventory.js` after each phase.
  6. Stop and ask if any instruction requires changing protected numbers or removing files.
