import { useEffect, useState } from "react";
import { QueryClient, useQuery, type QueryKey } from "@tanstack/react-query";
import { ApiError } from "@/lib/apiClient";

export function useDebounced<T>(value: T, ms = 300): T {
  const [v, setV] = useState(value);
  useEffect(() => { const t = setTimeout(() => setV(value), ms); return () => clearTimeout(t); }, [value, ms]);
  return v;
}

/** 4xx errors (auth/permission/not-implemented) are never retried; network/5xx retry twice. */
export const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      staleTime: 10_000,
      refetchOnWindowFocus: false,
      retry: (count, err) => !(err instanceof ApiError && err.status >= 400 && err.status < 500) && count < 2,
    },
  },
});

/** Thin wrapper to keep module code short; `poll` enables TanStack Query refetch intervals for live telemetry. */
export function useAdminQuery<T>(key: QueryKey, fn: () => Promise<T>, opts?: { poll?: number; enabled?: boolean }) {
  return useQuery<T, Error>({ queryKey: key, queryFn: fn, refetchInterval: opts?.poll, enabled: opts?.enabled });
}
