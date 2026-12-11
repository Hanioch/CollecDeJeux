import react from "@vitejs/plugin-react";
import { defineConfig } from "vite";

// En développement, l'API et la police viennent du serveur Django local.
const django = "http://127.0.0.1:8000";

export default defineConfig({
  base: "/app/",
  plugins: [react()],
  server: { port: 5173, proxy: { "/api": django, "/manrope.ttf": django } },
  // Servie par Django (WhiteNoise) depuis backend/webroot/app.
  build: { outDir: "../backend/webroot/app", emptyOutDir: true },
});
