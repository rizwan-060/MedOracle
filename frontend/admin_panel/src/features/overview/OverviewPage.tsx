import { Activity, AlertOctagon, Cpu, Database, HardDrive, Layers, ServerCog, ShieldAlert, Timer, Workflow } from "lucide-react";
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { Link } from "react-router-dom";
import { PageHeader } from "@/components/shared/PageHeader";
import { KpiCard } from "@/components/shared/KpiCard";
import { ServiceBadge } from "@/components/shared/StatusBadge";
import { ChartCard, chartColors, tooltipStyle } from "@/components/shared/ChartCard";
import { DegradedBanner, ReadinessBadge } from "@/components/shared/Badges";
import { CardsSkeleton, ErrorPanel } from "@/components/shared/QueryState";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Table, TBody, TD, TH, THead, TR } from "@/components/ui/table";
import { adminApi } from "@/lib/api";
import { useAdminQuery } from "@/lib/hooks";
import { POLL } from "@/lib/constants";
import { fmtNum, fmtPct, fmtRelative, titleCase } from "@/lib/format";
import { StateBadge } from "@/components/shared/StatusBadge";

export default function OverviewPage() {
  const q = useAdminQuery(["overview"], adminApi.overview, { poll: POLL.normal });
  const d = q.data;

  return (
    <>
      <PageHeader title="Operations Overview" description="Live health of the API, database, cache, AI agents and LLM providers. Refreshes automatically." />
      {q.isError ? <ErrorPanel error={q.error} onRetry={() => q.refetch()} /> : q.isLoading || !d ? <CardsSkeleton n={8} /> : (
        <div className="space-y-6">
          {d.redis_status === "degraded" && <DegradedBanner><b>Redis is running in <code>InMemoryCacheBackend</code> fallback.</b> Caches and debate stores are per-process and reset on restart.</DegradedBanner>}
          {d.celery_workers === null && <DegradedBanner><b>Celery workers are offline / not deployed.</b> Background work currently runs through FastAPI <code>BackgroundTasks</code> (queue planned in Step 15.2).</DegradedBanner>}

          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            <KpiCard label="API" icon={<ServerCog />} value={<ServiceBadge status={d.api_status} />} hint={`v${d.app_version} · ${d.environment}`} />
            <KpiCard label="PostgreSQL" icon={<Database />} value={<ServiceBadge status={d.db_status} />} hint={<Link className="underline" to="/system/health">Integrity & migrations</Link>} />
            <KpiCard label="Redis / cache" icon={<HardDrive />} value={<ServiceBadge status={d.redis_status} />} hint="Cache & debate session store" />
            <KpiCard label="Celery workers" icon={<Cpu />} value={d.celery_workers ? `${d.celery_workers.online}/${d.celery_workers.total}` : "—"} hint={d.celery_workers ? "online / registered" : <ReadinessBadge kind="planned" />} />
            <KpiCard label="Active sessions" icon={<Activity />} value={fmtNum(d.active_sessions)} hint="analysis_sessions running" />
            <KpiCard label="Stuck sessions" icon={<Timer />} value={fmtNum(d.stuck_sessions)} tone={d.stuck_sessions ? "warn" : "good"} hint={<Link className="underline" to="/system/health">Review & recover</Link>} />
            <KpiCard label="Flagged for audit" icon={<ShieldAlert />} value={fmtNum(d.flagged_sessions)} tone={d.flagged_sessions ? "warn" : "good"} hint={<Link className="underline" to="/clinical/audit">Open audit queue</Link>} />
            <KpiCard label="LLM errors / fallback" icon={<AlertOctagon />} value={`${fmtPct(d.llm_error_rate)} / ${fmtPct(d.llm_fallback_rate)}`} hint={<Link className="underline" to="/telemetry">Telemetry</Link>} />
          </div>

          <div className="grid gap-4 xl:grid-cols-3">
            <div className="xl:col-span-2">
              <ChartCard title="Requests & errors (24 h)" description="Request volume with error overlay" height={240}>
                <ResponsiveContainer width="100%" height="100%" minWidth={0} minHeight={180}>
                  <AreaChart data={d.request_series} margin={{ left: -16, right: 8, top: 4 }}>
                    <CartesianGrid stroke={chartColors.grid} strokeDasharray="3 3" vertical={false} />
                    <XAxis dataKey="t" tick={{ fontSize: 11, fill: chartColors.muted }} tickLine={false} interval={3} />
                    <YAxis tick={{ fontSize: 11, fill: chartColors.muted }} tickLine={false} axisLine={false} />
                    <Tooltip contentStyle={tooltipStyle} />
                    <Area type="monotone" dataKey="requests" stroke={chartColors.primary} fill={chartColors.primary} fillOpacity={0.18} name="Requests" />
                    <Area type="monotone" dataKey="errors" stroke={chartColors.destructive} fill={chartColors.destructive} fillOpacity={0.25} name="Errors" />
                  </AreaChart>
                </ResponsiveContainer>
              </ChartCard>
            </div>
            <Card>
              <CardHeader><CardTitle className="flex items-center gap-2"><Layers className="size-4" />Parallel-processing overview</CardTitle></CardHeader>
              <CardContent className="space-y-3 text-sm">
                {[["LangGraph in-process agent parallelism", "existing"], ["Redis + Celery worker pool", "planned"], ["Optional mpi4py compute cluster", "future"]].map(([l, k]) => (
                  <div key={l} className="flex items-center justify-between gap-2"><span>{l}</span><ReadinessBadge kind={k as "existing" | "planned" | "future"} /></div>
                ))}
                <Link to="/system/parallel" className="inline-flex items-center gap-1 pt-1 text-xs text-primary underline"><Workflow className="size-3.5" />Open topology</Link>
              </CardContent>
            </Card>
          </div>

          <div className="grid gap-4 xl:grid-cols-2">
            <Card>
              <CardHeader><CardTitle>AI agent execution summary</CardTitle></CardHeader>
              <CardContent className="px-0">
                {d.agent_summary.length === 0 ? <p className="px-5 text-sm text-muted-foreground">No agent execution metrics recorded yet.</p> : (
                  <Table>
                    <THead><TR className="hover:bg-transparent"><TH>Agent</TH><TH className="text-right">Runs</TH><TH className="text-right">Avg confidence</TH><TH className="text-right">Failures</TH></TR></THead>
                    <TBody>{d.agent_summary.map((a) => (
                      <TR key={a.agent}><TD className="font-medium">{titleCase(a.agent)}</TD><TD className="num text-right">{fmtNum(a.runs)}</TD><TD className="num text-right">{a.avg_confidence}</TD><TD className="num text-right">{a.failures}</TD></TR>
                    ))}</TBody>
                  </Table>
                )}
              </CardContent>
            </Card>
            <Card>
              <CardHeader className="flex-row items-center justify-between space-y-0"><CardTitle>Recent audit events</CardTitle><Link to="/telemetry" className="text-xs text-primary underline">View all</Link></CardHeader>
              <CardContent className="px-0">
                {d.recent_audit.length === 0 ? <p className="px-5 text-sm text-muted-foreground">No audit events yet.</p> : (
                  <Table>
                    <THead><TR className="hover:bg-transparent"><TH>When</TH><TH>Action</TH><TH>Outcome</TH></TR></THead>
                    <TBody>{d.recent_audit.map((l) => (
                      <TR key={l.id}><TD className="num whitespace-nowrap text-muted-foreground">{fmtRelative(l.created_at)}</TD><TD><span className="font-mono text-xs">{l.action}</span><div className="text-xs text-muted-foreground">{l.detail}</div></TD><TD><StateBadge value={l.outcome} /></TD></TR>
                    ))}</TBody>
                  </Table>
                )}
              </CardContent>
            </Card>
          </div>
        </div>
      )}
    </>
  );
}
