import type { ReactNode } from "react";
import { Card } from "@/components/ui/card";
import { Skeleton } from "@/components/ui/skeleton";
import { cn } from "@/lib/utils";

export function KpiCard({ label, value, hint, icon, tone = "default", loading, children }: {
  label: string; value?: ReactNode; hint?: ReactNode; icon?: ReactNode; tone?: "default" | "good" | "warn" | "bad"; loading?: boolean; children?: ReactNode;
}) {
  const ring = { default: "", good: "border-success/40", warn: "border-warning/50", bad: "border-destructive/50" }[tone];
  return (
    <Card className={cn("p-4", ring)}>
      <div className="flex items-start justify-between gap-2">
        <p className="text-xs font-medium uppercase tracking-wide text-muted-foreground">{label}</p>
        {icon && <span className="text-muted-foreground [&_svg]:size-4">{icon}</span>}
      </div>
      {loading ? <Skeleton className="mt-3 h-7 w-20" /> : <div className="num mt-2 text-2xl font-semibold">{value}</div>}
      {hint && <div className="mt-1 text-xs text-muted-foreground">{hint}</div>}
      {children}
    </Card>
  );
}
