import { useState } from "react";
import type { LucideIcon } from "lucide-react";
import { NavLink, Outlet, useNavigate } from "react-router-dom";
import * as DialogPrimitive from "@radix-ui/react-dialog";
import {
  Activity, Boxes, ChevronsLeft, ChevronsRight, ClipboardCheck, Cpu, Database, LayoutDashboard, LineChart, LogOut, Menu, Moon, ScrollText, Stethoscope, Sun, Users, ShieldCheck, X,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import { StatusDot } from "@/components/shared/StatusBadge";
import { useTheme } from "@/app/ThemeProvider";
import { useAuth } from "@/lib/authStore";
import { signOut } from "@/app/session";
import { adminApi } from "@/lib/api";
import { useAdminQuery } from "@/lib/hooks";
import { APP_ENV, DISCLAIMER, POLL } from "@/lib/constants";
import { cn } from "@/lib/utils";
import type { ServiceStatus } from "@/types";

type NavItem = { to: string; label: string; icon: LucideIcon; end?: boolean };
const NAV: { group: string; items: NavItem[] }[] = [
  { group: "Operations", items: [{ to: "/", label: "Overview", icon: LayoutDashboard, end: true }] },
  { group: "Infrastructure", items: [{ to: "/system/health", label: "System & DB Health", icon: Database }, { to: "/system/parallel", label: "Parallel & Distributed", icon: Cpu }] },
  { group: "Governance", items: [{ to: "/users", label: "Users", icon: Users }, { to: "/doctors", label: "Doctor Directory", icon: Stethoscope }] },
  { group: "Clinical AI", items: [{ to: "/clinical/audit", label: "Debate & Safety Audit", icon: ClipboardCheck }, { to: "/clinical/forecasting", label: "Trajectory & Counterfactuals", icon: LineChart }, { to: "/ml", label: "ML Registry & Ontology", icon: Boxes }] },
  { group: "Observability", items: [{ to: "/telemetry", label: "LLM Telemetry & Audit Logs", icon: ScrollText }] },
];

function SidebarNav({ collapsed = false, onNavigate }: { collapsed?: boolean; onNavigate?: () => void }) {
  return (
    <nav className="flex-1 space-y-4 overflow-y-auto p-2" aria-label="Navigation">
      {NAV.map((g) => (
        <div key={g.group}>
          {!collapsed && <p className="px-3 pb-1 text-[11px] font-semibold uppercase tracking-wider text-muted-foreground">{g.group}</p>}
          {g.items.map((it) => (
            <NavLink key={it.to} to={it.to} end={it.end} title={it.label} onClick={onNavigate}
              className={({ isActive }) => cn("flex items-center gap-3 rounded-md px-3 py-2 text-sm font-medium transition-colors hover:bg-accent", isActive ? "bg-accent text-accent-foreground" : "text-muted-foreground", collapsed && "justify-center px-2")}>
              <it.icon className="size-4 shrink-0" />{!collapsed && <span className="truncate">{it.label}</span>}
            </NavLink>
          ))}
        </div>
      ))}
    </nav>
  );
}

export function AdminShell() {
  const [collapsed, setCollapsed] = useState(false);
  const [mobileOpen, setMobileOpen] = useState(false);
  const { theme, toggle } = useTheme();
  const { user } = useAuth();
  const navigate = useNavigate();
  const overview = useAdminQuery(["overview"], adminApi.overview, { poll: POLL.normal });
  const api: ServiceStatus = overview.isError ? "down" : overview.data?.api_status ?? "unknown";
  const db: ServiceStatus = overview.data?.db_status ?? "unknown";
  const redis: ServiceStatus = overview.data?.redis_status ?? "unknown";
  const envLabel = overview.data?.environment ?? APP_ENV;

  return (
    <div className="flex h-full">
      <aside className={cn("hidden shrink-0 flex-col border-r bg-card transition-[width] duration-200 md:flex", collapsed ? "w-16" : "w-64")} aria-label="Primary">
        <div className="flex h-14 items-center gap-2 border-b px-4">
          <span className="grid size-8 shrink-0 place-items-center rounded-lg bg-primary text-primary-foreground"><Activity className="size-4" /></span>
          {!collapsed && <div className="leading-tight"><p className="text-sm font-semibold">MedOracle</p><p className="text-[11px] text-muted-foreground">Admin Console</p></div>}
        </div>
        <SidebarNav collapsed={collapsed} />
        <Button variant="ghost" size="sm" className="m-2 justify-center" onClick={() => setCollapsed((c) => !c)} aria-label={collapsed ? "Expand sidebar" : "Collapse sidebar"}>
          {collapsed ? <ChevronsRight /> : <><ChevronsLeft />Collapse</>}
        </Button>
      </aside>

      <DialogPrimitive.Root open={mobileOpen} onOpenChange={setMobileOpen}>
        <DialogPrimitive.Portal>
          <DialogPrimitive.Overlay className="fixed inset-0 z-50 bg-black/50 md:hidden" />
          <DialogPrimitive.Content
            className="fixed inset-y-0 left-0 z-50 flex h-full w-72 max-w-[85vw] flex-col border-r bg-card shadow-xl md:hidden"
          >
            <div className="flex h-14 items-center justify-between border-b px-4">
              <div className="flex items-center gap-2">
                <span className="grid size-8 shrink-0 place-items-center rounded-lg bg-primary text-primary-foreground"><Activity className="size-4" /></span>
                <div className="leading-tight">
                  <DialogPrimitive.Title className="text-sm font-semibold">MedOracle</DialogPrimitive.Title>
                  <DialogPrimitive.Description className="text-[11px] text-muted-foreground">Admin Console</DialogPrimitive.Description>
                </div>
              </div>
              <DialogPrimitive.Close asChild>
                <Button variant="ghost" size="icon" aria-label="Close navigation menu"><X className="size-4" /></Button>
              </DialogPrimitive.Close>
            </div>
            <SidebarNav onNavigate={() => setMobileOpen(false)} />
          </DialogPrimitive.Content>
        </DialogPrimitive.Portal>
      </DialogPrimitive.Root>

      <div className="flex min-w-0 flex-1 flex-col">
        <header className="flex h-14 shrink-0 items-center justify-between gap-3 border-b bg-card px-4">
          <div className="flex items-center gap-3">
            <Button variant="ghost" size="icon" className="md:hidden" onClick={() => setMobileOpen(true)} aria-label="Open navigation menu">
              <Menu className="size-5" />
            </Button>
            <Badge variant={envLabel === "production" ? "destructive" : envLabel === "staging" ? "warning" : "info"} className="uppercase">{envLabel}</Badge>
            <div className="hidden items-center gap-3 text-xs text-muted-foreground sm:flex" aria-label="Service status">
              <span className="flex items-center gap-1.5"><StatusDot status={api} />API</span>
              <span className="flex items-center gap-1.5"><StatusDot status={db} />DB</span>
              <span className="flex items-center gap-1.5"><StatusDot status={redis} />Redis</span>
            </div>
          </div>
          <div className="flex items-center gap-2">
            <Button variant="ghost" size="icon" onClick={toggle} aria-label="Toggle light / dark theme">{theme === "dark" ? <Sun /> : <Moon />}</Button>
            <Badge variant="secondary" className="hidden gap-1.5 sm:inline-flex"><ShieldCheck className="size-3.5" />{user?.full_name ?? user?.email ?? "admin"}</Badge>
            <Button variant="outline" size="sm" onClick={() => { signOut(); navigate("/login", { replace: true }); }}><LogOut />Logout</Button>
          </div>
        </header>
        <main className="flex-1 overflow-y-auto"><div className="mx-auto max-w-[1500px] p-6"><Outlet /></div></main>
        <footer className="shrink-0 border-t bg-card px-4 py-2 text-center text-[11px] text-muted-foreground">{DISCLAIMER}</footer>
      </div>
    </div>
  );
}
