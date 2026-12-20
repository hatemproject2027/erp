import {describe,it,expect} from 'vitest';
import {resolveSupabaseConfig,publicSupabaseDefaults} from './supabaseConfig';
describe('cloud build Supabase configuration',()=>{
 it('connects to the configured public project without build variables',()=>{expect(resolveSupabaseConfig({})).toEqual({url:publicSupabaseDefaults.url,key:publicSupabaseDefaults.publishableKey})});
 it('supports deployment overrides',()=>{expect(resolveSupabaseConfig({VITE_SUPABASE_URL:' https://example.supabase.co ',VITE_SUPABASE_ANON_KEY:' custom-public-key '})).toEqual({url:'https://example.supabase.co',key:'custom-public-key'})});
 it('uses defaults for empty variables',()=>{expect(resolveSupabaseConfig({VITE_SUPABASE_URL:' ',VITE_SUPABASE_ANON_KEY:''}).url).toBe(publicSupabaseDefaults.url)});
});
