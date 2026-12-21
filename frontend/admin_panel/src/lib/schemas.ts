import { z } from "zod";

export const loginSchema = z.object({
  email: z.string().min(1, "Email is required").email("Enter a valid email address"),
  password: z.string().min(1, "Password is required"),
});
export type LoginForm = z.infer<typeof loginSchema>;

const optionalNumber = (min: number, max: number, label: string) =>
  z.preprocess(
    (v) => (v === "" || v === null || v === undefined || (typeof v === "number" && Number.isNaN(v)) ? null : Number(v)),
    z.number().min(min, `${label} must be ≥ ${min}`).max(max, `${label} must be ≤ ${max}`).nullable(),
  ).optional(); // a missing CSV/JSON key must be accepted, not only an empty value

/** Editable directory fields only (spec 10 / Module 4). */
export const doctorEditSchema = z.object({
  name: z.string().trim().min(2, "Name is required"),
  specialty: z.string().trim().min(2, "Specialty is required"),
  sub_specialty: z.string().trim().nullable().optional(),
  hospital_clinic: z.string().trim().min(2, "Hospital / clinic is required"),
  city: z.string().trim().min(2, "City is required"),
  area: z.string().trim().min(2, "Area is required"),
  latitude: optionalNumber(-90, 90, "Latitude"),
  longitude: optionalNumber(-180, 180, "Longitude"),
  is_available: z.boolean(),
});
export type DoctorEditForm = z.infer<typeof doctorEditSchema>;

/** One row of a batch import (JSON or CSV). Mirrors backend DB check constraints. */
export const doctorImportRowSchema = z.object({
  name: z.string().trim().min(2, "name is required"),
  specialty: z.string().trim().min(2, "specialty is required"),
  sub_specialty: z.string().trim().optional().nullable(),
  hospital_clinic: z.string().trim().min(2, "hospital_clinic is required"),
  city: z.string().trim().min(2, "city is required"),
  area: z.string().trim().min(2, "area is required"),
  latitude: optionalNumber(-90, 90, "latitude"),
  longitude: optionalNumber(-180, 180, "longitude"),
  rating: optionalNumber(0, 5, "rating"),
  contact_phone: z.string().trim().optional().nullable(),
  record_source: z.string().trim().optional().nullable(),
});
export type DoctorImportRow = z.infer<typeof doctorImportRowSchema>;

export const repairSchema = z.object({
  timeout_minutes: z.coerce.number().int().min(5, "Minimum 5 minutes").max(1440, "Maximum 1440 minutes"),
  dry_run: z.boolean(),
});
export type RepairForm = z.infer<typeof repairSchema>;

export const confirmReasonSchema = z.object({
  reason: z.string().trim().min(5, "Provide a short reason (min 5 characters) for the audit log"),
});
