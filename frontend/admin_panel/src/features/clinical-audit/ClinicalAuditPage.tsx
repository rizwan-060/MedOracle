import { useState } from "react";
import { EyeOff, Lock } from "lucide-react";
import { PageHeader } from "@/components/shared/PageHeader";
import { DataTable, type Column } from "@/components/shared/DataTable";
import { InspectorSheet } from "@/components/shared/InspectorSheet";
import { ExtensionNotice, HeuristicBadge, ReadOnlyBadge } from "@/components/shared/Badges";
import { StateBadge } from "@/components/shared/StatusBadge";
import { ErrorPanel, TableSkeleton } from "@/components/shared/QueryState";
import { ReasoningGraph } from "@/features/clinical-audit/ReasoningGraph";
import { Badge } from "@/components/ui/badge";
import { Card, CardContent } from "@/components/ui/card";
import { Select } from "@/components/ui/input";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { adminApi } from "@/lib/api";
import { useAdminQuery } from "@/lib/hooks";
import { PAGE_SIZE } from "@/lib/constants";
import { fmtRelative, titleCase } from "@/lib/format";
import type { FlaggedSession } from "@/types";

const flagVariant = { safety_override: "destructive", minority_dissent: "warning", unresolved_divergence: "warning", high_epistemic_doubt: "info" } as const;

function AuditInspector({ id }: { id: string }) {
  const q = useAdminQuery(["session-audit", id], () => adminApi.sessionAudit(id));
  if (q.isError) return <ErrorPanel error={q.error} onRetry={() => q.refetch()} />;
  if (q.isLoading || !q.data) return <TableSkeleton rows={5} />;
  const a = q.data;
  return (
    <div className="space-y-4">
      <div className="flex flex-wrap items-center gap-2"><Badge variant="secondary" className="num"><EyeOff className="size-3" />{a.patient_ref}</Badge><ReadOnlyBadge /><span className="text-xs text-muted-foreground">Pseudonymous reference — identity cannot be revealed here.</span></div>
      <Tabs defaultValue="verdict">
        <TabsList><TabsTrigger value="verdict">Verdict</TabsTrigger><TabsTrigger value="agents">Agents</TabsTrigger><TabsTrigger value="debate">Debate</TabsTrigger><TabsTrigger value="graph">Reasoning graph</TabsTrigger></TabsList>

        <TabsContent value="verdict" className="space-y-3">
          {a.consensus_verdict ? (<>
            <div className="flex items-center gap-2"><span className="text-sm text-muted-foreground">Outcome</span><StateBadge value={a.consensus_verdict.overall_outcome.toLowerCase()} /><span className="font-mono text-xs">{a.consensus_verdict.overall_outcome}</span></div>
            <p className="text-sm">{a.consensus_verdict.summary}</p>
            {a.consensus_verdict.safety_warnings.length > 0 && <div className="space-y-2">{a.consensus_verdict.safety_warnings.map((w) => (
              <div key={w.condition_name} className="flex items-center justify-between rounded-md border border-destructive/40 bg-destructive/10 px-3 py-2 text-sm"><span>{w.condition_name}</span><StateBadge value={w.level} /></div>))}</div>}
          </>) : <p className="text-sm text-muted-foreground">No consensus verdict persisted for this session.</p>}
          <p className="flex items-center gap-1.5 text-xs text-muted-foreground"><Lock className="size-3" />Administrators cannot edit, suppress or overwrite agent findings, verdicts or safety warnings.</p>
        </TabsContent>

        <TabsContent value="agents" className="space-y-3">
          {a.agent_outputs.length === 0 ? (
            <p className="text-sm text-muted-foreground">No agent outputs recorded for this session.</p>
          ) : a.agent_outputs.map((o) => (
            <Card key={o.id}><CardContent className="space-y-2 p-4 text-sm">
              <div className="flex items-center justify-between"><span className="font-semibold">{titleCase(o.agent_role)}</span><span className="num text-xs">confidence <b>{o.confidence}</b>/100 · round {o.round_number ?? "—"}</span></div>
              <p>{o.findings}</p>
              {o.evidence.length > 0 && <div className="flex flex-wrap gap-1">{o.evidence.map((e) => <Badge key={e} variant="outline" className="font-mono text-[10px]">{e}</Badge>)}</div>}
              {o.challenges.length > 0 && <ul className="list-disc pl-5 text-xs text-warning">{o.challenges.map((c) => <li key={c}>{c}</li>)}</ul>}
            </CardContent></Card>
          ))}
        </TabsContent>

        <TabsContent value="debate">
          {a.debate_events.length === 0 ? (
            <p className="text-sm text-muted-foreground">No debate events recorded for this session.</p>
          ) : (
            <ol className="relative space-y-4 border-l pl-5">
              {a.debate_events.map((e) => (
                <li key={e.sequence_number}>
                  <span className="absolute -left-[5px] mt-1.5 size-2.5 rounded-full bg-primary" />
                  <div className="flex flex-wrap items-center gap-2 text-xs"><span className="num text-muted-foreground">#{e.sequence_number}</span><span className="font-mono">{e.event_type}</span>{e.round_number != null && <Badge variant="outline">round {e.round_number}</Badge>}<StateBadge value={e.status} /></div>
                  <p className="mt-1 text-sm">{e.summary}</p>
                  <p className="text-xs text-muted-foreground">{e.agent_role ? titleCase(e.agent_role) : "system"}{e.target_agent_role ? ` → ${titleCase(e.target_agent_role)}` : ""} · {fmtRelative(e.created_at)}</p>
                </li>
              ))}
            </ol>
          )}
        </TabsContent>

        <TabsContent value="graph">{a.reasoning_graph ? <ReasoningGraph graph={a.reasoning_graph} /> : <p className="text-sm text-muted-foreground">No reasoning graph stored for this session.</p>}</TabsContent>
      </Tabs>
    </div>
  );
}

export default function ClinicalAuditPage() {
  const [flag, setFlag] = useState(""); const [offset, setOffset] = useState(0); const [sel, setSel] = useState<string | null>(null);
  const params = { flag, limit: PAGE_SIZE, offset };
  const q = useAdminQuery(["flagged", params], () => adminApi.flaggedSessions(params));
  const cols: Column<FlaggedSession>[] = [
    { header: "Patient ref", cell: (s) => <span className="num text-xs">{s.patient_ref}</span> },
    { header: "Flags", cell: (s) => <div className="flex flex-wrap gap-1">{s.flags.map((f) => <Badge key={f} variant={flagVariant[f]}>{titleCase(f)}</Badge>)}</div> },
    { header: "Urgency", cell: (s) => <StateBadge value={s.urgency_level} /> },
    { header: "Consensus", className: "text-right", cell: (s) => <span className="num">{s.consensus_score ?? "—"}</span> },
    { header: "Doubt", className: "text-right", cell: (s) => <span className="num">{s.epistemic_doubt_score.toFixed(2)}</span> },
    { header: "Rounds", className: "text-right", cell: (s) => <span className="num">{s.debate_rounds_count}</span> },
    { header: "Status", cell: (s) => <StateBadge value={s.status} /> },
    { header: "When", cell: (s) => <span className="text-muted-foreground">{fmtRelative(s.created_at)}</span> },
  ];
  return (
    <>
      <PageHeader title="Debate, Consensus & Clinical Safety Audit" description="Review sessions flagged for minority dissent, unresolved divergence, high epistemic doubt or an active safety override. Patient identities are pseudonymous and clinical outputs are read-only."
        actions={<><ReadOnlyBadge /><HeuristicBadge /></>} />
      <div className="mb-4 flex items-center gap-2">
        <Select aria-label="Flag filter" value={flag} onChange={(e) => { setFlag(e.target.value); setOffset(0); }}>
          <option value="">All flags</option><option value="safety_override">Safety override</option><option value="minority_dissent">Minority dissent</option><option value="unresolved_divergence">Unresolved divergence</option><option value="high_epistemic_doubt">High epistemic doubt</option>
        </Select>
        <span className="flex items-center gap-1.5 text-xs text-muted-foreground"><EyeOff className="size-3.5" />No names, emails or identity-reveal controls</span>
      </div>
      <DataTable columns={cols} rows={q.data?.items} rowKey={(s) => s.session_id} loading={q.isLoading} error={q.error} onRetry={() => q.refetch()} onRowClick={(s) => setSel(s.session_id)} onReset={() => { setFlag(""); setOffset(0); }}
        emptyTitle="No flagged sessions" emptyDescription="Nothing currently needs clinical-governance review."
        page={q.data ? { offset, limit: PAGE_SIZE, total: q.data.total, onChange: setOffset } : undefined} />
      <div className="mt-4"><ExtensionNotice>Requires pseudonymous <code>GET /admin/sessions/flagged</code> and <code>/admin/sessions/&#123;id&#125;/audit</code>. Existing <code>/analysis/&#123;id&#125;/reasoning-graph</code> and <code>/consensus/&#123;id&#125;/transcript</code> are user-scoped and cannot be used cross-patient.</ExtensionNotice></div>
      <InspectorSheet wide open={!!sel} onOpenChange={(o) => !o && setSel(null)} title="Session audit" description="Debate transcript, agent outputs, reasoning graph and final verdict">{sel && <AuditInspector id={sel} />}</InspectorSheet>
    </>
  );
}
