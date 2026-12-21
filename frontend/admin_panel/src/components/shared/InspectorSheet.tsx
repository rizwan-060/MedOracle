import type { ReactNode } from "react";
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle } from "@/components/ui/sheet";

export function InspectorSheet({ open, onOpenChange, title, description, children, wide }: { open: boolean; onOpenChange: (o: boolean) => void; title: string; description?: string; children: ReactNode; wide?: boolean }) {
  return (
    <Sheet open={open} onOpenChange={onOpenChange}>
      <SheetContent className={wide ? "max-w-3xl" : undefined}>
        <SheetHeader><SheetTitle>{title}</SheetTitle><SheetDescription>{description ?? "Inspector"}</SheetDescription></SheetHeader>
        {children}
      </SheetContent>
    </Sheet>
  );
}
export const KV = ({ k, v }: { k: string; v: ReactNode }) => (
  <div className="flex items-start justify-between gap-4 border-b py-2 text-sm last:border-0"><span className="text-muted-foreground">{k}</span><span className="num break-all text-right">{v}</span></div>
);
