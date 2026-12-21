import { lazy, Suspense } from "react";
import { createBrowserRouter, Navigate } from "react-router-dom";
import { RequireAdminAuth } from "@/app/RequireAdminAuth";
import { AdminShell } from "@/app/layouts/AdminShell";
import { LoginPage } from "@/features/auth/LoginPage";
import { Skeleton } from "@/components/ui/skeleton";

const OverviewPage = lazy(() => import("@/features/overview/OverviewPage"));
const SystemHealthPage = lazy(() => import("@/features/system-health/SystemHealthPage"));
const UsersPage = lazy(() => import("@/features/users/UsersPage"));
const DoctorsPage = lazy(() => import("@/features/doctors/DoctorsPage"));
const ClinicalAuditPage = lazy(() => import("@/features/clinical-audit/ClinicalAuditPage"));
const ForecastingPage = lazy(() => import("@/features/forecasting/ForecastingPage"));
const MlOntologyPage = lazy(() => import("@/features/ml-ontology/MlOntologyPage"));
const TelemetryPage = lazy(() => import("@/features/telemetry/TelemetryPage"));
const ParallelMonitoringPage = lazy(() => import("@/features/parallel-monitoring/ParallelMonitoringPage"));

const fallback = <div className="space-y-3"><Skeleton className="h-8 w-64" /><Skeleton className="h-64 w-full" /></div>;
const page = (el: React.ReactElement) => <Suspense fallback={fallback}>{el}</Suspense>;

export const router = createBrowserRouter([
  { path: "/login", element: <LoginPage /> },
  {
    element: <RequireAdminAuth />,
    children: [
      {
        element: <AdminShell />,
        children: [
          { path: "/", element: page(<OverviewPage />) },
          { path: "/system/health", element: page(<SystemHealthPage />) },
          { path: "/system/parallel", element: page(<ParallelMonitoringPage />) },
          { path: "/users", element: page(<UsersPage />) },
          { path: "/doctors", element: page(<DoctorsPage />) },
          { path: "/clinical/audit", element: page(<ClinicalAuditPage />) },
          { path: "/clinical/forecasting", element: page(<ForecastingPage />) },
          { path: "/ml", element: page(<MlOntologyPage />) },
          { path: "/telemetry", element: page(<TelemetryPage />) },
          { path: "*", element: <Navigate to="/" replace /> },
        ],
      },
    ],
  },
]);
