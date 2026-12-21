import type { RuntimeEnv } from "@/types";

export const API_BASE_URL: string = (import.meta.env.VITE_API_BASE_URL ?? "").replace(/\/$/, "");
export const API_PREFIX = "/api/v1";
export const USE_MOCKS: boolean = (import.meta.env.VITE_USE_MOCKS ?? "false") === "true";
export const TOKEN_PERSISTENCE: "memory" | "session" =
  import.meta.env.VITE_TOKEN_PERSISTENCE === "session" ? "session" : "memory";
export const APP_ENV: RuntimeEnv = (["development", "staging", "production"] as const).includes(
  import.meta.env.VITE_APP_ENV as RuntimeEnv,
)
  ? (import.meta.env.VITE_APP_ENV as RuntimeEnv)
  : "development";

/** Polling intervals (ms) for live telemetry. */
export const POLL = { fast: 5_000, normal: 15_000, slow: 60_000 } as const;
export const STUCK_SESSION_DEFAULT_MINUTES = 30;
export const PAGE_SIZE = 10;
export const DISCLAIMER =
  "MedOracle is a research decision-support prototype and not a certified medical device. Admin views are read-only for clinical outputs.";
