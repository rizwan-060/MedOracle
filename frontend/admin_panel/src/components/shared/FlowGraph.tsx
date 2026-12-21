import { useMemo } from "react";
import { Background, Controls, MarkerType, MiniMap, ReactFlow, type Edge, type Node } from "@xyflow/react";
import "@xyflow/react/dist/style.css";

export type Tone = "default" | "good" | "warn" | "bad" | "info" | "muted";
export interface FlowNodeIn { id: string; label: string; sub?: string; tone?: Tone }
export interface FlowEdgeIn { source: string; target: string; label?: string; dashed?: boolean; tone?: "default" | "bad" }

const toneStyle: Record<Tone, { bg: string; border: string }> = {
  default: { bg: "hsl(var(--card))", border: "hsl(var(--border))" },
  good: { bg: "hsl(var(--success) / 0.12)", border: "hsl(var(--success))" },
  warn: { bg: "hsl(var(--warning) / 0.14)", border: "hsl(var(--warning))" },
  bad: { bg: "hsl(var(--destructive) / 0.12)", border: "hsl(var(--destructive))" },
  info: { bg: "hsl(var(--info) / 0.12)", border: "hsl(var(--info))" },
  muted: { bg: "hsl(var(--muted))", border: "hsl(var(--border))" },
};

/** Longest-path layered layout (graphs are DAGs). Avoids an extra layout dependency. */
function layout(nodes: FlowNodeIn[], edges: FlowEdgeIn[]) {
  const level = new Map<string, number>(nodes.map((n) => [n.id, 0]));
  for (let pass = 0; pass < nodes.length; pass++) {
    let changed = false;
    for (const e of edges) {
      const next = (level.get(e.source) ?? 0) + 1;
      if (next > (level.get(e.target) ?? 0) && next <= nodes.length) { level.set(e.target, next); changed = true; }
    }
    if (!changed) break;
  }
  const byLevel = new Map<number, FlowNodeIn[]>();
  nodes.forEach((n) => { const l = level.get(n.id) ?? 0; byLevel.set(l, [...(byLevel.get(l) ?? []), n]); });
  const pos = new Map<string, { x: number; y: number }>();
  byLevel.forEach((arr, l) => arr.forEach((n, i) => pos.set(n.id, { x: l * 260, y: (i - (arr.length - 1) / 2) * 110 })));
  return pos;
}

export function FlowGraph({ nodes, edges, height = 420, onNodeClick }: { nodes: FlowNodeIn[]; edges: FlowEdgeIn[]; height?: number; onNodeClick?: (id: string) => void }) {
  const { rfNodes, rfEdges } = useMemo(() => {
    const pos = layout(nodes, edges);
    const rfNodes: Node[] = nodes.map((n) => {
      const s = toneStyle[n.tone ?? "default"];
      return {
        id: n.id, position: pos.get(n.id) ?? { x: 0, y: 0 }, draggable: false,
        data: { label: (<div className="text-left"><div className="text-xs font-semibold leading-tight">{n.label}</div>{n.sub && <div className="num mt-0.5 text-[10px] text-muted-foreground">{n.sub}</div>}</div>) },
        style: { width: 190, background: s.bg, border: `1.5px solid ${s.border}`, borderRadius: 10, padding: 8, color: "hsl(var(--foreground))" },
      };
    });
    const rfEdges: Edge[] = edges.map((e, i) => ({
      id: `${e.source}-${e.target}-${i}`, source: e.source, target: e.target, label: e.label, animated: false,
      style: { stroke: e.tone === "bad" ? "hsl(var(--destructive))" : "hsl(var(--muted-foreground))", strokeDasharray: e.dashed ? "5 4" : undefined },
      labelStyle: { fontSize: 10, fill: "hsl(var(--muted-foreground))" }, labelBgStyle: { fill: "hsl(var(--card))" },
      markerEnd: { type: MarkerType.ArrowClosed, color: e.tone === "bad" ? "hsl(var(--destructive))" : "hsl(var(--muted-foreground))" },
    }));
    return { rfNodes, rfEdges };
  }, [nodes, edges]);

  return (
    <div style={{ height }} className="overflow-hidden rounded-md border bg-card">
      <ReactFlow nodes={rfNodes} edges={rfEdges} fitView fitViewOptions={{ padding: 0.15 }} nodesDraggable={false} nodesConnectable={false} elementsSelectable={!!onNodeClick}
        proOptions={{ hideAttribution: true }} onNodeClick={onNodeClick ? (_, n) => onNodeClick(n.id) : undefined} minZoom={0.3}>
        <Background gap={20} />
        <Controls showInteractive={false} />
        <MiniMap pannable zoomable ariaLabel="Graph minimap" />
      </ReactFlow>
    </div>
  );
}
