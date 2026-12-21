import { useSyncExternalStore } from "react";
import type { AdminUser } from "@/types";
import { TOKEN_PERSISTENCE } from "@/lib/constants";

/**
 * In-memory auth state. Tokens are NEVER written to localStorage or URLs.
 * VITE_TOKEN_PERSISTENCE=session optionally mirrors them to sessionStorage (cleared when the tab closes).
 */
export interface AuthState {
  accessToken: string | null;
  refreshToken: string | null;
  user: AdminUser | null;
}

const SESSION_KEY = "medoracle.admin.session";
const empty: AuthState = { accessToken: null, refreshToken: null, user: null };

function restore(): AuthState {
  if (TOKEN_PERSISTENCE !== "session") return empty;
  try {
    const raw = sessionStorage.getItem(SESSION_KEY);
    return raw ? { ...empty, ...(JSON.parse(raw) as AuthState) } : empty;
  } catch {
    return empty;
  }
}

let state: AuthState = restore();
const listeners = new Set<() => void>();

function emit() {
  listeners.forEach((l) => l());
}
function persist() {
  if (TOKEN_PERSISTENCE !== "session") return;
  try {
    if (state.accessToken) sessionStorage.setItem(SESSION_KEY, JSON.stringify(state));
    else sessionStorage.removeItem(SESSION_KEY);
  } catch {
    /* storage unavailable - stay in memory */
  }
}

export const authStore = {
  get: () => state,
  set(patch: Partial<AuthState>) {
    state = { ...state, ...patch };
    persist();
    emit();
  },
  clear() {
    state = empty;
    persist();
    emit();
  },
  subscribe(l: () => void) {
    listeners.add(l);
    return () => listeners.delete(l);
  },
};

export function useAuth(): AuthState {
  return useSyncExternalStore(authStore.subscribe, authStore.get, authStore.get);
}
export const isAdminUser = (u: AdminUser | null): boolean =>
  !!u && (u.is_admin === true || ["admin", "superadmin", "super_admin"].includes((u.role ?? "").toLowerCase()));
