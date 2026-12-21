import { useEffect, useState } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { useForm } from "react-hook-form";
import { zodResolver } from "@hookform/resolvers/zod";
import { toast } from "sonner";
import { BadgeCheck, FlaskConical, Trash2, Upload } from "lucide-react";
import type { z } from "zod";
import { PageHeader } from "@/components/shared/PageHeader";
import { DataTable, type Column } from "@/components/shared/DataTable";
import { SearchInput } from "@/components/shared/SearchInput";
import { InspectorSheet, KV } from "@/components/shared/InspectorSheet";
import { ConfirmDialog } from "@/components/shared/ConfirmDialog";
import { ExtensionNotice } from "@/components/shared/Badges";
import { DoctorImportDialog } from "@/features/doctors/DoctorImportDialog";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input, Select } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Switch } from "@/components/ui/switch";
import { adminApi, errorMessage } from "@/lib/api";
import { useAdminQuery, useDebounced } from "@/lib/hooks";
import { PAGE_SIZE } from "@/lib/constants";
import { fmtDateTime } from "@/lib/format";
import { doctorEditSchema } from "@/lib/schemas";
import type { Doctor } from "@/types";

type EditIn = z.input<typeof doctorEditSchema>;
const tri = (v: string) => (v === "" ? undefined : v === "true");

function DoctorEditor({ doctor, onSaved }: { doctor: Doctor; onSaved: () => void }) {
  const { register, handleSubmit, reset, setValue, watch, formState: { errors, isDirty, isSubmitting } } = useForm<EditIn, unknown, z.output<typeof doctorEditSchema>>({
    resolver: zodResolver(doctorEditSchema),
  });
  useEffect(() => { reset({ name: doctor.name, specialty: doctor.specialty, sub_specialty: doctor.sub_specialty ?? "", hospital_clinic: doctor.hospital_clinic, city: doctor.city, area: doctor.area, latitude: doctor.latitude, longitude: doctor.longitude, is_available: doctor.is_available }); }, [doctor, reset]);
  const field = (k: keyof EditIn, label: string, type = "text") => (
    <div className="space-y-1"><Label htmlFor={`d-${k}`}>{label}</Label><Input id={`d-${k}`} type={type} step="any" {...register(k as never)} aria-invalid={!!errors[k]} />
      {errors[k] && <p className="text-xs text-destructive" role="alert">{String(errors[k]?.message)}</p>}</div>
  );
  return (
    <form className="space-y-3" onSubmit={handleSubmit(async (v) => {
      try { await adminApi.editDoctor(doctor.id, { ...v, sub_specialty: v.sub_specialty || null }); toast.success("Doctor record updated."); onSaved(); }
      catch (e) { toast.error(errorMessage(e)); }
    })} noValidate>
      <div className="grid grid-cols-2 gap-3">{field("name", "Name")}{field("specialty", "Specialty")}{field("sub_specialty", "Sub-specialty")}{field("hospital_clinic", "Hospital / clinic")}{field("city", "City")}{field("area", "Area")}{field("latitude", "Latitude", "number")}{field("longitude", "Longitude", "number")}</div>
      <label className="flex items-center gap-2 text-sm"><Switch checked={!!watch("is_available")} onCheckedChange={(v) => setValue("is_available", v, { shouldDirty: true })} />Currently accepting patients</label>
      <Button type="submit" disabled={!isDirty || isSubmitting}>{isSubmitting ? "Saving…" : "Save permitted fields"}</Button>
    </form>
  );
}

export default function DoctorsPage() {
  const qc = useQueryClient();
  const [search, setSearch] = useState(""); const [verified, setVerified] = useState(""); const [synthetic, setSynthetic] = useState("");
  const [specialty, setSpecialty] = useState(""); const [offset, setOffset] = useState(0);
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [purgeOpen, setPurgeOpen] = useState(false); const [importOpen, setImportOpen] = useState(false); const [deact, setDeact] = useState<Doctor | null>(null);
  const term = useDebounced(search);
  const params = { q: term, is_verified: tri(verified), is_synthetic: tri(synthetic), specialty, limit: PAGE_SIZE, offset };
  const q = useAdminQuery(["doctors", params], () => adminApi.doctors(params));
  const selected = q.data?.items.find((d) => d.id === selectedId) ?? null;
  const refresh = () => { qc.invalidateQueries({ queryKey: ["doctors"] }); qc.invalidateQueries({ queryKey: ["audit-logs"] }); };

  const verify = useMutation({
    mutationFn: ({ id, ...b }: { id: string; is_verified: boolean; is_active?: boolean }) => adminApi.verifyDoctor(id, b),
    onSuccess: () => { toast.success("Doctor verification updated."); refresh(); }, onError: (e) => toast.error(errorMessage(e)),
  });
  const reset = () => { setSearch(""); setVerified(""); setSynthetic(""); setSpecialty(""); setOffset(0); };
  const syntheticOnPage = q.data?.items.filter((d) => d.is_synthetic).length ?? 0;

  const cols: Column<Doctor>[] = [
    { header: "Doctor", cell: (d) => <div><div className="font-medium">{d.name}</div><div className="text-xs text-muted-foreground">{d.specialty}{d.sub_specialty ? ` · ${d.sub_specialty}` : ""}</div></div> },
    { header: "Location", cell: (d) => <div><div>{d.hospital_clinic}</div><div className="text-xs text-muted-foreground">{d.area}, {d.city}</div></div> },
    { header: "Rating", className: "text-right", cell: (d) => <span className="num">{d.rating.toFixed(1)} <span className="text-muted-foreground">({d.rating_count})</span></span> },
    { header: "Trust", cell: (d) => <div className="flex flex-wrap gap-1">{d.is_verified && <Badge variant="success">Verified</Badge>}{d.is_synthetic && <Badge variant="warning">Synthetic</Badge>}{!d.is_verified && !d.is_synthetic && <Badge variant="secondary">Unverified</Badge>}</div> },
    { header: "State", cell: (d) => <div className="flex flex-wrap gap-1"><Badge variant={d.is_active ? "success" : "destructive"}>{d.is_active ? "Active" : "Inactive"}</Badge>{!d.is_available && <Badge variant="outline">Unavailable</Badge>}</div> },
    { header: "Source", cell: (d) => <span className="font-mono text-xs">{d.record_source}</span> },
  ];

  return (
    <>
      <PageHeader title="Doctor Directory Management" description="Curate the clinician directory used by the care-finder. Verify real records, flag or purge synthetic development data, and import validated batches."
        actions={<>
          <Button variant="outline" onClick={() => setImportOpen(true)}><Upload />Batch import</Button>
          <Button variant="destructive" onClick={() => setPurgeOpen(true)}><Trash2 />Purge synthetic</Button>
        </>} />
      <div className="mb-4 flex flex-wrap items-center gap-2">
        <SearchInput value={search} onChange={(v) => { setSearch(v); setOffset(0); }} placeholder="Search name or hospital…" />
        <Select aria-label="Verified filter" value={verified} onChange={(e) => { setVerified(e.target.value); setOffset(0); }}><option value="">Any verification</option><option value="true">Verified</option><option value="false">Unverified</option></Select>
        <Select aria-label="Synthetic filter" value={synthetic} onChange={(e) => { setSynthetic(e.target.value); setOffset(0); }}><option value="">Real + synthetic</option><option value="true">Synthetic only</option><option value="false">Real only</option></Select>
        <Select aria-label="Specialty filter" value={specialty} onChange={(e) => { setSpecialty(e.target.value); setOffset(0); }}><option value="">All specialties</option>{["Cardiology", "Endocrinology", "Nephrology", "General Medicine", "Internal Medicine", "Neurology", "Pulmonology"].map((s) => <option key={s}>{s}</option>)}</Select>
        {syntheticOnPage > 0 && <Badge variant="warning"><FlaskConical className="size-3" />{syntheticOnPage} synthetic on this page</Badge>}
      </div>
      <DataTable columns={cols} rows={q.data?.items} rowKey={(d) => d.id} loading={q.isLoading} error={q.error} onRetry={() => q.refetch()} onRowClick={(d) => setSelectedId(d.id)} onReset={reset}
        page={q.data ? { offset, limit: PAGE_SIZE, total: q.data.total, onChange: setOffset } : undefined} />
      <div className="mt-4"><ExtensionNotice>Requires <code>/admin/doctors</code> (GET), <code>/admin/doctors/&#123;id&#125;</code> (PATCH, edit), <code>/verify</code> (PATCH), <code>/synthetic</code> (DELETE) and <code>/import</code> (POST). Appointment booking is out of scope.</ExtensionNotice></div>

      <InspectorSheet open={!!selected} onOpenChange={(o) => !o && setSelectedId(null)} title={selected?.name ?? "Doctor"} description="Directory record inspector">
        {selected && (
          <div className="space-y-5">
            <div><KV k="Record source" v={selected.record_source} /><KV k="Last verified" v={fmtDateTime(selected.last_verified_at)} /><KV k="Rating" v={`${selected.rating.toFixed(1)} (${selected.rating_count})`} /><KV k="Coordinates" v={selected.latitude !== null ? `${selected.latitude?.toFixed(4)}, ${selected.longitude?.toFixed(4)}` : "—"} /></div>
            <div className="flex flex-wrap gap-2">
              <Button disabled={selected.is_synthetic || selected.is_verified || verify.isPending} title={selected.is_synthetic ? "Synthetic development records cannot be verified" : undefined} onClick={() => verify.mutate({ id: selected.id, is_verified: true })}><BadgeCheck />Verify real record</Button>
              {selected.is_verified && <Button variant="outline" onClick={() => verify.mutate({ id: selected.id, is_verified: false })}>Remove verification</Button>}
              {selected.is_active ? <Button variant="outline" onClick={() => setDeact(selected)}>Deactivate</Button> : <Button variant="outline" onClick={() => verify.mutate({ id: selected.id, is_verified: selected.is_verified, is_active: true })}>Reactivate</Button>}
            </div>
            {selected.is_synthetic && <p className="rounded-md border border-warning/50 bg-warning/10 px-3 py-2 text-xs">Synthetic development record — never shown as verified to patients. Purge from the page header.</p>}
            <DoctorEditor doctor={selected} onSaved={refresh} />
          </div>
        )}
      </InspectorSheet>
      <ConfirmDialog open={!!deact} onOpenChange={(o) => !o && setDeact(null)} title="Deactivate doctor record" confirmLabel="Deactivate"
        consequence={<p><b>{deact?.name}</b> will no longer appear in patient-facing care recommendations. The record is kept and can be reactivated.</p>}
        onConfirm={async () => { if (deact) { await adminApi.verifyDoctor(deact.id, { is_verified: deact.is_verified, is_active: false }); refresh(); } }} />
      <ConfirmDialog open={purgeOpen} onOpenChange={setPurgeOpen} title="Purge synthetic doctor records" confirmLabel="Purge synthetic records" requireReason
        consequence={<><p>Permanently deletes <b>every record with <code>is_synthetic = true</code></b>. Verified real records are untouched.</p><p>This cannot be undone. Care recommendations that referenced a synthetic doctor will no longer resolve to it.</p></>}
        onConfirm={async (reason) => { const r = await adminApi.purgeSynthetic(reason); toast.info(`Purged ${r.purged} synthetic record(s).`); refresh(); }} />
      <DoctorImportDialog open={importOpen} onOpenChange={setImportOpen} />
    </>
  );
}
