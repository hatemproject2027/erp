# Cloudflare Pages deployment

Frontend only. Supabase remains the backend; SQL migrations are applied separately.

Build: npm run build --workspace apps/web
Output directory: apps/web/dist
Deploy: npx wrangler pages deploy apps/web/dist --project-name hatem-erp --branch main

Authenticate using npx wrangler login before deploying. Never add Cloudflare tokens to VITE_ variables.

Direct upload includes the public Supabase URL and publishable key from apps/web/.env.local at build time. Service-role and database credentials must never be included. For cloud builds, configure VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY as build environment variables.

After deployment, configure the resulting HTTPS URL in Supabase Authentication URL settings (Site URL and permitted redirect URLs). Verify /login, sign-in, project isolation and logout on the deployed URL. No production migrations are applied by the frontend deployment.
