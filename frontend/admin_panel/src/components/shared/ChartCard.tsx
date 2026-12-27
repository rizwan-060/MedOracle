import type { ReactNode } from "react";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";

export function ChartCard({ title, description, children, height = 220, actions }: { title: string; description?: string; children: ReactNode; height?: number; actions?: ReactNode }) {
  return (
    <Card>
      <CardHeader className="flex-row items-start justify-between space-y-0">
        <div><CardTitle>{title}</CardTitle>{description && <CardDescription className="mt-1">{description}</CardDescription>}</div>
        {actions}
      </CardHeader>
      <CardContent><div style={{ height, minWidth: 0, minHeight: Math.min(height, 180) }}>{children}</div></CardContent>
    </Card>
  );
}
export const chartColors = { primary: "hsl(var(--primary))", info: "hsl(var(--info))", warning: "hsl(var(--warning))", destructive: "hsl(var(--destructive))", success: "hsl(var(--success))", muted: "hsl(var(--muted-foreground))", grid: "hsl(var(--border))" };
export const tooltipStyle = { background: "hsl(var(--card))", border: "1px solid hsl(var(--border))", borderRadius: 8, fontSize: 12, color: "hsl(var(--foreground))" } as const;
