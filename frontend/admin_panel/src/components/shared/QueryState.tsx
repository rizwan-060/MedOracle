import type { ReactNode } from "react";
import { AlertTriangle, Inbox, Lock, PlugZap, RefreshCw } from "lucide-react";
import { ApiError } from "@/lib/apiClient";
import { authStore } from "@/lib/authStore";
import { Button } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { Card } from "@/components/ui/card";

export function TableSkeleton({ rows = 6 }: { rows?: number }) {
  return <div className="space-y-2 p-4">{Array.from({ length: rows }, (_, i) => <Skeleton key={i} className="h-9 w-full" />)}</div>;
}
export function CardsSkeleton({ n = 4 }: { n?: number }) {
  return <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">{Array.from({ length: n }, (_, i) => <Skeleton key={i} className="h-24" />)}</div>;
}
export function EmptyState({ title = "Nothing to show", description, action }: { title?: string; description?: string; action?: ReactNode }) {
  return (
    <div className="flex flex-col items-center gap-2 px-6 py-12 text-center">
      <Inbox className="size-8 text-muted-foreground" />
      <p className="font-medium">{title}</p>
      {description && <p className="max-w-md text-sm text-muted-foreground">{description}</p>}
      {action}
    </div>
  );
}

/** Distinct states: 401/403 permission denied, 404/405/501 backend extension missing, generic recoverable error with HTTP code + Retry. */
export function ErrorPanel({ error, onRetry }: { error: unknown; onRetry?: () => void }) {
  const status = error instanceof ApiError ? error.status : undefined;
  const message = error instanceof Error ? error.message : "Unexpected error";
  if (status === 401 || status === 403) {
    return (
      <Card className="flex flex-col items-center gap-3 p-10 text-center" role="alert">
        <Lock className="size-8 text-destructive" />
        <p className="font-semibold">Permission denied ({status})</p>
        <p className="max-w-md text-sm text-muted-foreground">{message}</p>
        <Button variant="outline" onClick={() => authStore.clear()}>Sign in again</Button>
      </Card>
    );
  }
  if (status === 404 || status === 405 || status === 501) {
    return (
      <Card className="flex flex-col items-center gap-3 border-dashed p-10 text-center" role="status">
        <PlugZap className="size-8 text-warning" />
        <p className="font-semibold">Backend endpoint not available yet ({status})</p>
        <p className="max-w-lg text-sm text-muted-foreground">
          This module needs an admin API extension that has not been built. See <code className="rounded bg-muted px-1">docs/backend-requirements/README.md</code>.
          Detail: {message}
        </p>
        {onRetry && <Button variant="outline" size="sm" onClick={onRetry}><RefreshCw />Retry</Button>}
      </Card>
    );
  }
  return (
    <Card className="flex flex-col items-center gap-3 border-destructive/40 p-10 text-center" role="alert">
      <AlertTriangle className="size-8 text-destructive" />
      <p className="font-semibold">Something went wrong{status !== undefined ? ` (HTTP ${status || "network"})` : ""}</p>
      <p className="max-w-md text-sm text-muted-foreground">{message}</p>
      {onRetry && <Button variant="outline" size="sm" onClick={onRetry}><RefreshCw />Retry</Button>}
    </Card>
  );
}
