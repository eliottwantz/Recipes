# Recipes inbox

Receives recipes from Muse over MCP and holds them until the app has saved them.
It never stores the library: an item is deleted once imported, or after 30 days.

- `POST /mcp`: MCP server with one write-only tool, `create_recipe`. Uses the Muse key created in the app's settings.
- `/v1/*`: used by the app, with a session obtained through Sign in with Apple.

## Environments

Both belong to the same Worker: development is its Preview named `dev`. Each has its own database (see `environments.json`) and secrets, and only accepts its own app.

- `dev`: `https://dev.recipes.develiott.com`, for Recipes Dev
- `prod`: `https://recipes.develiott.com`, for Recipes

## Tasks

- `mise run worker:test`
- `mise run worker:dev` runs it locally
- `mise run worker:deploy dev` (or `prod`) tests, applies new migrations and deploys
- `mise run worker:deploy prod --apns-key <AuthKey_….p8>` also replaces that environment's push key

Expired recipes are cleaned up by a daily cron, which only production runs because Previews don't support cron.
