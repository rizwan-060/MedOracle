import { useState } from "react";
import { Bar, BarChart, CartesianGrid, Legend, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { AlertTriangle } from "lucide-react";
import { PageHeader } from "@/components/shared/PageHeader";
import { DataTable, type Column } from "@/components/shared/DataTable";
import { ChartCard, chartColors, tooltipStyle } from "@/components/shared/ChartCard";
import { InspectorSheet, KV } from "@/components/shared/InspectorSheet";
import { ExtensionNotice, HeuristicBadge, ReadOnlyBadge } from "@/components/shared/Badges";
import { StateBadge } from "@/components/shared/StatusBadge";
import { ErrorPanel, CardsSkeleton } from "@/components/shared/QueryState";
import { Badge } from "@/components/ui/badge";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { adminApi } from "@/lib/api";
import { useAdminQuery } from "@/lib/hooks";
import { fmtRelative, titleCase } from "@/lib/format";
import type { CounterfactualRow, ForecastRow } from "@/types";

const HZ = [30, 180, 365] as const;
const hzColor = { 30: chartColors.info, 180: chartColors.warning, 365: chartColors.destructive } as const;

export default function ForecastingPage() {
  const traj = useAdminQuery(["trajectory"], adminApi.trajectory);
  const cf = useAdminQuery(["counterfactuals"], adminApi.counterfactuals);
  const [fSel, setFSel] = useState<ForecastRow | null>(null);

  const forecastCols: Column<ForecastRow>[] = [
    { header: "Patient ref", cell: (f) => <span className="num text-xs">{f.patient_ref}</span> },
    { header: "Domain", cell: (f) => titleCase(f.disease_domain) },
    { header: "Direction", cell: (f) => <StateBadge value={f.overall_direction} /> },
    { header: "Now %", className: "text-right", cell: (f) => <span className="num">{f.current_risk_percent ?? "—"}</span> },
    ...HZ.map((h) => ({ header: `${h} d %`, className: "text-right", cell: (f: ForecastRow) => { const x = f.horizons.find((k) => k.horizon_days === h); return <span className="num">{x ? `${x.risk_percent} (${x.lower}–${x.upper})` : "—"}</span>; } })),
    { header: "Doubt", className: "text-right", cell: (f) => <span className="num">{f.epistemic_doubt_score.toFixed(2)}</span> },
    { header: "Observed", cell: (f) => <Badge variant={f.has_observation ? "success" : "secondary"}>{f.has_observation ? "paired" : "pending"}</Badge> },
  ];
  const cfCols: Column<CounterfactualRow>[] = [
    { header: "Patient ref", cell: (c) => <span className="num text-xs">{c.patient_ref}</span> },
    { header: "Interventions", cell: (c) => <div className="flex flex-wrap gap-1">{c.interventions.map((i) => <Badge key={i} variant={c.unsupported_interventions.includes(i) ? "warning" : "outline"}>{titleCase(i)}</Badge>)}</div> },
    { header: "Status", cell: (c) => <StateBadge value={c.status} /> },
    { header: "Provenance", cell: (c) => <span className="text-xs text-muted-foreground">{c.provenance}</span> },
    { header: "Validation", cell: () => <HeuristicBadge /> },
    { header: "Created", cell: (c) => <span className="text-muted-foreground">{fmtRelative(c.created_at)}</span> },
  ];

  // reshape for charts dynamically from API payload
  const binCount = traj.data
    ? Math.max(0, ...HZ.map((h) => traj.data!.calibration.filter((c) => c.horizon_days === h).length))
    : 0;
  const calib = traj.data
    ? Array.from({ length: binCount }, (_, i) => ({
        bin: `bin ${i + 1}`,
        ...Object.fromEntries(
          HZ.flatMap((h) => {
            const p = traj.data!.calibration.filter((c) => c.horizon_days === h)[i];
            return p ? [[`pred${h}`, +(p.predicted_mean * 100).toFixed(1)], [`obs${h}`, +(p.observed_rate * 100).toFixed(1)]] : [];
          }),
        ),
      }))
    : [];
  const drift = traj.data
    ? Array.from(new Set(traj.data.drift.map((d) => d.month)))
        .sort()
        .map((m) => ({
          month: m,
          ...Object.fromEntries(HZ.map((h) => [`h${h}`, traj.data!.drift.find((d) => d.month === m && d.horizon_days === h)?.brier])),
        }))
    : [];

  return (
    <>
      <PageHeader title="Disease Trajectory & Counterfactual Oversight" description="Strictly read-only monitoring of forecasts, outcome pairing, calibration drift and what-if scenarios. Admins cannot alter patient forecasts or risk outputs." actions={<><ReadOnlyBadge /><HeuristicBadge /></>} />
      <div className="mb-4 flex items-start gap-2 rounded-md border border-warning/50 bg-warning/10 px-3 py-2 text-sm"><AlertTriangle className="mt-0.5 size-4 shrink-0 text-warning" />Counterfactual projections are literature-informed heuristics and are <b className="mx-1">not clinically validated</b>.</div>
      <Tabs defaultValue="forecasts">
        <TabsList><TabsTrigger value="forecasts">Forecasts</TabsTrigger><TabsTrigger value="calibration">Calibration & drift</TabsTrigger><TabsTrigger value="counterfactuals">Counterfactuals</TabsTrigger></TabsList>

        <TabsContent value="forecasts">
          <DataTable columns={forecastCols} rows={traj.data?.forecasts} rowKey={(f) => f.id} loading={traj.isLoading} error={traj.error} onRetry={() => traj.refetch()} onRowClick={setFSel} emptyTitle="No forecasts stored yet" />
        </TabsContent>

        <TabsContent value="calibration">
          {traj.isError ? <ErrorPanel error={traj.error} onRetry={() => traj.refetch()} /> : traj.isLoading ? <CardsSkeleton n={2} /> : calib.length === 0 && drift.length === 0 ? (
            <div className="rounded-md border border-dashed p-8 text-center text-sm text-muted-foreground">No calibration or drift metrics recorded yet.</div>
          ) : (
            <div className="grid gap-4 xl:grid-cols-2">
              <ChartCard title="Predicted vs observed (%)" description="Per horizon; closer pairs mean better calibration">
                <ResponsiveContainer width="100%" height="100%" minWidth={0} minHeight={180}><BarChart data={calib} margin={{ left: -12 }}>
                  <CartesianGrid stroke={chartColors.grid} strokeDasharray="3 3" vertical={false} /><XAxis dataKey="bin" tick={{ fontSize: 11, fill: chartColors.muted }} /><YAxis tick={{ fontSize: 11, fill: chartColors.muted }} />
                  <Tooltip contentStyle={tooltipStyle} /><Legend wrapperStyle={{ fontSize: 11 }} />
                  {HZ.flatMap((h) => [<Bar key={`p${h}`} dataKey={`pred${h}`} name={`Predicted ${h}d`} fill={hzColor[h]} fillOpacity={0.45} />, <Bar key={`o${h}`} dataKey={`obs${h}`} name={`Observed ${h}d`} fill={hzColor[h]} />])}
                </BarChart></ResponsiveContainer>
              </ChartCard>
              <ChartCard title="Calibration drift (Brier score)" description="Lower is better; a rising line signals drift">
                <ResponsiveContainer width="100%" height="100%" minWidth={0} minHeight={180}><LineChart data={drift} margin={{ left: -12 }}>
                  <CartesianGrid stroke={chartColors.grid} strokeDasharray="3 3" vertical={false} /><XAxis dataKey="month" tick={{ fontSize: 11, fill: chartColors.muted }} /><YAxis tick={{ fontSize: 11, fill: chartColors.muted }} domain={[0, "auto"]} />
                  <Tooltip contentStyle={tooltipStyle} /><Legend wrapperStyle={{ fontSize: 11 }} />
                  {HZ.map((h) => <Line key={h} type="monotone" dataKey={`h${h}`} name={`${h} d`} stroke={hzColor[h]} strokeWidth={2} dot={false} />)}
                </LineChart></ResponsiveContainer>
              </ChartCard>
            </div>
          )}
        </TabsContent>

        <TabsContent value="counterfactuals" className="space-y-4">
          <DataTable columns={cfCols} rows={cf.data?.counterfactuals} rowKey={(c) => c.id} loading={cf.isLoading} error={cf.error} onRetry={() => cf.refetch()} emptyTitle="No counterfactual scenarios yet" />
          {cf.data && cf.data.unsupported_intervention_counts.length > 0 && (
            <ChartCard title="Unsupported intervention requests" description="Interventions users asked for that the simulator cannot model" height={180}>
              <ResponsiveContainer width="100%" height="100%" minWidth={0} minHeight={180}><BarChart data={cf.data.unsupported_intervention_counts} layout="vertical" margin={{ left: 40 }}>
                <CartesianGrid stroke={chartColors.grid} strokeDasharray="3 3" horizontal={false} /><XAxis type="number" tick={{ fontSize: 11, fill: chartColors.muted }} /><YAxis type="category" dataKey="intervention" tick={{ fontSize: 11, fill: chartColors.muted }} />
                <Tooltip contentStyle={tooltipStyle} /><Bar dataKey="count" fill={chartColors.warning} radius={[0, 4, 4, 0]} />
              </BarChart></ResponsiveContainer>
            </ChartCard>
          )}
        </TabsContent>
      </Tabs>
      <div className="mt-4"><ExtensionNotice>Requires <code>GET /admin/trajectory/calibration</code> and <code>/admin/counterfactuals/summary</code> (cross-patient, pseudonymous). Existing endpoints are user-scoped.</ExtensionNotice></div>
      <InspectorSheet open={!!fSel} onOpenChange={(o) => !o && setFSel(null)} title="Forecast detail" description={fSel ? `${fSel.patient_ref} · ${fSel.model_version}` : ""}>
        {fSel && <div><KV k="Domain" v={titleCase(fSel.disease_domain)} /><KV k="Direction" v={fSel.overall_direction} /><KV k="Current risk" v={`${fSel.current_risk_percent ?? "—"} %`} /><KV k="Epistemic doubt" v={fSel.epistemic_doubt_score.toFixed(2)} />
          {fSel.horizons.map((h) => <KV key={h.horizon_days} k={`${h.horizon_days}-day risk`} v={`${h.risk_percent}% (${h.lower}–${h.upper})`} />)}</div>}
      </InspectorSheet>
    </>
  );
}
