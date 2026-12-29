# Recipes inbox

Receives recipes and techniques from Muse over MCP and holds them until the app has saved them.
It never stores the library: an item is deleted once imported, or after 30 days.

- `POST /mcp`: MCP server with two write-only tools, `create_recipe` and `create_technique`. Uses the Muse key created in the app's settings.
- `/v1/*`: used by the app, with a session obtained through Sign in with Apple. `GET /v1/inbox` only lists techniques with `?include=techniques`, because versions of the app from before them can't read any item once there's one.

A link is only queued once as a recipe, and once per topic as a technique, so a video that has both gives two items. A technique without a link, from a photo, is only queued once with the same content. The app links them, and merges techniques on the same topic.

## Environments

Both belong to the same Worker: development is its Preview named `dev`. Each has its own database (see `environments.json`) and secrets, and only accepts its own app.

- `dev`: `https://dev.recipes.develiott.com`, for Recipes Dev
- `prod`: `https://recipes.develiott.com`, for Recipes

## Tasks

- `mise run worker:test`
- `mise run worker:dev` runs it locally
- `mise run worker:deploy dev` (or `prod`) tests, applies new migrations and deploys
- `mise run worker:deploy prod --apns-key <AuthKey_….p8>` also replaces that environment's push key

Expired items are cleaned up by a daily cron, which only production runs because Previews don't support cron.
