import { useMemo, useState } from "react";
import { Bar, BarChart, CartesianGrid, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { Cpu, Network, Workflow } from "lucide-react";
import { PageHeader } from "@/components/shared/PageHeader";
import { DataTable, type Column } from "@/components/shared/DataTable";
import { ChartCard, chartColors, tooltipStyle } from "@/components/shared/ChartCard";
import { FlowGraph, type FlowEdgeIn, type FlowNodeIn } from "@/components/shared/FlowGraph";
import { DegradedBanner, ExtensionNotice, ReadinessBadge } from "@/components/shared/Badges";
import { StateBadge } from "@/components/shared/StatusBadge";
import { ErrorPanel, CardsSkeleton } from "@/components/shared/QueryState";
import { Badge } from "@/components/ui/badge";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import { Switch } from "@/components/ui/switch";
import { adminApi } from "@/lib/api";
import { useAdminQuery } from "@/lib/hooks";
import { POLL } from "@/lib/constants";
import { fmtMs, fmtRelative } from "@/lib/format";
import type { RuntimeType, WorkerNode } from "@/types";

/** Real LangGraph topology from backend/app/graph/workflow.py (existing, in-process). */
const LG_NODES: FlowNodeIn[] = [
  { id: "ctx", label: "Intake context", sub: "state", tone: "muted" },
  { id: "sym", label: "SymptomAgent", sub: "parallel", tone: "info" }, { id: "hist", label: "MedicalHistoryAgent", sub: "parallel", tone: "info" }, { id: "lab", label: "LaboratoryAgent", sub: "parallel", tone: "info" },
  { id: "risk", label: "RiskPredictionAgent", sub: "fan-in", tone: "good" },
  { id: "con", label: "Contradiction detection", tone: "default" }, { id: "deb", label: "Debate (≤ 2 rounds)", tone: "default" }, { id: "rec", label: "Recalibration", tone: "default" },
  { id: "cons", label: "ConsensusAgent", sub: "resolution + safety", tone: "good" }, { id: "exp", label: "ExplainabilityAgent", sub: "reasoning graph", tone: "default" },
];
const LG_EDGES: FlowEdgeIn[] = [
  ...["sym", "hist", "lab"].map((s) => ({ source: "ctx", target: s })), ...["sym", "hist", "lab"].map((s) => ({ source: s, target: "risk" })),
  { source: "risk", target: "con" }, { source: "con", target: "deb" }, { source: "deb", target: "rec" }, { source: "rec", target: "cons" }, { source: "cons", target: "exp" },
];

/** ILLUSTRATIVE ONLY - shows what Celery / mpi4py telemetry would look like once it exists. Never presented as live. */
const SAMPLE_WORKERS: WorkerNode[] = [
  { worker_id: "celery@worker-1", runtime_type: "celery", role: "assessment", status: "busy", cpu_pct: 72, memory_mb: 910, last_heartbeat: new Date(Date.now() - 4_000).toISOString(), active_tasks: 2, retries: 1, failures: 0 },
  { worker_id: "celery@worker-2", runtime_type: "celery", role: "retraining", status: "idle", cpu_pct: 6, memory_mb: 540, last_heartbeat: new Date(Date.now() - 9_000).toISOString(), active_tasks: 0, retries: 0, failures: 0 },
  { worker_id: "mpi-rank-0", runtime_type: "mpi4py", role: "coordinator", status: "online", cpu_pct: 31, memory_mb: 1200, last_heartbeat: new Date(Date.now() - 2_000).toISOString(), active_tasks: 1, retries: 0, failures: 0 },
  { worker_id: "mpi-rank-1", runtime_type: "mpi4py", role: "monte-carlo", status: "busy", cpu_pct: 94, memory_mb: 2100, last_heartbeat: new Date(Date.now() - 3_000).toISOString(), active_tasks: 1, retries: 0, failures: 0 },
  { worker_id: "mpi-rank-2", runtime_type: "mpi4py", role: "monte-carlo", status: "failed", cpu_pct: null, memory_mb: null, last_heartbeat: new Date(Date.now() - 95_000).toISOString(), active_tasks: 0, retries: 2, failures: 1 },
];
const SAMPLE_TOPO_NODES: FlowNodeIn[] = [
  { id: "b", label: "FastAPI / Broker", sub: "coordinator", tone: "muted" },
  { id: "w1", label: "celery@worker-1", sub: "busy", tone: "info" }, { id: "w2", label: "celery@worker-2", sub: "idle", tone: "default" },
  { id: "t1", label: "Assessment job", sub: "running", tone: "info" }, { id: "t2", label: "Nightly calibration check", sub: "pending", tone: "warn" },
  { id: "r0", label: "MPI rank 0", sub: "scatter / gather", tone: "good" }, { id: "r1", label: "MPI rank 1", sub: "Monte Carlo", tone: "info" }, { id: "r2", label: "MPI rank 2", sub: "failed · stalled heartbeat", tone: "bad" },
];
const SAMPLE_TOPO_EDGES: FlowEdgeIn[] = [
  { source: "b", target: "w1" }, { source: "b", target: "w2" }, { source: "w1", target: "t1" }, { source: "w2", target: "t2" },
  { source: "b", target: "r0", dashed: true }, { source: "r0", target: "r1", dashed: true }, { source: "r0", target: "r2", dashed: true, tone: "bad" },
];

const rtLabel: Record<RuntimeType, "existing" | "planned" | "future"> = { langgraph: "existing", celery: "planned", mpi4py: "future" };

export default function ParallelMonitoringPage() {
  const q = useAdminQuery(["workers"], adminApi.workers, { poll: POLL.normal });
  const [sample, setSample] = useState(false);
  const d = q.data;
  const workers = useMemo(() => (sample ? SAMPLE_WORKERS : d?.workers ?? []), [sample, d]);
  const workerCols: Column<WorkerNode>[] = [
    { header: "Worker / rank", cell: (w) => <span className="font-mono text-xs">{w.worker_id}</span> },
    { header: "Runtime", cell: (w) => <div className="flex gap-1"><Badge variant="outline">{w.runtime_type}</Badge><ReadinessBadge kind={rtLabel[w.runtime_type]} /></div> },
    { header: "Role", cell: (w) => w.role }, { header: "Status", cell: (w) => <StateBadge value={w.status} /> },
    { header: "CPU", className: "text-right", cell: (w) => <span className="num">{w.cpu_pct === null ? "—" : `${w.cpu_pct}%`}</span> },
    { header: "Memory", className: "text-right", cell: (w) => <span className="num">{w.memory_mb === null ? "—" : `${w.memory_mb} MB`}</span> },
    { header: "Tasks", className: "text-right", cell: (w) => <span className="num">{w.active_tasks}</span> },
    { header: "Retry / fail", className: "text-right", cell: (w) => <span className="num">{w.retries} / {w.failures}</span> },
    { header: "Heartbeat", cell: (w) => <span className={w.status === "failed" ? "text-destructive" : "text-muted-foreground"}>{fmtRelative(w.last_heartbeat)}</span> },
  ];

  return (
    <>
      <PageHeader title="Parallel Processing & Distributed Workload Monitoring" description="Visualise how agent work is executed in parallel. The panel only observes — it never starts, stops or controls worker or MPI processes."
        actions={<label className="flex items-center gap-2 text-sm"><Switch checked={sample} onCheckedChange={setSample} aria-label="Show illustrative sample" />Illustrative sample</label>} />
      {q.isError ? <ErrorPanel error={q.error} onRetry={() => q.refetch()} /> : q.isLoading || !d ? <CardsSkeleton n={3} /> : (
        <div className="space-y-6">
          <div className="grid gap-4 lg:grid-cols-3">
            {[
              { icon: <Workflow />, title: "LangGraph in-process parallelism", kind: "existing" as const, body: "Specialist agents fan out in one FastAPI process, then converge at the risk node before debate and consensus.", status: "Running" },
              { icon: <Cpu />, title: "Redis + Celery worker pool", kind: "planned" as const, body: "Step 15.2. Durable background jobs with retries (long assessments, retraining, calibration checks).", status: d.celery_configured ? "Configured" : "Not deployed" },
              { icon: <Network />, title: "mpi4py compute cluster", kind: "future" as const, body: "Optional, for population-scale Monte Carlo / benchmark batches (Step 18+). Needs supervisor approval and MPI infrastructure.", status: d.mpi_configured ? "Configured" : "Unconfigured" },
            ].map((l) => (
              <Card key={l.title}><CardHeader className="flex-row items-start justify-between space-y-0"><CardTitle className="flex items-center gap-2 [&_svg]:size-4">{l.icon}{l.title}</CardTitle><ReadinessBadge kind={l.kind} /></CardHeader>
                <CardContent className="space-y-2 text-sm"><p className="text-muted-foreground">{l.body}</p><Badge variant={l.status === "Running" || l.status === "Configured" ? "success" : "secondary"}>{l.status}</Badge></CardContent></Card>
            ))}
          </div>

          {!d.celery_configured && !sample && <DegradedBanner><b>Celery is offline / not deployed and mpi4py is unconfigured.</b> Only the in-process LangGraph view below reflects the running system. Turn on <i>Illustrative sample</i> to preview the future worker views.</DegradedBanner>}
          {sample && <DegradedBanner><b>SAMPLE DATA — not live.</b> The worker table and topology below are illustrative placeholders for planned infrastructure.</DegradedBanner>}

          <Card>
            <CardHeader><div className="flex items-center justify-between"><div><CardTitle>LangGraph agent execution DAG</CardTitle><CardDescription className="mt-1">Parallel fan-out → risk fan-in → contradiction → debate → recalibration → consensus → explainability</CardDescription></div><ReadinessBadge kind="existing" /></div></CardHeader>
            <CardContent><FlowGraph nodes={LG_NODES} edges={LG_EDGES} height={380} /></CardContent>
          </Card>

          <div className="grid gap-4 xl:grid-cols-2">
            <ChartCard title="Branch durations (last run, ms)" description="Parallel branches overlap; wall-clock ≈ slowest branch" height={230}>
              <ResponsiveContainer width="100%" height="100%"><BarChart data={d.langgraph_branches} layout="vertical" margin={{ left: 70 }}>
                <CartesianGrid stroke={chartColors.grid} strokeDasharray="3 3" horizontal={false} /><XAxis type="number" tick={{ fontSize: 11, fill: chartColors.muted }} /><YAxis type="category" dataKey="name" tick={{ fontSize: 11, fill: chartColors.muted }} />
                <Tooltip contentStyle={tooltipStyle} formatter={(v) => fmtMs(Number(v))} /><Bar dataKey="duration_ms" fill={chartColors.primary} radius={[0, 4, 4, 0]} />
              </BarChart></ResponsiveContainer>
            </ChartCard>
            <ChartCard title="Parallel vs sequential execution (ms)" description="Measured pipeline time against a sequential estimate" height={230}>
              <ResponsiveContainer width="100%" height="100%"><LineChart data={d.throughput_series} margin={{ left: -8 }}>
                <CartesianGrid stroke={chartColors.grid} strokeDasharray="3 3" vertical={false} /><XAxis dataKey="t" tick={{ fontSize: 11, fill: chartColors.muted }} /><YAxis tick={{ fontSize: 11, fill: chartColors.muted }} />
                <Tooltip contentStyle={tooltipStyle} /><Legend wrapperStyle={{ fontSize: 11 }} />
                <Line type="monotone" dataKey="parallel_ms" name="Parallel" stroke={chartColors.primary} strokeWidth={2} dot={false} /><Line type="monotone" dataKey="sequential_ms" name="Sequential (est.)" stroke={chartColors.muted} strokeDasharray="5 4" strokeWidth={2} dot={false} />
              </LineChart></ResponsiveContainer>
            </ChartCard>
          </div>

          <div className="space-y-3">
            <div className="flex items-center gap-2"><h2 className="text-base font-semibold">Worker nodes & ranks</h2>{sample ? <ReadinessBadge kind="sample" /> : <ReadinessBadge kind="extension" />}</div>
            <DataTable columns={workerCols} rows={workers} rowKey={(w) => w.worker_id} emptyTitle="No workers registered" emptyDescription="Celery workers (Step 15.2) and MPI ranks will appear here once their telemetry adapters report heartbeats." />
          </div>
          {sample && (<Card><CardHeader><CardTitle>Worker-to-task topology</CardTitle><CardDescription className="mt-1">Coordinator / broker → workers or ranks → assigned subtasks (sample)</CardDescription></CardHeader><CardContent><FlowGraph nodes={SAMPLE_TOPO_NODES} edges={SAMPLE_TOPO_EDGES} height={340} /></CardContent></Card>)}
          <ExtensionNotice>Needs <code>GET /admin/workers</code> and <code>/admin/workers/jobs/&#123;job_id&#125;</code>; Celery inspection requires Step 15.2 and any mpi4py adapter requires supervisor approval (spec §12, §22).</ExtensionNotice>
        </div>
      )}
    </>
  );
}
