import Foundation
import SQLiteData
import os

enum Storage {
  private static let filename = "Library.sqlite"

  /// - Parameter startsSync: Whether this process talks to iCloud. Every process records its
  ///   changes for sync, but only the app may send them, since two sync engines would overwrite
  ///   each other's state.
  static func bootstrap(startsSync: Bool) throws {
    try prepareDependencies {
      let directory = try sharedDirectory()
      removeLegacyDatabase(in: directory)
      let database = try openDatabase(at: directory.appending(component: filename))
      $0.defaultDatabase = database

      // Debug builds sync with the Development iCloud environment, which is also what adds new
      // tables and columns to its schema. Simulators have no iCloud account.
      #if !targetEnvironment(simulator)
        $0.defaultSyncEngine = try SyncEngine(
          for: database,
          tables: Recipe.self,
          RecipeIngredient.self,
          RecipeInstruction.self,
          RecipePhoto.self,
          JournalEntry.self,
          RecipeOriginal.self,
          Technique.self,
          TechniqueItem.self,
          TechniqueSource.self,
          RecipeTechnique.self,
          startImmediately: startsSync
        )
      #endif

      // After the sync engine, which only sends the changes it sees being made. Only in the app,
      // which is the one to notice and send changes.
      #if DEBUG
        if startsSync {
          try database.write { db in
            try SampleRecipes.insertMissing(in: db)
            try SampleTechniques.insertMissing(in: db)
            #if !targetEnvironment(simulator)
              try SampleRecipes.sendUnsent(in: db)
            #endif
          }
        }
      #endif
    }
  }

  // MARK: - Changes from the share extension

  private static let extensionChangesKey = "hasUnsentExtensionChanges"
  private static var sharedDefaults: UserDefaults? { UserDefaults(suiteName: Constants.appGroupID) }

  static func noteChangesFromExtension() {
    sharedDefaults?.set(true, forKey: extensionChangesKey)
  }

  /// Nothing notices changes made by another process by itself: queries have to be told, and a
  /// sync engine only looks for them when it starts.
  static func handleChangesFromExtension() async {
    guard let sharedDefaults, sharedDefaults.bool(forKey: extensionChangesKey) else { return }
    sharedDefaults.removeObject(forKey: extensionChangesKey)
    @Dependency(\.defaultDatabase) var database
    await withErrorReporting {
      try await database.write { try $0.notifyChanges(in: .fullDatabase) }
    }
    #if !targetEnvironment(simulator)
      @Dependency(\.defaultSyncEngine) var syncEngine
      syncEngine.stop()
      await withErrorReporting { try await syncEngine.start() }
    #endif
  }

  // MARK: - Database

  /// A migrated database. Tests pass no URL to get one in memory.
  static func openDatabase(at url: URL? = nil) throws -> any DatabaseWriter {
    var configuration = Configuration()
    configuration.foreignKeysEnabled = true
    configuration.prepareDatabase { db in
      db.add(function: $textContains)
      #if DEBUG
        db.trace(options: .profile) { logger.debug("\($0.expandedDescription)") }
      #endif
    }
    guard let url else {
      let database = try DatabaseQueue(configuration: configuration)
      try migrator.migrate(database)
      return database
    }

    let database = try SQLiteData.defaultDatabase(path: url.path, configuration: configuration)
    try migrator.migrate(database)
    return database
  }

  static let migrator: DatabaseMigrator = {
    var migrator = DatabaseMigrator()
    // These tables are in the Production iCloud schema. Never edit a migration: register a new one
    // for every change, and only add tables or columns (see "Changing the database" in the README).
    //
    // iCloud can deliver rows without some of their fields, which then get these defaults. Each one
    // has to be readable: a single row that isn't makes every query that includes it fail.
    migrator.registerMigration("Create tables") { db in
      try #sql(
        """
        CREATE TABLE "recipes" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "summary" TEXT,
          "author" TEXT,
          "category" TEXT,
          "cuisine" TEXT,
          "keywords" TEXT,
          "website" TEXT,
          "yield" TEXT,
          "servings" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "prepTimeMinutes" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "cookTimeMinutes" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "nutrition" TEXT,
          "notes" TEXT,
          "createdAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (strftime('%Y-%m-%d %H:%M:%f', 'now')),
          "updatedAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (strftime('%Y-%m-%d %H:%M:%f', 'now'))
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE TABLE "recipe_ingredients" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "recipeId" TEXT NOT NULL REFERENCES "recipes"("id") ON DELETE CASCADE,
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "text" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE TABLE "recipe_instructions" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "recipeId" TEXT NOT NULL REFERENCES "recipes"("id") ON DELETE CASCADE,
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "section" TEXT,
          "text" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE TABLE "recipe_photos" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "recipeId" TEXT NOT NULL REFERENCES "recipes"("id") ON DELETE CASCADE,
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "thumbnailData" BLOB NOT NULL ON CONFLICT REPLACE DEFAULT (x''),
          "photoData" BLOB NOT NULL ON CONFLICT REPLACE DEFAULT (x'')
        ) STRICT
        """
      ).execute(db)
      for table in ["recipe_ingredients", "recipe_instructions", "recipe_photos"] {
        try #sql(
          """
          CREATE INDEX "\(raw: table)_recipeId" ON "\(raw: table)"("recipeId", "position")
          """
        ).execute(db)
      }
      try #sql(
        """
        CREATE TABLE "cooking_timers" (
          "id" TEXT PRIMARY KEY NOT NULL,
          "recipeId" TEXT NOT NULL,
          "recipeName" TEXT NOT NULL,
          "instructionStep" INTEGER,
          "endDate" TEXT NOT NULL
        ) STRICT
        """
      ).execute(db)
    }
    // Timers stay on the device, so this doesn't change the iCloud schema.
    migrator.registerMigration("Add timer lengths and pauses") { db in
      try #sql(
        """
        ALTER TABLE "cooking_timers" ADD COLUMN "durationSeconds" INTEGER NOT NULL DEFAULT 0
        """
      ).execute(db)
      try #sql(
        """
        ALTER TABLE "cooking_timers" ADD COLUMN "pausedRemainingSeconds" INTEGER
        """
      ).execute(db)
    }
    migrator.registerMigration("Add the cooking journal") { db in
      try #sql(
        """
        CREATE TABLE "recipe_journal_entries" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "recipeId" TEXT NOT NULL REFERENCES "recipes"("id") ON DELETE CASCADE,
          "cookedAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (strftime('%Y-%m-%d %H:%M:%f', 'now')),
          "rating" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "note" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "thumbnailData" BLOB NOT NULL ON CONFLICT REPLACE DEFAULT (x''),
          "photoData" BLOB NOT NULL ON CONFLICT REPLACE DEFAULT (x'')
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE INDEX "recipe_journal_entries_recipeId"
        ON "recipe_journal_entries"("recipeId", "cookedAt")
        """
      ).execute(db)
    }
    migrator.registerMigration("Keep the original of edited recipes") { db in
      try #sql(
        """
        CREATE TABLE "recipe_originals" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "recipeId" TEXT NOT NULL REFERENCES "recipes"("id") ON DELETE CASCADE,
          "createdAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (strftime('%Y-%m-%d %H:%M:%f', 'now')),
          "content" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE INDEX "recipe_originals_recipeId" ON "recipe_originals"("recipeId", "createdAt")
        """
      ).execute(db)
    }
    migrator.registerMigration("Remember which time a timer is for") { db in
      try #sql(
        """
        ALTER TABLE "cooking_timers" ADD COLUMN "stepTime" INTEGER
        """
      ).execute(db)
    }
    migrator.registerMigration("Add techniques") { db in
      try #sql(
        """
        CREATE TABLE "techniques" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "topic" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "name" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "summary" TEXT,
          "appliesTo" TEXT,
          "tools" TEXT,
          "keywords" TEXT,
          "createdAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (strftime('%Y-%m-%d %H:%M:%f', 'now')),
          "updatedAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (strftime('%Y-%m-%d %H:%M:%f', 'now'))
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE TABLE "technique_items" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "techniqueId" TEXT NOT NULL REFERENCES "techniques"("id") ON DELETE CASCADE,
          "position" INTEGER NOT NULL ON CONFLICT REPLACE DEFAULT 0,
          "kind" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT '',
          "label" TEXT,
          "text" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE INDEX "technique_items_techniqueId" ON "technique_items"("techniqueId", "position")
        """
      ).execute(db)
      try #sql(
        """
        CREATE TABLE "technique_sources" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "techniqueId" TEXT NOT NULL REFERENCES "techniques"("id") ON DELETE CASCADE,
          "url" TEXT,
          "author" TEXT,
          "createdAt" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT (strftime('%Y-%m-%d %H:%M:%f', 'now')),
          "content" TEXT NOT NULL ON CONFLICT REPLACE DEFAULT ''
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE INDEX "technique_sources_techniqueId" ON "technique_sources"("techniqueId", "createdAt")
        """
      ).execute(db)
      try #sql(
        """
        CREATE TABLE "recipe_techniques" (
          "id" TEXT PRIMARY KEY NOT NULL ON CONFLICT REPLACE DEFAULT (uuid()),
          "recipeId" TEXT NOT NULL REFERENCES "recipes"("id") ON DELETE CASCADE,
          "techniqueId" TEXT NOT NULL REFERENCES "techniques"("id") ON DELETE CASCADE
        ) STRICT
        """
      ).execute(db)
      try #sql(
        """
        CREATE INDEX "recipe_techniques_recipeId" ON "recipe_techniques"("recipeId")
        """
      ).execute(db)
      try #sql(
        """
        CREATE INDEX "recipe_techniques_techniqueId" ON "recipe_techniques"("techniqueId")
        """
      ).execute(db)
    }
    return migrator
  }()

  // MARK: - Files

  private static func sharedDirectory() throws -> URL {
    guard
      let url = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: Constants.appGroupID)
    else { throw StorageError.missingAppGroupContainer }
    return url
  }

  /// Builds before 1.0.0 kept their data in another file.
  private static func removeLegacyDatabase(in directory: URL) {
    removeDatabase("Recipes.sqlite", in: directory)
  }

  /// Removes a database with its journal and sync metadata, which are files next to it.
  private static func removeDatabase(_ filename: String, in directory: URL) {
    let metadataPrefix = ".\(filename.replacing(".sqlite", with: "")).metadata"
    let files = try? FileManager.default.contentsOfDirectory(atPath: directory.path)
    for file in files ?? [] where file.hasPrefix(filename) || file.hasPrefix(metadataPrefix) {
      try? FileManager.default.removeItem(at: directory.appending(component: file))
    }
  }
}

/// Whether a text contains a word, ignoring case and accents: "creme" finds "Crème".
@DatabaseFunction(isDeterministic: true)
func textContains(_ text: String, _ word: String) -> Bool {
  text.localizedStandardContains(word)
}

enum StorageError: LocalizedError {
  case missingAppGroupContainer

  var errorDescription: String? {
    String(localized: "The app's storage could not be found.")
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "Storage")
