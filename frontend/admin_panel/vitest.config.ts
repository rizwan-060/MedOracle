import { defineConfig } from "vitest/config";
import react from "@vitejs/plugin-react";
import path from "node:path";

export default defineConfig({
  plugins: [react()],
  resolve: { alias: { "@": path.resolve(__dirname, "./src") } },
  test: {
    environment: "jsdom",
    globals: true,
    setupFiles: ["./src/__tests__/setup.ts"],
    env: { VITE_API_BASE_URL: "http://localhost:8000", VITE_TOKEN_PERSISTENCE: "memory", VITE_APP_ENV: "development" },
    testTimeout: 15000,
  },
});
