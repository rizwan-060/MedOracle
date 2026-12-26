import { defineConfig, loadEnv } from "vite";
import react from "@vitejs/plugin-react";
import path from "node:path";

// Isolation rule: this project has its own package.json / build pipeline and
// never imports files from the Flutter app that lives one folder above.
export default defineConfig(({ mode }) => {
  const env = loadEnv(mode, process.cwd(), "");
  return {
    plugins: [react()],
    resolve: { alias: { "@": path.resolve(__dirname, "./src") } },
    server: {
      port: 5174,
      // Optional dev proxy so the browser can call the API same-origin (no CORS setup needed locally).
      proxy: env.VITE_DEV_PROXY_TARGET
        ? { "/api": { target: env.VITE_DEV_PROXY_TARGET, changeOrigin: true } }
        : undefined,
    },
    build: {
      sourcemap: false,
      chunkSizeWarningLimit: 900,
      rollupOptions: {
        output: {
          manualChunks: {
            recharts: ["recharts"],
            xyflow: ["@xyflow/react"],
            router: ["react-router-dom"],
          },
        },
      },
    },
  };
});
