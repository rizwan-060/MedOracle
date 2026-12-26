import { useState } from "react";
import { CartesianGrid, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { Download, GitBranchPlus } from "lucide-react";
import { toast } from "sonner";
import { PageHeader } from "@/components/shared/PageHeader";
import { DataTable, type Column } from "@/components/shared/DataTable";
import { KpiCard } from "@/components/shared/KpiCard";
import { SearchInput } from "@/components/shared/SearchInput";
import { ChartCard, chartColors, tooltipStyle } from "@/components/shared/ChartCard";
import { ExtensionNotice } from "@/components/shared/Badges";
import { StateBadge } from "@/components/shared/StatusBadge";
import { ErrorPanel, CardsSkeleton } from "@/components/shared/QueryState";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Select } from "@/components/ui/input";
import { Table, TBody, TD, TH, THead, TR } from "@/components/ui/table";
import { adminApi, errorMessage } from "@/lib/api";
import { useAdminQuery, useDebounced } from "@/lib/hooks";
import { PAGE_SIZE, POLL } from "@/lib/constants";
import { downloadFile, fmtDateTime, fmtMs, fmtNum, fmtPct } from "@/lib/format";
import type { AdminAuditLog } from "@/types";

const csvCell = (v: unknown) => `"${String(v ?? "").replace(/"/g, '""')}"`;

export default function TelemetryPage() {
  const tel = useAdminQuery(["telemetry"], adminApi.llmTelemetry, { poll: POLL.normal });
  const [search, setSearch] = useState(""); const [outcome, setOutcome] = useState(""); const [action, setAction] = useState(""); const [offset, setOffset] = useState(0);
  const term = useDebounced(search);
  const params = { q: term, outcome, action, limit: PAGE_SIZE, offset };
  const logs = useAdminQuery(["audit-logs", params], () => adminApi.auditLogs(params));
  const t = tel.data;
  const totalReq = t?.providers.reduce((a, p) => a + p.requests, 0) ?? 0;
  const totalErr = t?.providers.reduce((a, p) => a + p.errors, 0) ?? 0;

  async function exportLogs(kind: "csv" | "json") {
    try {
      // Server-side filtering/RBAC applies; only PII-free audit fields are exported.
      const all = await adminApi.auditLogs({ q: term, outcome, action, limit: 500, offset: 0 });
      const rows = all.items.map(({ id, created_at, admin_ref, action: a, target_type, target_id, outcome: o, detail }) => ({ id, created_at, admin_ref, action: a, target_type, target_id, outcome: o, detail }));
      if (rows.length === 0) { toast.info("No audit entries match the current filters to export."); return; }
      if (kind === "json") downloadFile("medoracle-audit-logs.json", JSON.stringify(rows, null, 2), "application/json");
      else downloadFile("medoracle-audit-logs.csv", [Object.keys(rows[0]).join(","), ...rows.map((r) => Object.values(r).map(csvCell).join(","))].join("\n"), "text/csv");
      toast.success(`Exported ${rows.length} audit entries.`);
    } catch (e) { toast.error(errorMessage(e)); }
  }

  const cols: Column<AdminAuditLog>[] = [
    { header: "Time", cell: (l) => <span className="num whitespace-nowrap text-xs">{fmtDateTime(l.created_at)}</span> },
    { header: "Admin", cell: (l) => <span className="font-mono text-xs">{l.admin_ref}</span> },
    { header: "Action", cell: (l) => <span className="font-mono text-xs">{l.action}</span> },
    { header: "Target", cell: (l) => <div className="text-xs"><span className="text-muted-foreground">{l.target_type}</span> <span className="num">{l.target_id ? String(l.target_id).slice(0, 12) : "—"}</span></div> },
    { header: "Outcome", cell: (l) => <StateBadge value={l.outcome} /> },
    { header: "Detail", cell: (l) => <span className="text-sm">{l.detail}</span> },
  ];

  return (
    <>
      <PageHeader title="LLM Telemetry & Audit Logs" description="Provider request volume, latency percentiles, token usage, fallbacks and the immutable admin audit trail." />
      {tel.isError ? <ErrorPanel error={tel.error} onRetry={() => tel.refetch()} /> : tel.isLoading || !t ? <CardsSkeleton /> : (
        <div className="mb-8 space-y-6">
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            <KpiCard label="Default provider" value={<span className="text-xl capitalize">{t.configured_default}</span>} hint={`cache: ${t.cache_backend}`} />
            <KpiCard label="Requests" value={fmtNum(totalReq)} />
            <KpiCard label="Provider error rate" value={fmtPct(totalReq ? totalErr / totalReq : 0)} tone={totalErr / Math.max(1, totalReq) > 0.05 ? "bad" : "good"} />
            <KpiCard label="Rate-limit events" value={fmtNum(t.rate_limit_events)} tone={t.rate_limit_events ? "warn" : "good"} hint="RateLimitResult denials" />
          </div>
          <div className="grid gap-4 xl:grid-cols-3">
            <div className="xl:col-span-2">
              <ChartCard title="Latency percentiles (ms, 24 h)" height={240}>
                <ResponsiveContainer width="100%" height="100%" minWidth={0} minHeight={180}><LineChart data={t.latency_series} margin={{ left: -8 }}>
                  <CartesianGrid stroke={chartColors.grid} strokeDasharray="3 3" vertical={false} /><XAxis dataKey="t" interval={3} tick={{ fontSize: 11, fill: chartColors.muted }} /><YAxis tick={{ fontSize: 11, fill: chartColors.muted }} />
                  <Tooltip contentStyle={tooltipStyle} /><Legend wrapperStyle={{ fontSize: 11 }} />
                  <Line type="monotone" dataKey="p50" name="p50" stroke={chartColors.primary} strokeWidth={2} dot={false} /><Line type="monotone" dataKey="p95" name="p95" stroke={chartColors.warning} strokeWidth={2} dot={false} />
                </LineChart></ResponsiveContainer>
              </ChartCard>
            </div>
            <Card>
              <CardHeader><CardTitle className="flex items-center gap-2"><GitBranchPlus className="size-4" />Provider fallback events</CardTitle></CardHeader>
              <CardContent className="space-y-3 text-sm">
                {t.fallback_events.length === 0 ? <p className="text-muted-foreground">No fallbacks in this window.</p> : t.fallback_events.map((f, i) => (
                  <div key={i} className="rounded-md border p-2"><div className="flex items-center gap-1.5"><Badge variant="outline">{f.from}</Badge>→<Badge variant="outline">{f.to}</Badge></div><p className="mt-1 text-xs text-muted-foreground">{f.reason} · {fmtDateTime(f.t)}</p></div>))}
              </CardContent>
            </Card>
          </div>
          <Card>
            <CardHeader><CardTitle>Providers</CardTitle></CardHeader>
            <CardContent className="px-0">
              <Table>
                <THead><TR className="hover:bg-transparent"><TH>Provider</TH><TH>Model</TH><TH className="text-right">Requests</TH><TH className="text-right">Errors</TH><TH className="text-right">p50</TH><TH className="text-right">p95</TH><TH className="text-right">p99</TH><TH className="text-right">Tokens in / out</TH></TR></THead>
                <TBody>{t.providers.map((p) => (
                  <TR key={p.provider}><TD className="font-medium capitalize">{p.provider}</TD><TD className="font-mono text-xs">{p.model}</TD><TD className="num text-right">{fmtNum(p.requests)}</TD><TD className="num text-right">{p.errors}</TD>
                    <TD className="num text-right">{fmtMs(p.p50_ms)}</TD><TD className="num text-right">{fmtMs(p.p95_ms)}</TD><TD className="num text-right">{fmtMs(p.p99_ms)}</TD>
                    <TD className="num text-right">{p.tokens_in === null ? <span className="text-muted-foreground" title="Not exposed by this provider">n/a</span> : `${fmtNum(p.tokens_in)} / ${fmtNum(p.tokens_out)}`}</TD></TR>
                ))}</TBody>
              </Table>
            </CardContent>
          </Card>
        </div>
      )}

      <h2 className="mb-3 text-base font-semibold">Admin audit logs</h2>
      <div className="mb-4 flex flex-wrap items-center gap-2">
        <SearchInput value={search} onChange={(v) => { setSearch(v); setOffset(0); }} placeholder="Search action, detail, target…" />
        <Select aria-label="Outcome filter" value={outcome} onChange={(e) => { setOutcome(e.target.value); setOffset(0); }}><option value="">Any outcome</option><option value="success">Success</option><option value="failure">Failure</option></Select>
        <Select aria-label="Action filter" value={action} onChange={(e) => { setAction(e.target.value); setOffset(0); }}><option value="">All actions</option>{["user", "doctor", "cache", "db", "ml", "ontology", "graph"].map((a) => <option key={a} value={a}>{a}.*</option>)}</Select>
        <div className="ml-auto flex gap-2"><Button variant="outline" size="sm" onClick={() => exportLogs("csv")}><Download />CSV</Button><Button variant="outline" size="sm" onClick={() => exportLogs("json")}><Download />JSON</Button></div>
      </div>
      <DataTable columns={cols} rows={logs.data?.items} rowKey={(l) => l.id} loading={logs.isLoading} error={logs.error} onRetry={() => logs.refetch()} onReset={() => { setSearch(""); setOutcome(""); setAction(""); setOffset(0); }}
        emptyTitle="No audit entries" page={logs.data ? { offset, limit: PAGE_SIZE, total: logs.data.total, onChange: setOffset } : undefined} />
      <div className="mt-4"><ExtensionNotice>Uses existing <code>GET /llm/status</code> plus proposed <code>/admin/telemetry/llm</code> and <code>/admin/audit-logs</code> (needs an <code>admin_audit_logs</code> table and an LLM request telemetry store). Exports exclude patient PII.</ExtensionNotice></div>
    </>
  );
}
