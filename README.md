# Haten ERP System — active implementation

React + TypeScript + Vite, Supabase PostgreSQL/Auth/Storage, Cloudflare Workers static assets. This is the active stack. Python/Streamlit/SQLite files are reference-only and are not used for the app or Cloudflare deployment.

Run npm install then npm run dev. Build with npm run build. Cloudflare uses wrangler.jsonc.

Business requirements: accountant/CFO is system administrator; each project manager belongs to one project, can create and post but cannot edit saved entries or unpost; owner sees all projects read-only except chat. These are target rules; the existing role RPCs still require the upcoming RBAC migration before they match the new model completely.

Apply migrations in filename order to Supabase. Latest addition: 005 project chat, server-derived sender name/role and RLS project isolation. No cloud migrations are executed automatically by this repository.

Remaining: adapt RBAC RPCs to the three business levels, inventory/WAC, project-specific KPIs, attachments/Storage, full reports/exports and administration. Existing Python features are not automatically available in React.
