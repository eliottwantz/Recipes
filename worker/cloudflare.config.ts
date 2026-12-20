import { bindings, defineConfig, triggers } from "cf/config";
import environments from "./environments.json" with { type: "json" };
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

// `cf deploy` deploys production. Development is the Worker's Preview named "dev", and also what
// runs locally.
export default defineConfig(({ isPreview, mode }) => {
  const isProduction = !isPreview && mode === "production";
  const environment = isProduction ? environments.prod : environments.dev;
  return {
    worker: {
      name: "recipes-inbox",
      entrypoint,
      compatibilityDate: "2026-12-01",
      compatibilityFlags: ["nodejs_compat"],
      workersDev: false,
      // Previews are served from subdomains: dev.recipes.develiott.com.
      domains: [{ hostname: "recipes.develiott.com", production: true, previews: true }],
      observability: { enabled: true },
      env: {
        DB: bindings.d1({ name: environment.database, id: environment.databaseId }),
        APPLE_TEAM_ID: bindings.text("TU3N92HFXF"),
        APPLE_BUNDLE_ID: bindings.text(environment.bundleId),
        APNS_KEY_ID: bindings.secret(),
        APNS_PRIVATE_KEY: bindings.secret(),
      },
      // Previews don't support cron. Expired recipes are never listed, only kept longer there.
      triggers: isProduction ? [triggers.scheduled({ schedule: "0 4 * * *" })] : [],
    },
  };
});
