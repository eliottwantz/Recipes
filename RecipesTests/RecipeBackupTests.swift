import Foundation
import SQLiteData
import Testing
import UIKit

@testable import Recipes

struct RecipeBackupTests {
  private func sampleLibrary() throws -> any DatabaseWriter {
    let database = try Storage.openDatabase()
    var risotto = SampleRecipes.risotto
    risotto.recipe.notes = "Private"
    let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).pngData {
      UIColor.green.setFill()
      $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
    }
    risotto.photos = [try #require(RecipePhoto(recipeId: risotto.id, imageData: image))]
    try database.write { [risotto] db in
      try SampleRecipes.bruschetta.save(in: db)
      try risotto.save(in: db)
      try JournalEntry.insert {
        JournalEntry(
          id: UUID(), recipeId: risotto.id, cookedAt: Date(timeIntervalSince1970: 1_700_000_000),
          rating: 4, note: "Less salt", photoData: risotto.photos[0].photoData)
      }.execute(db)
      try RecipeOriginal.insert {
        RecipeOriginal(
          id: UUID(), recipeId: risotto.id,
          content: RecipeVersion(SampleRecipes.bruschetta).json)
      }.execute(db)
    }
    return database
  }

  @Test func restoresAnExportedLibrary() async throws {
    let original = try sampleLibrary()
    let file = try await RecipeExport(contents: .library).write(from: original)
    let copy = try Storage.openDatabase()
    #expect(try await RecipeBackup.restore(from: file, into: copy) == 2)
    #expect(try await RecipeBackup.restore(from: file, into: copy) == 0)

    let request = RecipeDetails.Request(id: SampleRecipes.risotto.id)
    let before = try #require(try await original.read { try request.fetch($0) })
    let after = try #require(try await copy.read { try request.fetch($0) })
    #expect(after.recipe.notes == "Private")
    #expect(after.recipe.nutrition == before.recipe.nutrition)
    #expect(after.ingredients == before.ingredients)
    #expect(after.instructions == before.instructions)
    #expect(after.photos.count == 1)
    let keptOriginal = try await copy.read { try RecipeOriginal.all.fetchOne($0) }
    #expect(keptOriginal?.version == RecipeVersion(SampleRecipes.bruschetta))
    let journal = try await copy.read { try JournalEntry.all.fetchAll($0) }
    #expect(journal.map(\.note) == ["Less salt"])
    #expect(journal.map(\.rating) == [4])
    #expect(journal.map(\.cookedAt) == [Date(timeIntervalSince1970: 1_700_000_000)])
    #expect(journal.allSatisfy { !$0.photoData.isEmpty && !$0.thumbnailData.isEmpty })
    #expect(abs(after.recipe.createdAt.timeIntervalSince(before.recipe.createdAt)) < 1)
  }

  @Test func exportsOneRecipeWithoutNotes() async throws {
    let database = try sampleLibrary()
    let file = try await RecipeExport(contents: .recipe(SampleRecipes.risotto.recipe))
      .write(from: database)
    #expect(file.lastPathComponent == "Creamy Mushroom Risotto.json")
    let recipe = try JSONDecoder().decode(SchemaRecipe.self, from: Data(contentsOf: file))
    #expect(recipe.name == "Creamy Mushroom Risotto")
    #expect(recipe.notes == nil)
    #expect(recipe.journal.isEmpty)
    #expect(recipe.original == nil)
    #expect(recipe.images.count == 1)
  }

  @Test func restoresPrettyPrintedFiles() async throws {
    let file = URL.temporaryDirectory.appending(component: "\(UUID()).json")
    try Data("[\n  {\n    \"name\": \"Soup\"\n  },\n  {\n    \"name\": \"Stew\"\n  }\n]".utf8)
      .write(to: file)
    let database = try Storage.openDatabase()
    #expect(try await RecipeBackup.restore(from: file, into: database) == 2)
  }

  @Test func refusesFilesWithoutRecipes() async throws {
    let file = URL.temporaryDirectory.appending(component: "\(UUID()).json")
    try Data("not json".utf8).write(to: file)
    let database = try Storage.openDatabase()
    await #expect(throws: RecipeBackup.RestoreError.self) {
      try await RecipeBackup.restore(from: file, into: database)
    }
  }

  @Test(arguments: [
    ("mushrooms, rice", ["Creamy Mushroom Risotto"]),
    ("Tomatoes garlic", ["Heirloom Tomato Bruschetta", "Creamy Mushroom Risotto"]),
    ("tomato", ["Heirloom Tomato Bruschetta"]),
    ("chocolate", []),
    ("", []),
  ])
  func findsRecipesByIngredients(text: String, names: [String]) throws {
    let database = try sampleLibrary()
    let matches = try database.read { try IngredientMatch.Request(ingredients: text).fetch($0) }
    #expect(matches.map(\.recipe.name) == names)
  }
}
