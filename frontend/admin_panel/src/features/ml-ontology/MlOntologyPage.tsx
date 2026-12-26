import { useState } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { Check, RefreshCcw, X } from "lucide-react";
import { PageHeader } from "@/components/shared/PageHeader";
import { DataTable, type Column } from "@/components/shared/DataTable";
import { KpiCard } from "@/components/shared/KpiCard";
import { ConfirmDialog } from "@/components/shared/ConfirmDialog";
import { ExtensionNotice, ReadinessBadge } from "@/components/shared/Badges";
import { StateBadge } from "@/components/shared/StatusBadge";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Select } from "@/components/ui/input";
import { Tabs, TabsContent, TabsList, TabsTrigger } from "@/components/ui/tabs";
import { adminApi, errorMessage, isNotImplemented } from "@/lib/api";
import { useAdminQuery } from "@/lib/hooks";
import { fmtDateTime, fmtNum, fmtRelative, titleCase } from "@/lib/format";
import type { FeedbackDto, TrainedModelDto, UnmappedPhraseItem } from "@/types";

export default function MlOntologyPage() {
  const qc = useQueryClient();
  const models = useAdminQuery(["ml-models"], adminApi.mlModels);
  const feedback = useAdminQuery(["ml-feedback"], adminApi.mlFeedback);
  const onto = useAdminQuery(["ontology"], adminApi.ontology);
  const unmapped = useAdminQuery(["unmapped"], adminApi.unmapped);
  const [retrain, setRetrain] = useState<string | null>(null);
  const [choice, setChoice] = useState<Record<string, string>>({});

  const refreshNlp = () => { qc.invalidateQueries({ queryKey: ["ontology"] }); qc.invalidateQueries({ queryKey: ["unmapped"] }); qc.invalidateQueries({ queryKey: ["audit-logs"] }); };
  const approve = useMutation({
    mutationFn: (v: { phrase: string; canonical: string }) => adminApi.approveMapping({ phrase: v.phrase, canonical_symptom: v.canonical, clinical_notes: "Approved via admin console" }),
    onSuccess: () => { toast.success("Synonym mapping approved and added to the ontology."); refreshNlp(); }, onError: (e) => toast.error(errorMessage(e)),
  });
  const reject = useMutation({
    mutationFn: (phrase: string) => adminApi.rejectPhrase(phrase),
    onSuccess: () => { toast.success("Phrase rejected."); refreshNlp(); }, onError: (e) => toast.error(isNotImplemented(e) ? "Rejecting phrases requires a backend extension." : errorMessage(e)),
  });

  const modelCols: Column<TrainedModelDto>[] = [
    { header: "Model", cell: (m) => <div><div className="font-medium">{m.name}</div><div className="text-xs text-muted-foreground">{m.algorithm} · {m.version}</div></div> },
    { header: "Target", cell: (m) => titleCase(m.target_disease) },
    { header: "Dataset provenance", cell: (m) => <span className="text-xs">{m.dataset_source}</span> },
    { header: "Metrics", cell: (m) => <div className="flex flex-wrap gap-1">{Object.entries(m.metrics).map(([k, v]) => <Badge key={k} variant="outline" className="num">{k}: {v}</Badge>)}</div> },
    { header: "Serving", cell: (m) => <Badge variant={m.is_active ? "success" : "secondary"}>{m.is_active ? "Active" : "Inactive"}</Badge> },
    { header: "Trained", cell: (m) => <span className="text-muted-foreground">{fmtDateTime(m.created_at)}</span> },
    { header: "", cell: (m) => <Button size="sm" variant="outline" onClick={() => setRetrain(m.name)}><RefreshCcw />Retrain</Button> },
  ];
  const fbCols: Column<FeedbackDto>[] = [
    { header: "Target", cell: (f) => titleCase(f.target) }, { header: "Label", cell: (f) => <StateBadge value={f.label} /> },
    { header: "Review status", cell: (f) => <StateBadge value={f.status} /> }, { header: "Submitted", cell: (f) => <span className="text-muted-foreground">{fmtRelative(f.created_at)}</span> },
  ];
  const upCols: Column<UnmappedPhraseItem>[] = [
    { header: "Unmapped phrase", cell: (u) => <span className="font-medium">“{u.phrase}”</span> },
    { header: "Seen", className: "text-right", cell: (u) => <span className="num">{u.occurrence_count}×</span> },
    { header: "Last seen", cell: (u) => <span className="text-muted-foreground">{fmtRelative(u.last_seen)}</span> },
    { header: "Map to canonical symptom", cell: (u) => (
      <Select aria-label={`Canonical symptom for ${u.phrase}`} className="w-52" value={choice[u.phrase] ?? u.suggested_matches[0]?.canonical_symptom ?? ""} onChange={(e) => setChoice((c) => ({ ...c, [u.phrase]: e.target.value }))}>
        <option value="">Select…</option>
        {u.suggested_matches.map((s) => <option key={s.canonical_symptom} value={s.canonical_symptom}>{s.canonical_symptom} ({Math.round(s.similarity_score * 100)}%)</option>)}
        {onto.data?.canonical_symptoms.filter((c) => !u.suggested_matches.some((s) => s.canonical_symptom === c)).map((c) => <option key={c} value={c}>{c}</option>)}
      </Select>) },
    { header: "Decision", cell: (u) => { const target = choice[u.phrase] ?? u.suggested_matches[0]?.canonical_symptom ?? ""; return (
      <div className="flex gap-1"><Button size="sm" disabled={!target || approve.isPending} onClick={() => approve.mutate({ phrase: u.phrase, canonical: target })}><Check />Approve</Button>
        <Button size="sm" variant="outline" disabled={reject.isPending} onClick={() => reject.mutate(u.phrase)}><X />Reject</Button></div>); } },
  ];

  return (
    <>
      <PageHeader title="ML Model Registry & NLP Ontology" description="Governance view of trained models, clinician feedback and the symptom ontology. Model switching and retraining are backend-gated." />
      <Tabs defaultValue="models">
        <TabsList><TabsTrigger value="models">Models</TabsTrigger><TabsTrigger value="feedback">Feedback queue</TabsTrigger><TabsTrigger value="ontology">Ontology</TabsTrigger><TabsTrigger value="unmapped">Unmapped phrases</TabsTrigger></TabsList>
        <TabsContent value="models" className="space-y-3">
          <div className="flex items-center gap-2"><ReadinessBadge kind="extension" /><span className="text-xs text-muted-foreground">Registry read (<code>/admin/ml/models</code>) and retrain trigger (<code>/admin/ml/retrain</code>) need backend extension.</span></div>
          <DataTable columns={modelCols} rows={models.data} rowKey={(m) => m.id} loading={models.isLoading} error={models.error} onRetry={() => models.refetch()} emptyTitle="No trained models registered" />
        </TabsContent>
        <TabsContent value="feedback" className="space-y-3">
          <div className="flex items-center gap-2"><ReadinessBadge kind="extension" /><span className="text-xs text-muted-foreground">Feedback queue (<code>GET /admin/ml/feedback</code>) needs backend extension.</span></div>
          <DataTable columns={fbCols} rows={feedback.data} rowKey={(f) => f.id} loading={feedback.isLoading} error={feedback.error} onRetry={() => feedback.refetch()} emptyTitle="No diagnostic feedback submitted" />
        </TabsContent>
        <TabsContent value="ontology" className="space-y-4">
          <div className="grid gap-4 sm:grid-cols-3">
            <KpiCard label="Canonical symptoms" value={fmtNum(onto.data?.total_canonical_symptoms)} loading={onto.isLoading} hint={<ReadinessBadge kind="existing" />} />
            <KpiCard label="Static synonyms" value={fmtNum(onto.data?.total_synonyms)} loading={onto.isLoading} />
            <KpiCard label="Dynamic synonyms" value={fmtNum(onto.data?.total_dynamic_synonyms)} loading={onto.isLoading} />
          </div>
          <DataTable columns={[{ header: "Learned phrase", cell: ([p]: [string, string]) => <span className="font-medium">“{p}”</span> }, { header: "Canonical symptom", cell: ([, c]: [string, string]) => <Badge variant="outline" className="font-mono">{c}</Badge> }]}
            rows={onto.data ? Object.entries(onto.data.dynamic_synonyms) : undefined} rowKey={([p]) => p} loading={onto.isLoading} error={onto.error} onRetry={() => onto.refetch()} emptyTitle="No dynamic synonyms learned yet" />
        </TabsContent>
        <TabsContent value="unmapped" className="space-y-3">
          <div className="flex items-center gap-2"><ReadinessBadge kind="existing" /><span className="text-xs text-muted-foreground">Approve uses existing <code>POST /nlp/expand-ontology</code>; reject needs a backend extension.</span></div>
          <DataTable columns={upCols} rows={unmapped.data?.unmapped_phrases} rowKey={(u) => u.phrase} loading={unmapped.isLoading} error={unmapped.error} onRetry={() => unmapped.refetch()} emptyTitle="No unmapped phrases pending review" />
        </TabsContent>
      </Tabs>
      <div className="mt-4"><ExtensionNotice>Model switching and automatic retraining are never executed from the browser; they require authorization on the backend and are marked CLI-only until approved (spec §22, question 3).</ExtensionNotice></div>
      <ConfirmDialog open={!!retrain} onOpenChange={(o) => !o && setRetrain(null)} title="Request model retraining" confirmLabel="Request retraining" requireReason
        consequence={<><p>Queues a <b>gated</b> retraining job for <b>{retrain}</b>. The current active model keeps serving until the new model passes the promotion gate.</p><p>Retraining on small clinical datasets can shift behaviour — results require clinical review before use.</p></>}
        onConfirm={async () => { if (retrain) { const r = await adminApi.retrain(retrain); qc.invalidateQueries({ queryKey: ["ml-models"] }); qc.invalidateQueries({ queryKey: ["audit-logs"] }); return `Retraining requested for ${retrain} (audit ${r.audit_id.slice(0, 8)}).`; } }} />
    </>
  );
}
