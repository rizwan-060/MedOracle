import { describe, expect, it, beforeEach } from "vitest";
import { render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { QueryClientProvider } from "@tanstack/react-query";
import { MemoryRouter } from "react-router-dom";
import { Toaster } from "sonner";
import { queryClient } from "@/lib/hooks";
import { authStore } from "@/lib/authStore";
import { signIn } from "@/app/session";
import { ApiError } from "@/lib/apiError";
import { doctorImportRowSchema, loginSchema, repairSchema } from "@/lib/schemas";
import { ThemeProvider } from "@/app/ThemeProvider";
import UsersPage from "@/features/users/UsersPage";
import DoctorsPage from "@/features/doctors/DoctorsPage";
import OverviewPage from "@/features/overview/OverviewPage";
import ClinicalAuditPage from "@/features/clinical-audit/ClinicalAuditPage";

const wrap = (ui: React.ReactElement) =>
  render(<ThemeProvider><QueryClientProvider client={queryClient}><MemoryRouter>{ui}<Toaster /></MemoryRouter></QueryClientProvider></ThemeProvider>);

beforeEach(() => { authStore.clear(); queryClient.clear(); });

describe("Zod schemas", () => {
  it("rejects bad login input", () => {
    expect(loginSchema.safeParse({ email: "nope", password: "" }).success).toBe(false);
    expect(loginSchema.safeParse({ email: "a@b.co", password: "x" }).success).toBe(true);
  });
  it("validates doctor import rows against DB constraints", () => {
    const base = { name: "Dr. X", specialty: "Cardiology", hospital_clinic: "City Heart Clinic", city: "Lahore", area: "DHA" };
    expect(doctorImportRowSchema.safeParse(base).success).toBe(true);
    expect(doctorImportRowSchema.safeParse({ ...base, latitude: 120 }).success).toBe(false);
    expect(doctorImportRowSchema.safeParse({ ...base, rating: 9 }).success).toBe(false);
    expect(doctorImportRowSchema.safeParse({ ...base, name: "" }).success).toBe(false);
  });
  it("bounds the stuck-session timeout", () => {
    expect(repairSchema.safeParse({ timeout_minutes: 1, dry_run: true }).success).toBe(false);
    expect(repairSchema.safeParse({ timeout_minutes: 30, dry_run: true }).success).toBe(true);
  });
});

describe("authentication", () => {
  it("signs in an admin and keeps the token in memory only", async () => {
    const u = await signIn("admin@medoracle.local", "admin123");
    expect(u.is_admin).toBe(true);
    expect(authStore.get().accessToken).toBeTruthy();
    expect(JSON.stringify(localStorage)).not.toContain("mock-admin-access");
  });
  it("rejects wrong credentials with 401", async () => {
    await expect(signIn("admin@medoracle.local", "bad")).rejects.toMatchObject({ status: 401 });
  });
  it("denies non-admin accounts with 403 and clears auth state", async () => {
    await expect(signIn("patient@example.com", "patient123")).rejects.toBeInstanceOf(ApiError);
    expect(authStore.get().accessToken).toBeNull();
  });
});

describe("modules (mock API)", () => {
  beforeEach(async () => { await signIn("admin@medoracle.local", "admin123"); });

  it("Module 1 shows KPIs and degraded-infrastructure banners", async () => {
    wrap(<OverviewPage />);
    expect(await screen.findByText(/InMemoryCacheBackend/i)).toBeInTheDocument();
    expect(screen.getByText(/Celery workers are offline/i)).toBeInTheDocument();
    expect(screen.getByText("Active sessions")).toBeInTheDocument();
  });

  it("Module 3 lists masked users and filters", async () => {
    wrap(<UsersPage />);
    const rows = await screen.findAllByRole("row");
    expect(rows.length).toBeGreaterThan(3);
    expect(screen.queryByText(/@gmail\.com/)).not.toBeInTheDocument(); // contacts are masked
    await userEvent.selectOptions(screen.getByLabelText("Active filter"), "false");
    await waitFor(() => expect(screen.getAllByText("Deactivated").length).toBeGreaterThan(0));
  });

  it("Module 4 flags synthetic records and requires a reason to purge", async () => {
    wrap(<DoctorsPage />);
    expect((await screen.findAllByText("Synthetic")).length).toBeGreaterThan(0);
    await userEvent.click(screen.getByRole("button", { name: /purge synthetic/i }));
    const dialog = await screen.findByRole("dialog");
    await userEvent.click(within(dialog).getByRole("button", { name: /purge synthetic records/i }));
    expect(await within(dialog).findByText(/Provide a short reason/i)).toBeInTheDocument();
  });

  it("Module 5 shows only pseudonymous references", async () => {
    wrap(<ClinicalAuditPage />);
    const refs = await screen.findAllByText(/^pt_[0-9a-f]{8}$/);
    expect(refs.length).toBeGreaterThan(0);
    expect(screen.getByText(/No names, emails or identity-reveal controls/i)).toBeInTheDocument();
  });
});
