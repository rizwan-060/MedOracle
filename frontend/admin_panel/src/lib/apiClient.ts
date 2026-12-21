import { API_BASE_URL, API_PREFIX, USE_MOCKS } from "@/lib/constants";
import { authStore } from "@/lib/authStore";
import { mockRequest } from "@/lib/mock/mockServer";
import { ApiError } from "@/lib/apiError";
export { ApiError };
import type { Token } from "@/types";

type Method = "GET" | "POST" | "PATCH" | "PUT" | "DELETE";
export interface RequestOptions {
  body?: unknown;
  query?: Record<string, string | number | boolean | undefined | null>;
  signal?: AbortSignal;
  /** skip the 401 refresh/redirect logic (used by the login call itself) */
  noAuth?: boolean;
}

function buildUrl(path: string, query?: RequestOptions["query"]) {
  const qs = new URLSearchParams();
  Object.entries(query ?? {}).forEach(([k, v]) => {
    if (v !== undefined && v !== null && v !== "") qs.set(k, String(v));
  });
  const q = qs.toString();
  return `${API_BASE_URL}${API_PREFIX}${path}${q ? `?${q}` : ""}`;
}

async function normalizeError(res: Response): Promise<ApiError> {
  let message = res.statusText || `HTTP ${res.status}`;
  let code: string | undefined;
  try {
    const data = await res.json();
    const detail = data?.detail ?? data?.message ?? data?.error;
    if (typeof detail === "string") message = detail;
    else if (Array.isArray(detail)) message = detail.map((d: { msg?: string }) => d?.msg ?? "invalid field").join("; ");
    else if (detail && typeof detail === "object") message = JSON.stringify(detail);
    code = data?.code ?? data?.error_code;
  } catch {
    /* non-JSON body */
  }
  return new ApiError(res.status, message, code);
}

let refreshing: Promise<boolean> | null = null;
/** Single-flight refresh: concurrent 401s share one refresh call. */
async function tryRefresh(): Promise<boolean> {
  const { refreshToken } = authStore.get();
  if (!refreshToken) return false;
  refreshing ??= (async () => {
    try {
      const token = await rawRequest<Token>("POST", "/auth/refresh", { body: { refresh_token: refreshToken }, noAuth: true });
      authStore.set({ accessToken: token.access_token, refreshToken: token.refresh_token ?? refreshToken });
      return true;
    } catch {
      return false;
    } finally {
      refreshing = null;
    }
  })();
  return refreshing;
}

async function rawRequest<T>(method: Method, path: string, opts: RequestOptions = {}): Promise<T> {
  if (USE_MOCKS) return mockRequest<T>(method, path, opts, authStore.get().accessToken);
  const headers: Record<string, string> = { Accept: "application/json" };
  if (opts.body !== undefined) headers["Content-Type"] = "application/json";
  const { accessToken } = authStore.get();
  if (accessToken && !opts.noAuth) headers.Authorization = `Bearer ${accessToken}`;
  let res: Response;
  try {
    res = await fetch(buildUrl(path, opts.query), {
      method,
      headers,
      body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
      signal: opts.signal,
    });
  } catch (e) {
    if ((e as Error).name === "AbortError") throw e;
    throw new ApiError(0, "Cannot reach the MedOracle API. Check the backend, API base URL and CORS allowlist.", "network_error");
  }
  if (!res.ok) throw await normalizeError(res);
  if (res.status === 204) return undefined as T;
  return (await res.json()) as T;
}

/** Fetch wrapper: Bearer injection, 401 refresh-once, 403 propagation, normalized errors. */
export async function request<T>(method: Method, path: string, opts: RequestOptions = {}): Promise<T> {
  try {
    return await rawRequest<T>(method, path, opts);
  } catch (err) {
    if (err instanceof ApiError && err.status === 401 && !opts.noAuth) {
      if (await tryRefresh()) return rawRequest<T>(method, path, opts);
      authStore.clear(); // route guard redirects to /login
    }
    throw err;
  }
}

export const api = {
  get: <T>(path: string, query?: RequestOptions["query"], signal?: AbortSignal) => request<T>("GET", path, { query, signal }),
  post: <T>(path: string, body?: unknown) => request<T>("POST", path, { body }),
  patch: <T>(path: string, body?: unknown) => request<T>("PATCH", path, { body }),
  delete: <T>(path: string, body?: unknown) => request<T>("DELETE", path, { body }),
};
