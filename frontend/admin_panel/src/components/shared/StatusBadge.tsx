import { Badge } from "@/components/ui/badge";
import { cn } from "@/lib/utils";
import { titleCase } from "@/lib/format";
import type { ServiceStatus } from "@/types";

const dot: Record<ServiceStatus, string> = { healthy: "bg-success", degraded: "bg-warning", down: "bg-destructive", unknown: "bg-muted-foreground" };
export function StatusDot({ status, className }: { status: ServiceStatus; className?: string }) {
  return <span role="img" aria-label={status} className={cn("inline-block size-2.5 rounded-full", dot[status], status === "healthy" && "shadow-[0_0_0_3px_hsl(var(--success)/0.2)]", className)} />;
}
export function ServiceBadge({ status, label }: { status: ServiceStatus; label?: string }) {
  const v = status === "healthy" ? "success" : status === "degraded" ? "warning" : status === "down" ? "destructive" : "secondary";
  return <Badge variant={v}><StatusDot status={status} className="size-1.5" />{label ?? titleCase(status)}</Badge>;
}

/** Generic status → badge colour mapping used across tables (session, worker, task, outcome ...). */
const map: Record<string, "success" | "warning" | "destructive" | "info" | "secondary"> = {
  completed: "success", success: "success", online: "success", active: "success", verified: "success", supported: "success", improving: "success", approved: "success",
  running: "info", busy: "info", pending: "warning", partial_unsupported: "warning", provisional: "warning", worsening: "destructive", uncertain: "warning", stable: "secondary",
  failed: "destructive", failure: "destructive", offline: "secondary", idle: "secondary", retried: "warning", conflicting: "destructive", unresolved: "warning",
  emergent: "destructive", urgent: "warning", warning: "warning", immediate: "destructive", high: "destructive", moderate: "warning", low: "success",
};
export function StateBadge({ value }: { value: string | null | undefined }) {
  if (!value) return <span className="text-muted-foreground">—</span>;
  return <Badge variant={map[value.toLowerCase()] ?? "secondary"}>{titleCase(value)}</Badge>;
}
