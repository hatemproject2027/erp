# Cloudflare Pages deployment

Frontend only. Supabase remains the backend; SQL migrations are applied separately.

Build: npm run build --workspace apps/web
Output directory: apps/web/dist
Deploy: npx wrangler pages deploy apps/web/dist --project-name hatem-erp --branch main

Authenticate using npx wrangler login before deploying. Never add Cloudflare tokens to VITE_ variables.

Direct upload includes the public Supabase URL and publishable key from apps/web/.env.local at build time. Service-role and database credentials must never be included. For cloud builds, configure VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY as build environment variables.

After deployment, configure the resulting HTTPS URL in Supabase Authentication URL settings (Site URL and permitted redirect URLs). Verify /login, sign-in, project isolation and logout on the deployed URL. No production migrations are applied by the frontend deployment.

## Cloudflare Workers Builds (GitHub integration)

The repository root now contains wrangler.jsonc. Leave the root directory at the repository root and keep the deploy command npx wrangler deploy. Wrangler runs npm run build and uploads apps/web/dist; no automatic workspace detection is required. Worker name is erp; match this to the existing Worker name in Cloudflare if it differs. SPA routing is configured in assets.not_found_handling; Pages also supplies its default SPA fallback when no 404.html exists.

Set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY in Cloudflare build variables before rebuilding. These Vite values must be available at build time, not only as Worker runtime bindings. Local .env.local is intentionally excluded from GitHub. After deploy, add the resulting HTTPS domain to Supabase Auth URL configuration.

Public connection defaults now live in apps/web/src/supabaseConfig.ts so builds without VITE variables connect to the intended project. Only the publishable key is included; no service role or database password. Build variables can override these defaults. This fixes the deployed bundle that contained no Supabase URL.
