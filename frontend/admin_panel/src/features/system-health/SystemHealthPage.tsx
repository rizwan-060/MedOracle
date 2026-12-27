import { useState } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { toast } from "sonner";
import { DatabaseZap, Eraser, ScanSearch, Wrench } from "lucide-react";
import { PageHeader } from "@/components/shared/PageHeader";
import { KpiCard } from "@/components/shared/KpiCard";
import { ServiceBadge } from "@/components/shared/StatusBadge";
import { ConfirmDialog } from "@/components/shared/ConfirmDialog";
import { DegradedBanner, ExtensionNotice, ReadinessBadge } from "@/components/shared/Badges";
import { CardsSkeleton, ErrorPanel } from "@/components/shared/QueryState";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select } from "@/components/ui/input";
import { Switch } from "@/components/ui/switch";
import { Table, TBody, TD, TH, THead, TR } from "@/components/ui/table";
import { adminApi, errorMessage, isNotImplemented } from "@/lib/api";
import { useAdminQuery } from "@/lib/hooks";
import { POLL, STUCK_SESSION_DEFAULT_MINUTES } from "@/lib/constants";
import { fmtNum, fmtPct } from "@/lib/format";
import { repairSchema } from "@/lib/schemas";
import type { z } from "zod";

type RepairIn = z.input<typeof repairSchema>;

export default function SystemHealthPage() {
  const qc = useQueryClient();
  const db = useAdminQuery(["health-db"], adminApi.dbHealth, { poll: POLL.normal });
  const cache = useAdminQuery(["health-cache"], adminApi.cacheHealth, { poll: POLL.normal });
  const [repairOpen, setRepairOpen] = useState(false);
  const [flushOpen, setFlushOpen] = useState(false);
  const [graphOpen, setGraphOpen] = useState(false);
  const [prefix, setPrefix] = useState("");
  const { register, watch, setValue, getValues, trigger, formState: { errors } } = useForm<RepairIn, unknown, z.output<typeof repairSchema>>({
    resolver: zodResolver(repairSchema), defaultValues: { timeout_minutes: STUCK_SESSION_DEFAULT_MINUTES, dry_run: true },
  });
  const dryRun = watch("dry_run");
  const timeoutMin = Number(watch("timeout_minutes"));
  const refresh = () => qc.invalidateQueries();

  const scan = useMutation({
    mutationFn: adminApi.integrityScan,
    onSuccess: (r) => { toast.success(`Integrity scan finished: ${r.issues_found} issue(s) across ${r.checked_tables} tables (audit ${r.audit_id.slice(0, 8)}).`); refresh(); },
    onError: (e) => toast.error(isNotImplemented(e) ? "Integrity scan needs a backend extension." : errorMessage(e)),
  });

  const d = db.data, c = cache.data;
  const ratio = c ? c.hits / Math.max(1, c.hits + c.misses) : 0;

  return (
    <>
      <PageHeader title="System Health & Database Integrity" description="Migration state, data integrity, stuck analysis sessions and cache diagnostics. Raw SQL and table editing are intentionally not available."
        actions={<Button variant="outline" onClick={() => scan.mutate()} disabled={scan.isPending}><ScanSearch />{scan.isPending ? "Scanning…" : "Run read-only integrity scan"}</Button>} />
      {db.isError ? <ErrorPanel error={db.error} onRetry={() => db.refetch()} /> : db.isLoading || !d ? <CardsSkeleton /> : (
        <div className="space-y-6">
          {c?.backend === "in_memory" && <DegradedBanner><b>Cache backend: InMemoryCacheBackend (Redis fallback).</b> Hit/miss counters are per-process.</DegradedBanner>}
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            <KpiCard label="Database" value={<ServiceBadge status={d.connected ? "healthy" : "down"} label={d.connected ? "Connected" : "Unreachable"} />} icon={<DatabaseZap />} />
            <KpiCard label="Alembic head" value={<span className="text-base">{d.alembic_head}</span>} tone={d.is_at_head ? "good" : "bad"} hint={d.is_at_head ? "At expected head" : `Expected ${d.expected_head}`} />
            <KpiCard label="Stuck sessions" value={fmtNum(d.stuck_session_count)} tone={d.stuck_session_count ? "warn" : "good"} hint="running past threshold" />
            <KpiCard label="Stale reasoning graphs" value={fmtNum(d.stale_graph_count)} tone={d.stale_graph_count ? "warn" : "good"} hint="source-hash mismatch" />
          </div>

          <div className="grid gap-4 xl:grid-cols-2">
            <Card>
              <CardHeader><CardTitle>Orphan / corrupt records</CardTitle><CardDescription>Counts from the last read-only scan</CardDescription></CardHeader>
              <CardContent className="px-0">
                <Table>
                  <THead><TR className="hover:bg-transparent"><TH>Table</TH><TH className="text-right">Orphans</TH></TR></THead>
                  <TBody>{d.orphan_records_summary.map((o) => <TR key={o.table}><TD className="font-mono text-xs">{o.table}</TD><TD className="num text-right"><Badge variant={o.orphans ? "warning" : "success"}>{o.orphans}</Badge></TD></TR>)}</TBody>
                </Table>
              </CardContent>
            </Card>

            <Card>
              <CardHeader><CardTitle>Cache & Redis</CardTitle><CardDescription>CacheManager / RedisSessionAndDebateStore diagnostics</CardDescription></CardHeader>
              <CardContent className="space-y-3 text-sm">
                {cache.isError ? <ErrorPanel error={cache.error} onRetry={() => cache.refetch()} /> : c && (
                  <>
                    <div className="flex items-center justify-between"><span className="text-muted-foreground">Backend</span><Badge variant={c.backend === "redis" ? "success" : "warning"}>{c.backend === "redis" ? "Redis" : "In-memory fallback"}</Badge></div>
                    <div className="flex items-center justify-between"><span className="text-muted-foreground">Hit / miss</span><span className="num">{fmtNum(c.hits)} / {fmtNum(c.misses)} ({fmtPct(ratio)})</span></div>
                    <div className="flex items-center justify-between"><span className="text-muted-foreground">Keys</span><span className="num">{fmtNum(c.key_count)}</span></div>
                    <div className="flex items-center justify-between"><span className="text-muted-foreground">Background worker</span><ReadinessBadge kind="planned" /></div>
                  </>
                )}
              </CardContent>
            </Card>
          </div>

          <Card>
            <CardHeader><CardTitle>Audited remediation actions</CardTitle><CardDescription>Every action needs confirmation, is enforced by <code>require_admin</code> and writes an immutable audit entry.</CardDescription></CardHeader>
            <CardContent className="grid gap-6 lg:grid-cols-3">
              <div className="space-y-3">
                <h4 className="flex items-center gap-2 text-sm font-semibold"><Wrench className="size-4" />Recover stuck sessions</h4>
                <div className="space-y-1.5">
                  <Label htmlFor="timeout">Timeout threshold (minutes)</Label>
                  <Input id="timeout" type="number" className="num" {...register("timeout_minutes")} aria-invalid={!!errors.timeout_minutes} />
                  {errors.timeout_minutes && <p className="text-xs text-destructive" role="alert">{errors.timeout_minutes.message}</p>}
                </div>
                <label className="flex items-center gap-2 text-sm"><Switch checked={!!dryRun} onCheckedChange={(v) => setValue("dry_run", v)} />Dry run (list only, change nothing)</label>
                <Button variant={dryRun ? "outline" : "destructive"} disabled={!d.stuck_session_count && !dryRun} onClick={async () => { if (await trigger()) setRepairOpen(true); }}>
                  {dryRun ? "Preview recovery" : "Fail / recover stuck sessions"}
                </Button>
              </div>
              <div className="space-y-3">
                <h4 className="text-sm font-semibold">Invalidate stale reasoning graphs</h4>
                <p className="text-xs text-muted-foreground">Clears cached graphs whose <code>reasoning_graph_source_hash</code> no longer matches the session data, so they regenerate on next view.</p>
                <Button variant="outline" disabled={!d.stale_graph_count} onClick={() => setGraphOpen(true)}>Invalidate {d.stale_graph_count} stale graph(s)</Button>
              </div>
              <div className="space-y-3">
                <h4 className="flex items-center gap-2 text-sm font-semibold"><Eraser className="size-4" />Flush cache prefix</h4>
                <Select className="w-full" value={prefix} onChange={(e) => setPrefix(e.target.value)} aria-label="Cache prefix">
                  <option value="">All keys (entire cache)</option>
                  {c?.prefixes.map((p) => <option key={p} value={p}>{p}*</option>)}
                </Select>
                <Button variant="destructive" onClick={() => setFlushOpen(true)}>Flush {prefix ? `${prefix}*` : "all keys"}</Button>
              </div>
            </CardContent>
          </Card>
          <ExtensionNotice>These actions use proposed endpoints (<code>/admin/db/repair-sessions</code>, <code>/admin/cache/flush</code> plus <code>/admin/db/integrity-scan</code> and <code>/admin/db/invalidate-stale-graphs</code>), which require backend extension. See <code>docs/backend-requirements/README.md</code>.</ExtensionNotice>
        </div>
      )}

      <ConfirmDialog open={repairOpen} onOpenChange={setRepairOpen} title={dryRun ? "Preview stuck-session recovery" : "Recover stuck sessions"} destructive={!dryRun} confirmLabel={dryRun ? "Run preview" : "Recover sessions"}
        consequence={dryRun ? <p>Lists sessions in <code>running</code> state for over {timeoutMin} minutes. No data is changed.</p> : <p>Sessions in <code>running</code> state longer than <b>{timeoutMin} minutes</b> will be marked <code>failed</code> so they stop blocking the queue. Patient clinical outputs are not edited.</p>}
        onConfirm={async () => { const r = await adminApi.repairSessions({ timeout_minutes: Number(getValues("timeout_minutes")), dry_run: !!getValues("dry_run") }); refresh(); return `${r.dry_run ? "Would recover" : "Recovered"} ${r.dry_run ? r.session_ids.length : r.recovered_count} session(s) (audit ${r.audit_id.slice(0, 8)}).`; }} />
      <ConfirmDialog open={graphOpen} onOpenChange={setGraphOpen} title="Invalidate stale reasoning graphs" confirmLabel="Invalidate" destructive={false}
        consequence={<p>Cached reasoning graphs with a stale source hash are removed. They are rebuilt deterministically on next access; no clinical verdict is modified.</p>}
        onConfirm={async () => { const r = await adminApi.invalidateStaleGraphs(); refresh(); return `Invalidated ${r.invalidated} stale reasoning graph(s) (audit ${r.audit_id.slice(0, 8)}).`; }} />
      <ConfirmDialog open={flushOpen} onOpenChange={setFlushOpen} title="Flush cache" confirmLabel="Flush cache" requireReason
        consequence={<p>Removes <b>{prefix ? `all keys starting with "${prefix}"` : "every cached key"}</b>. Responses will be recomputed (slower for a short time, higher LLM usage). Active debate state kept in Redis may be lost if no prefix filter is used.</p>}
        onConfirm={async () => { const r = await adminApi.flushCache(prefix || undefined); refresh(); return `Flushed ${r.flushed} key(s) from ${r.backend} (audit ${r.audit_id.slice(0, 8)}).`; }} />
    </>
  );
}
