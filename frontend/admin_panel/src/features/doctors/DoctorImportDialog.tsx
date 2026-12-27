import { useMemo, useState } from "react";
import Papa from "papaparse";
import { useQueryClient } from "@tanstack/react-query";
import { toast } from "sonner";
import { FileUp } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from "@/components/ui/dialog";
import { Textarea } from "@/components/ui/input";
import { Badge } from "@/components/ui/badge";
import { Table, TBody, TD, TH, THead, TR } from "@/components/ui/table";
import { adminApi, errorMessage, isNotImplemented } from "@/lib/api";
import { doctorImportRowSchema, type DoctorImportRow } from "@/lib/schemas";
import type { DoctorImportResult } from "@/types";

interface Parsed { row: number; raw: Record<string, unknown>; data?: DoctorImportRow; error?: string }

/** Zod-validated JSON/CSV preview. Only valid rows are submitted; the backend re-validates and reports per-row errors. */
export function DoctorImportDialog({ open, onOpenChange }: { open: boolean; onOpenChange: (o: boolean) => void }) {
  const qc = useQueryClient();
  const [text, setText] = useState("");
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState<DoctorImportResult | null>(null);

  const { rows, parseError } = useMemo((): { rows: Parsed[]; parseError: string | null } => {
    const trimmed = text.trim();
    if (!trimmed) return { rows: [], parseError: null };
    let raw: Record<string, unknown>[] = [];
    let error: string | null = null;
    try {
      if (trimmed.startsWith("[") || trimmed.startsWith("{")) {
        const j = JSON.parse(trimmed);
        raw = Array.isArray(j) ? j : [j];
      } else {
        const p = Papa.parse<Record<string, unknown>>(trimmed, { header: true, skipEmptyLines: true, transformHeader: (h) => h.trim() });
        if (p.errors.length) error = p.errors[0].message;
        raw = p.data;
      }
    } catch (e) {
      return { rows: [], parseError: `Could not parse input as JSON or CSV: ${(e as Error).message}` };
    }
    const parsedRows = raw.slice(0, 500).map((r, i): Parsed => {
      const res = doctorImportRowSchema.safeParse(r);
      return res.success ? { row: i + 1, raw: r, data: res.data } : { row: i + 1, raw: r, error: res.error.issues.map((x) => `${x.path.join(".")}: ${x.message}`).join("; ") };
    });
    return { rows: parsedRows, parseError: error };
  }, [text]);

  const valid = rows.filter((r) => r.data);
  const invalid = rows.length - valid.length;

  async function onFile(f: File | undefined) { if (f) setText(await f.text()); }
  async function submit() {
    setBusy(true);
    try {
      const r = await adminApi.importDoctors(valid.map((v) => v.data!));
      setResult(r);
      toast.success(`Imported ${r.imported} record(s); ${r.rejected} rejected by the server.`);
      qc.invalidateQueries({ queryKey: ["doctors"] }); qc.invalidateQueries({ queryKey: ["audit-logs"] });
    } catch (e) { toast.error(isNotImplemented(e) ? "Batch import requires a backend extension." : errorMessage(e)); }
    finally { setBusy(false); }
  }
  function close(o: boolean) { if (!o) { setText(""); setResult(null); } onOpenChange(o); }

  return (
    <Dialog open={open} onOpenChange={close}>
      <DialogContent className="max-w-3xl">
        <DialogHeader>
          <DialogTitle>Batch import doctors</DialogTitle>
          <DialogDescription>Paste JSON (array of objects) or CSV with a header row. Required: name, specialty, hospital_clinic, city, area. Imported records start as <b>unverified, non-synthetic</b>.</DialogDescription>
        </DialogHeader>
        <div className="flex items-center gap-2">
          <label className="inline-flex cursor-pointer items-center gap-2 rounded-md border px-3 py-1.5 text-sm hover:bg-accent"><FileUp className="size-4" />Choose .json / .csv
            <input type="file" accept=".json,.csv,text/csv,application/json" className="sr-only" onChange={(e) => onFile(e.target.files?.[0])} /></label>
          <span className="text-xs text-muted-foreground">max 500 rows previewed</span>
        </div>
        <Textarea aria-label="Import data" className="font-mono text-xs" rows={6} value={text} onChange={(e) => { setText(e.target.value); setResult(null); }}
          placeholder={'name,specialty,hospital_clinic,city,area,latitude,longitude\nDr. Example,Cardiology,City Heart Clinic,Lahore,Gulberg,31.51,74.34'} />
        {parseError && <p className="text-sm text-destructive" role="alert">{parseError}</p>}
        {rows.length > 0 && (
          <>
            <div className="flex gap-2 text-sm"><Badge variant="success">{valid.length} valid</Badge><Badge variant={invalid ? "destructive" : "secondary"}>{invalid} invalid</Badge></div>
            <div className="max-h-56 overflow-auto rounded-md border">
              <Table>
                <THead><TR className="hover:bg-transparent"><TH>#</TH><TH>Name</TH><TH>Specialty</TH><TH>City</TH><TH>Validation</TH></TR></THead>
                <TBody>{rows.map((r) => (
                  <TR key={r.row}><TD className="num">{r.row}</TD><TD>{String(r.raw.name ?? "")}</TD><TD>{String(r.raw.specialty ?? "")}</TD><TD>{String(r.raw.city ?? "")}</TD>
                    <TD>{r.error ? <span className="text-xs text-destructive">{r.error}</span> : <Badge variant="success">OK</Badge>}</TD></TR>
                ))}</TBody>
              </Table>
            </div>
          </>
        )}
        {result && (
          <div className="rounded-md border bg-muted/40 p-3 text-sm">
            <p>Server result: <b>{result.imported}</b> imported, <b>{result.rejected}</b> rejected (audit <span className="num">{result.audit_id.slice(0, 8)}</span>).</p>
            {result.errors.length > 0 && <ul className="mt-1 list-disc pl-5 text-xs text-destructive">{result.errors.map((e) => <li key={e.row}>Row {e.row}: {e.message}</li>)}</ul>}
          </div>
        )}
        <DialogFooter>
          <Button variant="outline" onClick={() => close(false)}>Close</Button>
          <Button disabled={!valid.length || busy} onClick={submit}>{busy ? "Importing…" : `Import ${valid.length} valid row(s)`}</Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
