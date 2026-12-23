import { Capacitor } from '@capacitor/core';

export type AppTarget = 'hub' | 'client' | 'driver' | 'admin' | 'school';

export const APP_TARGET: AppTarget =
  typeof __MOBUSS_APP_TARGET__ !== 'undefined'
    ? __MOBUSS_APP_TARGET__
    : (() => {
        const raw = (import.meta.env.VITE_APP_TARGET as string | undefined)?.toLowerCase().trim();
        if (raw === 'client') return 'client';
        if (raw === 'driver') return 'driver';
        if (raw === 'admin') return 'admin';
        if (raw === 'school') return 'school';
        return 'hub';
      })();

export const APP_TARGET_TITLE: Record<AppTarget, string> = {
  hub: 'MôBus — Transporte Escolar Inteligente',
  client: 'MôBus Cliente — Encarregados & Parceiros',
  driver: 'MôBus Motorista — App Oficial',
  admin: 'MôBus Admin — Central de Operações',
  school: 'MôBus Portal Escolar',
};

function sanitizeApiBaseUrl(raw?: string): string {
  let candidate = (raw || '').trim();
  if (!candidate || candidate === 'MY_API_URL') return '';

  try {
    let parsed = new URL(candidate);
    // Unwrap copy-pasted Google redirect links (e.g. https://www.google.com/url?sa=E&q=https%3A%2F%2F...)
    if (
      (parsed.hostname === 'www.google.com' || parsed.hostname === 'google.com') &&
      parsed.pathname === '/url'
    ) {
      const unwrapped = parsed.searchParams.get('q') || parsed.searchParams.get('url');
      if (!unwrapped) return '';
      candidate = unwrapped.trim();
      parsed = new URL(candidate);
    }

    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') {
      return '';
    }
    return parsed.origin;
  } catch {
    return '';
  }
}

export const API_BASE_URL = sanitizeApiBaseUrl(
  import.meta.env.VITE_API_BASE_URL as string | undefined
);

const SAVED_API_BASE_URL_KEY = 'mobus_api_base_url';

export function getSavedApiBaseUrl(): string {
  try {
    return sanitizeApiBaseUrl(window.localStorage.getItem(SAVED_API_BASE_URL_KEY) || '');
  } catch {
    return '';
  }
}

export function setSavedApiBaseUrl(raw: string): string {
  const sanitized = sanitizeApiBaseUrl(raw);
  try {
    if (sanitized) {
      window.localStorage.setItem(SAVED_API_BASE_URL_KEY, sanitized);
    } else {
      window.localStorage.removeItem(SAVED_API_BASE_URL_KEY);
    }
  } catch {
    // ignore storage errors
  }
  return sanitized;
}

export function getActiveApiBaseUrl(): string {
  return API_BASE_URL || getSavedApiBaseUrl();
}

export function isNativeCapacitor(): boolean {
  try {
    return Capacitor.isNativePlatform();
  } catch {
    return false;
  }
}

export function getDevicePlatform(): 'ios' | 'android' | 'web' {
  try {
    const p = Capacitor.getPlatform();
    if (p === 'ios') return 'ios';
    if (p === 'android') return 'android';
    return 'web';
  } catch {
    return 'web';
  }
}

export function apiUrl(path: string): string {
  if (/^https?:\/\//i.test(path)) return path;
  const normalizedPath = path.startsWith('/') ? path : `/${path}`;
  // On web browsers (dev/shared preview/PWA), always use same-origin relative paths
  // to avoid cross-origin cookie/CORS failures. Native Capacitor apps use active API base URL.
  const activeBase = getActiveApiBaseUrl();
  if (isNativeCapacitor() && activeBase) {
    return `${activeBase}${normalizedPath}`;
  }
  return normalizedPath;
}

export function telemetryWsUrl(token: string): string {
  const activeBase = getActiveApiBaseUrl();
  if (isNativeCapacitor() && activeBase) {
    const url = new URL(activeBase);
    const wsProto = url.protocol === 'https:' ? 'wss:' : 'ws:';
    return `${wsProto}//${url.host}/ws/telemetry?token=${encodeURIComponent(token)}`;
  }
  const wsProto = window.location.protocol === 'https:' ? 'wss:' : 'ws:';
  return `${wsProto}//${window.location.host}/ws/telemetry?token=${encodeURIComponent(token)}`;
}
