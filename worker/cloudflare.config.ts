import { bindings, defineConfig, triggers } from "cf/config";
import * as entrypoint from "./src/index.ts" with { type: "cf-worker" };

export default defineConfig({
  worker: {
    name: "recipes-inbox",
    entrypoint,
    compatibilityDate: "2026-12-01",
    compatibilityFlags: ["nodejs_compat"],
    workersDev: false,
    domains: ["recipes.develiott.com"],
    observability: { enabled: true },
    env: {
      DB: bindings.d1({ name: "recipes-inbox", id: "8edd8541-5da3-4b76-a843-135ecd3be906" }),
      APPLE_TEAM_ID: bindings.text("TU3N92HFXF"),
      APPLE_BUNDLE_ID: bindings.text("com.develiott.Recipes"),
      APNS_KEY_ID: bindings.secret(),
      APNS_PRIVATE_KEY: bindings.secret(),
    },
    triggers: [triggers.scheduled({ schedule: "0 4 * * *" })],
  },
});
