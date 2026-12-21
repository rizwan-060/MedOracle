import { useState } from "react";
import { FlowGraph, type FlowEdgeIn, type FlowNodeIn, type Tone } from "@/components/shared/FlowGraph";
import { Badge } from "@/components/ui/badge";
import { KV } from "@/components/shared/InspectorSheet";
import { titleCase } from "@/lib/format";
import type { ReasoningGraphDto } from "@/types";

const toneFor = (s?: string | null): Tone => (s === "supported" ? "good" : s === "conflicting" ? "bad" : s === "unresolved" || s === "provisional" ? "warn" : "default");

export function ReasoningGraph({ graph }: { graph: ReasoningGraphDto }) {
  const [sel, setSel] = useState<string | null>(null);
  const nodes: FlowNodeIn[] = graph.nodes.map((n) => ({ id: n.id, label: n.label, sub: `${titleCase(n.type)}${n.confidence != null ? ` · ${Math.round(n.confidence)}` : ""}`, tone: toneFor(n.status) }));
  const edges: FlowEdgeIn[] = graph.edges.map((e) => ({ source: e.source, target: e.target, label: e.label ?? e.relation_type, tone: e.relation_type === "contradicts" ? "bad" : "default", dashed: e.relation_type !== "supports" }));
  const node = graph.nodes.find((n) => n.id === sel);
  return (
    <div className="space-y-3">
      <div className="flex flex-wrap items-center gap-2 text-xs"><Badge variant="secondary">schema {graph.schema_version}</Badge><Badge variant={graph.graph_status === "complete" ? "success" : "warning"}>{graph.graph_status}</Badge>{graph.epistemic_doubt_score != null && <Badge variant="warning">epistemic doubt {graph.epistemic_doubt_score.toFixed(2)}</Badge>}</div>
      {graph.narrative_summary && <p className="text-sm text-muted-foreground">{graph.narrative_summary}</p>}
      <FlowGraph nodes={nodes} edges={edges} height={380} onNodeClick={setSel} />
      {node && <div className="rounded-md border p-3"><p className="mb-1 text-sm font-semibold">{node.label}</p><KV k="Type" v={titleCase(node.type)} /><KV k="Agent" v={node.agent_role ? titleCase(node.agent_role) : "—"} /><KV k="Support score" v={node.confidence ?? "—"} /><KV k="Status" v={node.status ?? "—"} /></div>}
    </div>
  );
}
