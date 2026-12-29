# Recipes

An iOS app for collecting and cooking recipes, synced with iCloud. Muse extracts recipes and cooking techniques and sends them to the app through the Cloudflare Worker in [worker](worker/README.md).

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

1. `mise run version minor` when the version changes (or `major`, `patch`, `1.2.0`), then commit. Versions follow semver.
2. Push the commit, then run `mise run release:testflight`. It checks that the commit is on GitHub, archives, uploads, then tags the commit `v<version>+<build>` and pushes the tag. The build number is one more than the highest tagged build, which is why the tag has to reach GitHub.
3. Run `mise run release:testers` to give the build to the Friends&Family testers. It waits until Apple has processed the build, has Claude (Sonnet, with the `claude` CLI) write What to Test from the changes since the previous tag, submits the build for Beta App Review and adds it to the group. What to Test only lists what testers can notice, or says "Bug fixes and improvements." `--notes "<text>"` writes it yourself, `--group <name>` picks another group, and `--dry-run` shows the text and where the build stands without changing anything.

   It uses an App Store Connect API key with the App Manager role, read with the 1Password CLI (`op`) from the item "App Store Connect Key" in the Personal vault: the fields `keyid` and `issuer_id`, and the attached `AuthKey_PB7XZT4HX7.p8`.

## Changing the database

The tables are in the Production iCloud schema, so they can only grow. Fields can never be removed from Production, and older versions of the app keep syncing the old ones.

- Register a new migration in `Shared/Storage/Storage.swift` for every change. Never edit one that has shipped.
- Only add tables or columns. New columns must allow `NULL`, or be `NOT NULL ON CONFLICT REPLACE DEFAULT …`, because records from older versions won't have them. A plain `NOT NULL DEFAULT` isn't enough: those records would fail to sync.
- Never remove, rename or change the type of a table or column. To rename one, add a new column, copy the values in the migration, and stop using the old one.

A new table or column has to reach the Production iCloud schema before the release that uses it:

1. Run Recipes Dev on an iPhone and save a record that uses the change. That adds it to the Development schema.
2. `mise run cloudkit:pull`, then review and commit `Configuration/CloudKit.ckdb`. When the change was already written in the file by hand, the pull should leave it as it is.
3. Deploy the schema to Production in the [CloudKit Console](https://icloud.developer.apple.com). This can't be undone.

`mise run test` fails while the file is missing a synced table or column, and releases stop if Production doesn't match the file. If a new table stays on the device, add it to `localTables` in `RecipesTests/CloudSchemaTests.swift`.
