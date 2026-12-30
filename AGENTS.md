# Agent notes

Read [README.md](README.md) first. It covers the environments, releasing and the database rules. This file adds what an agent needs while working.

## Project

- SwiftUI app for iOS 27 with Liquid Glass, in Swift 6. Data uses SQLiteData (`@FetchAll`, `@FetchOne`) and syncs through CloudKit's SyncEngine. Timers use AlarmKit and ActivityKit. Tests use Swift Testing.
- Targets:
  - `Recipes`: the app.
  - `RecipeShareExtension`: the share extension.
  - `TimerLiveActivity`: the widget extension that shows the timers' Live Activity.
  - `RecipesTests`: the tests.
- `Shared/` holds code used by the app and the share extension. The widget only gets a few files from it, listed as membership exceptions in the project.
- The Cloudflare Worker that receives recipes from Muse is in `worker/`. See [worker/README.md](worker/README.md).
- Techniques (`Technique`, `Views/Technique/`) are how to do something well, without ingredients or servings, so they're never `Recipe`s. A technique's ID derives from its topic slug, and importing another video on the same topic merges it: see `TechniqueDetails.add(to:)`. It never changes what's already there. Editing one keeps its topic, even with another name, and writing one gives it a topic that's still free: see `TechniqueDetails.saveEdits(from:in:)`.
- `MuseSetup.swift` is the prompt that sets Muse up. Its fields and rules have to match the Worker's `recipe.ts` and `technique.ts`. Users only get a new version by sending it to Muse again.
- Planned features are in [TODO.md](TODO.md). Remove one from it when it's built.
- Use `mise run build`, `mise run test` and `mise run check`. `mise tasks` lists the rest.
- Build and test with those tasks, not with the Xcode MCP server, even when a hook suggests it: agents share its selected simulator.
  - `mise run build -q` and `mise run test -q` only print problems. `sweetpad build diagnostics -o json` then shows the last build's errors without building again.
  - To use another simulator, name it: `mise run build "iPhone Air"`.
  - `build` doesn't compile the tests. After changing them, use `test`.
  - Don't run `sweetpad build`, `test` or `run` directly, and don't add build settings to the command line: Xcode and the other tasks then redo each other's work. For logs, crashes and debugging, use the `sweetpad` skill.

## The Xcode project

- Use `xcrun xcodeproj --help` to inspect and change `Recipes.xcodeproj`: targets, groups, build settings, packages and xcconfigs. `xcrun xcodeproj help <subcommand>` explains each subcommand. Don't hand-edit the project file.
- The folders are filesystem-synchronized groups, so a new file joins its folder's target automatically. To add a file to another target, or keep it out of one, use `xcrun xcodeproj group include` or `group exclude`. Example: a `Shared/` file the widget needs.
- The widget extension can't link SQLiteData or the schema. Code it shares, such as App Intents, must only use AlarmKit and Foundation. The app picks up the changes when it reconciles.
- Build settings live in `Configuration/*.xcconfig`. Debug builds the development app and Release builds the production one.

## UI work

- **Test every UI change with a larger Dynamic Type size**, not just the default. Use at least `accessibility-large`. The owner uses a large text size on their iPhone. Layouts that fit at the default size have wrapped or clipped for them.
  - Keep short labels on one line with `.lineLimit(1)`. When a row stops fitting, switch to another layout with `ViewThatFits` or `dynamicTypeSize.isAccessibilitySize` rather than shrinking text.
  - Set the simulator's text size with `agent-device settings text-size <size>`, then relaunch the app. Afterwards, set it back to `large`.
- The tutorial (`Tutorial.swift`, `Views/Tutorial/`) runs on the real recipe and cooking screens, with a recipe that is never saved. When you change those screens, play it again: Settings › Play the tutorial, or Settings › Debug › Show the welcome. Only the control a lesson is about works meanwhile, so give new controls `.disabledInTutorial()`, or `.tutorialTarget(…)` for one with a lesson.
- There are two cooking modes: `RecipeCookingScreen` for one recipe, `MealCookingScreen` for several dishes at once. They share `CookingStepPage` and `HandsFreeButton`, so check both when you change either. What comes next in a meal is decided in `Shared/Model/MealProgress.swift`, which is tested.
- Check dark mode too. The cooking screen is always dark.
- Debug builds have a Debug screen at the bottom of Settings (`DebugScreen.swift`): the push device token, environment and topic for the Push Notifications Console, the server, iCloud and storage values. Add new debugging values there, with `Text(verbatim:)` so they stay out of the string catalog.
- The simulator has no Face ID or TrueDepth camera, so hands-free mode (`FaceTrackingManager.isSupported`) only shows on a real iPhone. iCloud sync is off in the simulator.

## Strings

- The app is in English and French. Every user-facing string needs a French translation in `Localizable.xcstrings`. Strings for `Info.plist` go in `Recipes-InfoPlist.xcstrings`.
- Keep strings used only in `#Preview` out of the catalog. When Xcode marks them stale, that is correct.

## Database

- Follow the README: only add migrations, tables and columns that are nullable or `NOT NULL ON CONFLICT REPLACE DEFAULT …`. Never change a migration that has shipped.
- Sample recipes are seeded in Debug, after the SyncEngine attaches (`SampleRecipes.insertMissing`). Rows written before the sync engine starts are never uploaded.
- Tables that stay on the device, like `cooking_timers`, don't touch the iCloud schema.

## Version control

- The repository uses jj, colocated with git. Use `jj` rather than `git` to commit (`jj describe`, `jj new`, `jj squash`).
- `main` is a bookmark: `jj bookmark set main -r @`. Release builds are tagged `v<version>+<build>`.
- The owner pushes, deploys the Worker and changes the Production CloudKit schema. Don't do any of these for them.
