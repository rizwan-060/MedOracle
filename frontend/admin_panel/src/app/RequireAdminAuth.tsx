import { useEffect, useState } from "react";
import { Navigate, Outlet, useLocation } from "react-router-dom";
import { authApi } from "@/lib/api";
import { authStore, isAdminUser, useAuth } from "@/lib/authStore";
import { Skeleton } from "@/components/ui/skeleton";
import { ErrorPanel } from "@/components/shared/QueryState";
import { ApiError } from "@/lib/apiClient";

/** Route guard - UX only. The backend enforces require_admin on every /api/v1/admin/* route. */
export function RequireAdminAuth() {
  const { accessToken, user } = useAuth();
  const location = useLocation();
  const [error, setError] = useState<unknown>(null);
  const [attempt, setAttempt] = useState(0);

  const hasToken = !!accessToken;

  useEffect(() => {
    if (hasToken && !user) {
      let active = true;
      authApi
        .me()
        .then((u) => { if (active) authStore.set({ user: u }); })
        .catch((e) => {
          if (!active) return;
          if (e instanceof ApiError && e.status === 401) authStore.clear();
          else setError(e);
        });
      return () => { active = false; };
    }
  }, [hasToken, user, attempt]);

  if (!accessToken) return <Navigate to="/login" replace state={{ from: location.pathname }} />;
  if (error) return <div className="mx-auto mt-24 max-w-lg"><ErrorPanel error={error} onRetry={() => { setError(null); setAttempt((n) => n + 1); }} /></div>;
  if (!user) return <div className="mx-auto mt-24 max-w-sm space-y-3"><Skeleton className="h-6 w-40" /><Skeleton className="h-24 w-full" /></div>;
  if (!isAdminUser(user)) return <div className="mx-auto mt-24 max-w-lg"><ErrorPanel error={new ApiError(403, "Administrator privileges are required.")} /></div>;
  return <Outlet />;
}
