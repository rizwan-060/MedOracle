import { useState } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { PageHeader } from "@/components/shared/PageHeader";
import { DataTable, type Column } from "@/components/shared/DataTable";
import { SearchInput } from "@/components/shared/SearchInput";
import { InspectorSheet, KV } from "@/components/shared/InspectorSheet";
import { ConfirmDialog } from "@/components/shared/ConfirmDialog";
import { ExtensionNotice } from "@/components/shared/Badges";
import { Badge } from "@/components/ui/badge";
import { Select } from "@/components/ui/input";
import { Switch } from "@/components/ui/switch";
import { adminApi, errorMessage } from "@/lib/api";
import { useAdminQuery, useDebounced } from "@/lib/hooks";
import { PAGE_SIZE } from "@/lib/constants";
import { fmtDateTime, fmtRelative } from "@/lib/format";
import type { AdminUserRow } from "@/types";

const tri = (v: string) => (v === "" ? undefined : v === "true");

export default function UsersPage() {
  const qc = useQueryClient();
  const [search, setSearch] = useState("");
  const [active, setActive] = useState("");
  const [verified, setVerified] = useState("");
  const [offset, setOffset] = useState(0);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [deactivate, setDeactivate] = useState<AdminUserRow | null>(null);
  const term = useDebounced(search);
  const params = { q: term, is_active: tri(active), is_verified: tri(verified), limit: PAGE_SIZE, offset };
  const q = useAdminQuery(["users", params], () => adminApi.users(params));
  const selected = q.data?.items.find((u) => u.id === selectedId) ?? null;

  const patch = useMutation({
    mutationFn: ({ id, ...b }: { id: string; is_active?: boolean; is_verified?: boolean }) => adminApi.updateUser(id, b),
    onSuccess: () => { toast.success("Account updated and audit entry written."); qc.invalidateQueries({ queryKey: ["users"] }); qc.invalidateQueries({ queryKey: ["audit-logs"] }); },
    onError: (e) => toast.error(errorMessage(e)),
  });
  const reset = () => { setSearch(""); setActive(""); setVerified(""); setOffset(0); };

  const cols: Column<AdminUserRow>[] = [
    { header: "User ID", cell: (u) => <span className="num text-xs">{u.id.slice(0, 13)}…</span> },
    { header: "Contact (masked)", cell: (u) => <span className="num">{u.contact_masked}</span> },
    { header: "Status", cell: (u) => <Badge variant={u.is_active ? "success" : "destructive"}>{u.is_active ? "Active" : "Deactivated"}</Badge> },
    { header: "Verified", cell: (u) => <Badge variant={u.is_verified ? "info" : "secondary"}>{u.is_verified ? "Verified" : "Unverified"}</Badge> },
    { header: "Assessments", className: "text-right", cell: (u) => <span className="num">{u.assessment_count}</span> },
    { header: "Created", cell: (u) => <span className="text-muted-foreground">{fmtRelative(u.created_at)}</span> },
  ];

  return (
    <>
      <PageHeader title="User & Account Management" description="Searchable, paginated directory. Contact details are masked and admin-scoped; admin role assignment is not available in this UI." />
      <div className="mb-4 flex flex-wrap items-center gap-2">
        <SearchInput value={search} onChange={(v) => { setSearch(v); setOffset(0); }} placeholder="Search ID or contact…" />
        <Select aria-label="Active filter" value={active} onChange={(e) => { setActive(e.target.value); setOffset(0); }}><option value="">All accounts</option><option value="true">Active</option><option value="false">Deactivated</option></Select>
        <Select aria-label="Verified filter" value={verified} onChange={(e) => { setVerified(e.target.value); setOffset(0); }}><option value="">Any verification</option><option value="true">Verified</option><option value="false">Unverified</option></Select>
      </div>
      <DataTable columns={cols} rows={q.data?.items} rowKey={(u) => u.id} loading={q.isLoading} error={q.error} onRetry={() => q.refetch()} onRowClick={(u) => setSelectedId(u.id)} onReset={reset}
        page={q.data ? { offset, limit: PAGE_SIZE, total: q.data.total, onChange: setOffset } : undefined} />
      <div className="mt-4"><ExtensionNotice>Requires <code>GET /admin/users</code> and <code>PATCH /admin/users/&#123;id&#125;</code> (not yet implemented). Super-Admin creation / role promotion is intentionally excluded.</ExtensionNotice></div>

      <InspectorSheet open={!!selected} onOpenChange={(o) => !o && setSelectedId(null)} title="Account summary" description="Admin-scoped, pseudonymous view">
        {selected && (
          <div className="space-y-5">
            <div><KV k="User ID" v={selected.id} /><KV k="Contact" v={selected.contact_masked} /><KV k="Assessments" v={selected.assessment_count} /><KV k="Created" v={fmtDateTime(selected.created_at)} /><KV k="Updated" v={fmtDateTime(selected.updated_at)} /></div>
            <div className="space-y-3 rounded-md border p-4">
              <label className="flex items-center justify-between text-sm"><span>Account active<span className="block text-xs text-muted-foreground">Deactivated users cannot sign in.</span></span>
                <Switch checked={selected.is_active} disabled={patch.isPending} onCheckedChange={(v) => (v ? patch.mutate({ id: selected.id, is_active: true }) : setDeactivate(selected))} aria-label="Account active" /></label>
              <label className="flex items-center justify-between text-sm"><span>Verified<span className="block text-xs text-muted-foreground">Mark the email as verified.</span></span>
                <Switch checked={selected.is_verified} disabled={patch.isPending} onCheckedChange={(v) => patch.mutate({ id: selected.id, is_verified: v })} aria-label="Verified" /></label>
            </div>
          </div>
        )}
      </InspectorSheet>
      <ConfirmDialog open={!!deactivate} onOpenChange={(o) => !o && setDeactivate(null)} title="Deactivate account" confirmLabel="Deactivate"
        consequence={<p>The user will be signed out of new sessions and blocked from logging in (<code>403</code>). Their data is retained. You can reactivate the account at any time.</p>}
        onConfirm={async () => { if (deactivate) { await adminApi.updateUser(deactivate.id, { is_active: false }); qc.invalidateQueries({ queryKey: ["users"] }); qc.invalidateQueries({ queryKey: ["audit-logs"] }); } }} />
    </>
  );
}
