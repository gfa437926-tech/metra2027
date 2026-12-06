/**
 * Public runtime configuration. Values are injected by the local development
 * environment or an explicitly approved deployment host.
 * Never place a Supabase service_role key in this file or browser configuration.
 */
declare global {
  interface Window {
    __METRA_CONFIG__?: {
      apiBaseUrl?: string;
      supabaseUrl?: string;
      supabaseAnonKey?: string;
    };
  }
}

const runtime = typeof window === 'undefined' ? undefined : window.__METRA_CONFIG__;

export const metraConfig = {
  apiBaseUrl: (runtime?.apiBaseUrl ?? '').trim().replace(/\/$/, ''),
  supabaseUrl: (runtime?.supabaseUrl ?? '').trim().replace(/\/$/, ''),
  supabaseAnonKey: runtime?.supabaseAnonKey?.trim() ?? ''
} as const;

/**
 * HTTPS is required for non-local hosts. Plain HTTP is allowed only for
 * explicit loopback hosts so local Supabase/API development works without
 * opening an insecure network origin.
 */
export function isAllowedServiceUrl(value: string): boolean {
  if (!value) return false;

  try {
    const url = new URL(value);
    if (url.username || url.password || url.search || url.hash) return false;
    if (url.protocol === 'https:') return true;

    const host = url.hostname.toLowerCase();
    const isLoopback = host === 'localhost' ||
      host === '127.0.0.1' ||
      host === '::1' ||
      host === '[::1]';

    return url.protocol === 'http:' && isLoopback;
  } catch {
    return false;
  }
}

export function isApiConfigured(): boolean {
  return isAllowedServiceUrl(metraConfig.apiBaseUrl);
}

export function isSupabaseConfigured(): boolean {
  return isAllowedServiceUrl(metraConfig.supabaseUrl) && Boolean(metraConfig.supabaseAnonKey);
}
