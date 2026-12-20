import { cloudflareTest, readD1Migrations } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

export default defineConfig({
  plugins: [
    cloudflareTest(async () => ({
      config: true,
      miniflare: {
        bindings: {
          TEST_MIGRATIONS: await readD1Migrations("./migrations"),
          APNS_KEY_ID: "TESTKEYID0",
          APNS_PRIVATE_KEY: "set-by-the-tests",
        },
      },
    })),
  ],
  test: { setupFiles: ["./test/setup.ts"] },
});
