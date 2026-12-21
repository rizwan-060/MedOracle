import { Badge } from "@/components/ui/badge";
import { PlugZap, TriangleAlert } from "lucide-react";
import type { ReactNode } from "react";

export type Readiness = "existing" | "extension" | "planned" | "future" | "sample";
const cfg: Record<Readiness, { label: string; variant: "success" | "warning" | "info" | "secondary" | "outline" }> = {
  existing: { label: "Existing", variant: "success" },
  extension: { label: "Needs backend extension", variant: "warning" },
  planned: { label: "Planned · Step 15.2", variant: "info" },
  future: { label: "Future integration", variant: "secondary" },
  sample: { label: "Sample · not live", variant: "outline" },
};
export const ReadinessBadge = ({ kind }: { kind: Readiness }) => <Badge variant={cfg[kind].variant}>{cfg[kind].label}</Badge>;

export function DegradedBanner({ children }: { children: ReactNode }) {
  return (
    <div role="status" className="flex items-start gap-2 rounded-md border border-warning/50 bg-warning/10 px-3 py-2 text-sm">
      <TriangleAlert className="mt-0.5 size-4 shrink-0 text-warning" /><div>{children}</div>
    </div>
  );
}
export function ExtensionNotice({ children }: { children: ReactNode }) {
  return (
    <div role="note" className="flex items-start gap-2 rounded-md border border-dashed px-3 py-2 text-xs text-muted-foreground">
      <PlugZap className="mt-0.5 size-3.5 shrink-0" /><div>{children}</div>
    </div>
  );
}
export const HeuristicBadge = () => <Badge variant="warning">heuristic · non-validated</Badge>;
export const ReadOnlyBadge = () => <Badge variant="secondary">read-only</Badge>;
