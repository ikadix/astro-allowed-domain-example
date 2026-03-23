import { defineConfig } from "astro/config";
import node from "@astrojs/node";

// Reproduces: Astro 6 dev server ignores X-Forwarded-Proto behind a TLS proxy.
//
// The dev server builds context.url using loader.isHttps() — which checks
// vite.server.https — rather than X-Forwarded-Proto. So behind a TLS-terminating
// proxy (Caddy, Traefik, nginx, etc.), context.url.origin is "http://..." while
// the browser sends Origin: "https://...". The CSRF checkOrigin middleware does a
// strict equality check, so every form POST returns 403.
//
// This regression was introduced by the Vite Environments rewrite in Astro 6.
// In Astro 5, vite-plugin-astro-server/request.ts used X-Forwarded-Proto.
// In Astro 6, vite-plugin-app/app.ts uses loader.isHttps() only.
//
// Workaround: security: { checkOrigin: false }

export default defineConfig({
  adapter: node({ mode: "standalone" }),
  output: "server",
  server: {
    host: true,
  },
  security: {
    allowedDomains: [
      { hostname: "mre.local", protocol: "https:" },
    ]
  },
  vite: {
    server: {
      // Allow the local domain through Vite's host-header security check.
      // Without this, Vite 6 rejects all requests from mre.local with 403
      // before they ever reach Astro's checkOrigin middleware.
      allowedHosts: ["mre.local"],
    },
  },
  // security.checkOrigin defaults to true — do not override to reproduce the bug
});
