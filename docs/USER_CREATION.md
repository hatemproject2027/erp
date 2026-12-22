# User creation setup

The old admin screen assigned ERP access to existing Auth users only. New user creation now invokes the admin-create-user Edge Function. It verifies the caller with Supabase Auth and database users permission before using the server-only service-role key. It creates confirmed Auth users administratively and assigns ERP membership through the acting administrator's JWT. Failed assignments trigger rollback deletion of the newly-created identity.

One-time deployment from repository root:

```
npx supabase login
npx supabase functions deploy admin-create-user --project-ref lperygkntrhmkbtryhsk
```

Alternatively create the Edge Function in the Supabase dashboard using supabase/functions/admin-create-user/index.ts. Standard SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY must be available only in the function environment. Never configure the service-role key as a VITE variable.

Apply migrations through 021 (and subsequent migrations in order) before using the screen. The local frontend build and 16 unit tests passed. The Edge Function has not been deployed or exercised against live Auth: Supabase CLI is not authenticated. Verify unauthorized/manager/owner callers are rejected, admin can create each role, duplicate emails fail, and project-role failures do not leave enabled unintended access.
