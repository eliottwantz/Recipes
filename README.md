# Recipes

An iOS app for collecting and cooking recipes, synced with iCloud. Muse extracts recipes and sends them to the app through the Cloudflare Worker in [worker](worker/README.md).

[mise](https://mise.jdx.dev) installs the tools and runs everything below. Run `mise run setup` once, and `mise tasks` to list the tasks.

## Environments

The Debug configuration builds the development app and Release builds the production one. They are separate apps, so both fit on one phone and never share data.

| | Development | Production |
| --- | --- | --- |
| App | Recipes Dev, `com.develiott.Recipes.dev` | Recipes, `com.develiott.Recipes` |
| iCloud | Development | Production |
| Server | `dev.recipes.develiott.com` | `recipes.develiott.com` |
| Links | `recipes-dev://` | `recipes://` |
| Settings | `Configuration/Debug.xcconfig` | `Configuration/Release.xcconfig` |

In Xcode, the **Recipes** scheme runs the development app and **Recipes Release** runs the production one. iCloud sync is off in the simulator.

## Releasing

1. `mise run version minor` when the version changes (or `major`, `patch`, `1.2.0`), then commit. Build numbers are set automatically from the time.
2. `mise run release:testflight` checks, archives, uploads and tags the commit.

## Changing the database

Nothing is in the Production iCloud schema yet, so the schema can still change freely:

1. Edit the "Create tables" migration in `Shared/Storage/Storage.swift` directly. Debug builds notice and start over with an empty database.
2. Make the same change in `Configuration/CloudKit.ckdb`, then run `mise run cloudkit:push`. It only touches the Development schema, and deletes the data of removed fields.

After the first Production deployment, only add migrations, and never change or remove what exists.

From then on, a new table or column has to reach the Production iCloud schema before the release that uses it:

1. Run Recipes Dev on an iPhone and save a record that uses the change. That adds it to the Development schema.
2. `mise run cloudkit:pull`, then review and commit `Configuration/CloudKit.ckdb`.
3. Deploy the schema to Production in the [CloudKit Console](https://icloud.developer.apple.com). This can't be undone: Production fields can never be removed.

Releases stop if Production doesn't match the file.
