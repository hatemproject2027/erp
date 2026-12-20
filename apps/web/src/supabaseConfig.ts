// Public browser configuration. This publishable key grants no administrative access.
// PostgreSQL RLS and authenticated user grants remain the authorization boundary.
export const publicSupabaseDefaults = {
  url: 'https://lperygkntrhmkbtryhsk.supabase.co',
  publishableKey: 'sb_publishable_q4GjT9zf3TV6t-lU0d5dpg_WdhTeEc8',
};
export function resolveSupabaseConfig(env: Record<string,string|undefined>) {
  return {
    url: env.VITE_SUPABASE_URL?.trim() || publicSupabaseDefaults.url,
    key: env.VITE_SUPABASE_ANON_KEY?.trim() || publicSupabaseDefaults.publishableKey,
  };
}
