# Recipes inbox

Receives recipes from Muse over MCP and holds them until the app has saved them.
It never stores the library: an item is deleted once imported, or after 30 days.

- `POST /mcp`: MCP server with one write-only tool, `create_recipe`. Uses the Muse key created in the app's settings.
- `/v1/*`: used by the app, with a session obtained through Sign in with Apple.

Bun installs packages and runs scripts. The `cf` CLI itself runs on Node.

```sh
bun install
bun run test
bun run typecheck
bun run dev
```

## Deployment

Live at `https://recipes.develiott.com`, with its database ID and domain set in `cloudflare.config.ts`.

- Deploy: `bun run deploy`
- Apply new migrations first: `bunx cf d1 migrations apply <database id>` (add `--local` for the dev server's copy)
- Replace the APNs key: `bunx cf deploy --secrets-file <file>`, where the file contains:
  - `APNS_KEY_ID`: the 10-character key ID
  - `APNS_PRIVATE_KEY`: the contents of the `.p8` file
