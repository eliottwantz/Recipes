import CoreTransferable
import Foundation
import SQLiteData
import UniformTypeIdentifiers

/// Recipes as a schema.org JSON-LD file, with their photos inside it. The library comes with its
/// techniques.
struct RecipeExport: Transferable {
  enum Contents {
    case library
    /// Leaves out the user's notes and journal, because it is likely to be sent to someone else.
    case recipe(Recipe)
  }

  let contents: Contents

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(exportedContentType: .json) { export in
      @Dependency(\.defaultDatabase) var database
      return SentTransferredFile(try await export.write(from: database))
    }
  }

  /// Writes one recipe at a time, since a library full of photos might not fit in memory.
  @concurrent
  func write(from database: any DatabaseReader) async throws -> URL {
    let ids: [Recipe.ID]
    let filename: String
    switch contents {
    case .library:
      ids = try await database.read { try Recipe.order(by: \.name).select(\.id).fetchAll($0) }
      filename = "Recipes \(Date.now.formatted(.iso8601.year().month().day()))"
    case .recipe(let recipe):
      ids = [recipe.id]
      filename = recipe.name.replacing(#/[/:\\]/#, with: "-")
    }

    let directory = URL.temporaryDirectory.appending(component: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(component: "\(filename).json")
    try Data().write(to: url)
    let file = try FileHandle(forWritingTo: url)
    defer { try? file.close() }

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    var isFirst = true
    if case .library = contents { try file.write(contentsOf: Data("[\n".utf8)) }
    for id in ids {
      guard
        let details = try await database.read({ try RecipeDetails.Request(id: id).fetch($0) })
      else { continue }
      var recipe = SchemaRecipe(details, includesPhotos: true)
      switch contents {
      case .recipe:
        recipe.notes = nil
      case .library:
        (recipe.journal, recipe.original) = try await database.read { db in
          (
            try JournalEntry.newestFirst(for: id).fetchAll(db)
              .map(SchemaRecipe.JournalRecord.init),
            try RecipeOriginal.request(for: id).fetchOne(db)?.version
          )
        }
      }
      if !isFirst { try file.write(contentsOf: Data(",\n".utf8)) }
      isFirst = false
      try file.write(contentsOf: encoder.encode(recipe))
    }
    if case .library = contents {
      // After the recipes, so that restoring them can link the two.
      let techniques = try await database.read { db in
        try Technique.order { ($0.name, $0.id) }.select(\.id).fetchAll(db).compactMap { id in
          try TechniqueDetails.Request(id: id).fetch(db).map { details in
            SchemaTechnique(
              details,
              recipeIDs: try RecipeTechnique.where { $0.techniqueId.eq(id) }.order(by: \.id)
                .select(\.recipeId).fetchAll(db))
          }
        }
      }
      for technique in techniques {
        if !isFirst { try file.write(contentsOf: Data(",\n".utf8)) }
        isFirst = false
        try file.write(contentsOf: encoder.encode(technique))
      }
      try file.write(contentsOf: Data("\n]\n".utf8))
    }
    return url
  }
}

enum RecipeBackup {
  struct Added: Equatable, Sendable {
    var recipes = 0
    var techniques = 0
  }

  /// Adds the recipes and techniques of a file that aren't in the library yet.
  /// - Returns: How many were added.
  @concurrent
  static func restore(from url: URL, into database: any DatabaseWriter) async throws -> Added {
    let data = try Data(contentsOf: url, options: .mappedIfSafe)
    var found = false
    var added = Added()
    for part in parts(of: data) {
      for json in (try? JSONDecoder().decode(JSONValue.self, from: part))?.elements ?? [] {
        if SchemaTechnique.isTechnique(json) {
          let source = SchemaTechnique(json)
          guard source.name != nil else { continue }
          found = true
          if try await database.write({ try restore(source, in: $0) }) { added.techniques += 1 }
          continue
        }
        let source = SchemaRecipe(json)
        guard source.name != nil else { continue }
        found = true

        if let id = source.id {
          let exists = try await database.read { try Recipe.find(id).fetchOne($0) != nil }
          if exists { continue }
        }
        let details = await RecipeImporter().details(for: source)
        let journal = source.journal.enumerated().map { index, record in
          JournalEntry(record, id: details.id.derived("journal", index), recipeId: details.id)
        }
        try await database.write { db in
          try details.save(in: db)
          for entry in journal { try JournalEntry.upsert { entry }.execute(db) }
          if let original = source.original {
            try RecipeOriginal.upsert {
              RecipeOriginal(
                id: details.id.derived("original", 0), recipeId: details.id, content: original.json)
            }.execute(db)
          }
        }
        added.recipes += 1
      }
    }
    guard found else { throw RestoreError.noRecipes }
    return added
  }

  private static func restore(_ source: SchemaTechnique, in db: Database) throws -> Bool {
    let details = TechniqueDetails(source)
    guard try Technique.find(details.id).fetchCount(db) == 0 else { return false }
    try details.add(to: db)
    for id in source.recipeIDs where try Recipe.find(id).fetchCount(db) > 0 {
      try RecipeTechnique.link(id, details.id, in: db)
    }
    return true
  }

  /// The app writes one recipe per line, so its own files can be read without decoding every
  /// photo at once. Any other JSON is read as a whole.
  private static func parts(of data: Data) -> [Data] {
    let lines = data.split(separator: UInt8(ascii: "\n"))
    guard lines.count > 2, lines.first == Data("[".utf8), lines.last == Data("]".utf8),
      lines[1].first == UInt8(ascii: "{"),
      lines.dropFirst().dropLast(2).allSatisfy({ $0.suffix(2) == Data("},".utf8) })
    else { return [data] }
    return lines.dropFirst().dropLast().map {
      $0.last == UInt8(ascii: ",") ? $0.dropLast() : $0
    }
  }

  enum RestoreError: LocalizedError {
    case noRecipes

    var errorDescription: String? { String(localized: "This file has no recipes.") }
  }
}

extension SchemaRecipe.JournalRecord {
  init(_ entry: JournalEntry) {
    self.init(
      date: entry.cookedAt, rating: entry.rating, note: entry.note,
      photo: entry.photoData.isEmpty
        ? nil : "data:image/jpeg;base64," + entry.photoData.base64EncodedString())
  }
}

extension JournalEntry {
  init(_ record: SchemaRecipe.JournalRecord, id: UUID, recipeId: Recipe.ID) {
    self.init(
      id: id, recipeId: recipeId, cookedAt: record.date, rating: record.rating, note: record.note)
    if let photo = record.photo, let comma = photo.firstIndex(of: ","),
      let data = Data(base64Encoded: String(photo[photo.index(after: comma)...]))
    {
      setPhoto(from: data)
    }
  }

  /// Shrinks the photo like the recipe's own. Leaves the entry as it is for data that isn't one.
  mutating func setPhoto(from imageData: Data) {
    guard let photo = RecipePhoto(recipeId: recipeId, imageData: imageData) else { return }
    photoData = photo.photoData
    thumbnailData = photo.thumbnailData
  }
}
