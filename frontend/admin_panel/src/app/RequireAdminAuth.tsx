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

  useEffect(() => {
    if (accessToken && !user) {
      authApi.me().then((u) => authStore.set({ user: u })).catch((e) => { if (e instanceof ApiError && e.status === 401) authStore.clear(); else setError(e); });
    }
  }, [accessToken, user]);

  if (!accessToken) return <Navigate to="/login" replace state={{ from: location.pathname }} />;
  if (error) return <div className="mx-auto mt-24 max-w-lg"><ErrorPanel error={error} onRetry={() => { setError(null); }} /></div>;
  if (!user) return <div className="mx-auto mt-24 max-w-sm space-y-3"><Skeleton className="h-6 w-40" /><Skeleton className="h-24 w-full" /></div>;
  if (!isAdminUser(user)) return <div className="mx-auto mt-24 max-w-lg"><ErrorPanel error={new ApiError(403, "Administrator privileges are required.")} /></div>;
  return <Outlet />;
}
