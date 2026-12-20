# Database files

Apply migrations in filename order to a fresh Supabase project, then apply seed.sql. Use Supabase CLI migrations or the SQL editor as database owner. Never place service-role credentials in a client.

Create users through Supabase Auth. Bootstrap headquarters finance membership using trusted SQL only:

```sql
insert into public.headquarters_users(user_id,role) values ('AUTH-USER-UUID','finance');
```

Assign project access through user_project_roles using a trusted administrator. No anonymous or passwordless owner access is implemented.

Run local tests from the repository root:

```
npm test
node supabase/tests/database.mjs
```

The database test uses PGlite PostgreSQL with an emulated auth.uid() and auth.users table. It does not replace tests against actual Supabase Auth, Storage, Realtime or concurrent database sessions.

Scope: core journals, database project isolation, posted-only balances, fiscal locks, audit records and initial chart. Deletions are tombstones and retain journal numbers. Draft saves use optimistic versions. Role permissions are currently descriptive defaults; authorization is enforced by fixed role checks in RPC functions. Custom permission administration, account editing RPCs, attachment upload/storage policies, chat writes, full financial reporting, intercompany eliminations and backup/restore remain to implement. The database is not a complete production ERP.
