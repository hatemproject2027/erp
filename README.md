# Hatem ERP

Work in progress; not ready for production accounting.

## Implemented

- Supabase SQL schema, project RLS, fixed role authorization, transactional journal save/post/unpost/soft-delete, fiscal locks and audit records.
- Five projects and shared/specialized chart of accounts.
- Exact monetary validation and unit tests.
- PostgreSQL database tests using PGlite with emulated Supabase identity.

See [database instructions](supabase/README.md), [migration](supabase/migrations/202612210001_core.sql) and [seed](supabase/seed.sql).

## Run

Node.js and npm are installed. In a new terminal:

```
npm install
npm test
node supabase/tests/database.mjs
```

Last database run: 10 checks passed. Initial unit run: 5 checks passed.

## Remaining

React interface, real Supabase Auth integration, configurable role administration, financial statements, consolidation and eliminations, chat writes, Storage policies, backups, desktop delivery and offline synchronization. Docker Desktop installation was attempted but has not been verified. Tests against real Supabase and concurrent database sessions remain required.

## Web application
React RTL interface implemented: Supabase email login, project selection, journal draft creation/posting and trial balance. Build verified with npm run build --workspace apps/web. Start with npm run dev. Configure apps/web/.env.local from .env.example. No live connection was tested. This remains a partial implementation; full reports, administration and offline support are pending.

Authentication route: /login. Anonymous sessions redirect there; signed-in sessions redirect to /. Production hosting must rewrite SPA routes (including /login) to index.html.
