import { useState, type ReactNode } from "react";
import { toast } from "sonner";
import { ShieldAlert } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { confirmReasonSchema } from "@/lib/schemas";
import { errorMessage, isNotImplemented } from "@/lib/api";

/**
 * Destructive-operation guard (spec section 8.5): consequence summary + confirmation,
 * optional audit reason, backend-enforced require_admin + audit log, success/failure toast.
 */
export function ConfirmDialog({ open, onOpenChange, title, consequence, confirmLabel = "Confirm", destructive = true, requireReason = false, onConfirm, successMessage }: {
  open: boolean; onOpenChange: (o: boolean) => void; title: string; consequence: ReactNode; confirmLabel?: string; destructive?: boolean;
  requireReason?: boolean; successMessage?: string; onConfirm: (reason: string) => Promise<unknown>;
}) {
  const [reason, setReason] = useState("");
  const [busy, setBusy] = useState(false);
  const [fieldError, setFieldError] = useState<string | null>(null);

  async function submit() {
    if (requireReason) {
      const parsed = confirmReasonSchema.safeParse({ reason });
      if (!parsed.success) { setFieldError(parsed.error.issues[0]?.message ?? "Invalid reason"); return; }
    }
    setFieldError(null); setBusy(true);
    try {
      const result = await onConfirm(reason.trim());
      toast.success(typeof result === "string" && result.trim() ? result : (successMessage ?? "Action completed and recorded in the audit log."));
      setReason(""); onOpenChange(false);
    } catch (e) {
      toast.error(isNotImplemented(e) ? "This action requires a backend extension that is not available yet." : errorMessage(e));
    } finally { setBusy(false); }
  }

  return (
    <Dialog open={open} onOpenChange={(o) => { if (!busy) onOpenChange(o); }}>
      <DialogContent>
        <DialogHeader>
          <DialogTitle className="flex items-center gap-2"><ShieldAlert className={destructive ? "size-5 text-destructive" : "size-5 text-primary"} />{title}</DialogTitle>
          <DialogDescription asChild><div className="space-y-2 pt-1 text-sm">{consequence}</div></DialogDescription>
        </DialogHeader>
        <p className="rounded-md bg-muted px-3 py-2 text-xs text-muted-foreground">This action is verified by the backend (<code>require_admin</code>) and written to the immutable audit log.</p>
        {requireReason && (
          <div className="space-y-1.5">
            <Label htmlFor="audit-reason">Reason (stored in audit log)</Label>
            <Input id="audit-reason" value={reason} onChange={(e) => setReason(e.target.value)} placeholder="e.g. Cleaning synthetic seed data before demo" />
            {fieldError && <p className="text-xs text-destructive" role="alert">{fieldError}</p>}
          </div>
        )}
        <DialogFooter>
          <Button variant="outline" disabled={busy} onClick={() => onOpenChange(false)}>Cancel</Button>
          <Button variant={destructive ? "destructive" : "default"} disabled={busy} onClick={submit}>{busy ? "Working…" : confirmLabel}</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
