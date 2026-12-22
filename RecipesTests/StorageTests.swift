import Foundation
import SQLiteData
import Testing

@testable import Recipes

struct StorageTests {
  private let database: any DatabaseWriter

  init() throws {
    database = try Storage.openDatabase()
  }

  private func save(_ details: RecipeDetails) throws {
    try database.write { try details.save(in: $0) }
  }

  private func fetch(_ id: Recipe.ID) throws -> RecipeDetails? {
    try database.read { try RecipeDetails.Request(id: id).fetch($0) }
  }

  private func search(_ text: String) throws -> [String] {
    try database.read { try Recipe.matching(text).order(by: \.name).select(\.name).fetchAll($0) }
  }

  @Test func savesEveryPartOfAnEdit() throws {
    var details = SampleRecipes.risotto
    details.photos = [
      RecipePhoto(id: UUID(), recipeId: details.id, photoData: Data([1])),
      RecipePhoto(id: UUID(), recipeId: details.id, photoData: Data([2])),
    ]
    try save(details)

    details.recipe.notes = "Less salt"
    details.recipe.nutrition?.calories = 400
    details.recipe.website = "https://example.com/other"
    details.photos.remove(at: 0)
    details.photos.append(
      RecipePhoto(id: UUID(), recipeId: details.id, thumbnailData: Data([4]), photoData: Data([3])))
    details.ingredients.swapAt(0, 1)
    details.ingredients.remove(at: 2)
    details.instructions[0].section = nil
    try save(details)

    let saved = try #require(try fetch(details.id))
    #expect(saved.recipe.notes == "Less salt")
    #expect(saved.recipe.nutrition?.calories == 400)
    #expect(saved.recipe.website == "https://example.com/other")
    #expect(saved.photos.map(\.photoData) == [Data([2]), Data([3])])
    #expect(saved.ingredients.map(\.id) == details.ingredients.map(\.id))
    #expect(saved.instructions[0].section == nil)
    #expect(saved.recipe.updatedAt > saved.recipe.createdAt)
  }

  @Test func onlyWritesChangedRows() throws {
    try save(SampleRecipes.risotto)
    var details = try #require(try fetch(SampleRecipes.risotto.id))
    let changes = { try database.read { try Int.fetchOne($0, sql: "SELECT total_changes()")! } }

    var before = try changes()
    try save(details)
    #expect(try changes() == before)

    details.ingredients[0].text = "5 cups vegetable broth"
    before = try changes()
    try save(details)
    // The ingredient, and the date on the recipe.
    #expect(try changes() == before + 2)
  }

  /// iCloud can deliver rows without some of their fields.
  @Test func readsRowsMadeOfDefaults() throws {
    let id = UUID()
    let recipeId = id.uuidString.lowercased()
    try database.write { db in
      try db.execute(sql: "INSERT INTO recipes (id) VALUES (?)", arguments: [recipeId])
      for table in [
        "recipe_ingredients", "recipe_instructions", "recipe_photos", "recipe_journal_entries",
        "recipe_originals",
      ] {
        try db.execute(sql: "INSERT INTO \(table) (recipeId) VALUES (?)", arguments: [recipeId])
      }
    }
    let details = try #require(try fetch(id))
    #expect(abs(details.recipe.createdAt.timeIntervalSinceNow) < 60)
    #expect(details.ingredients.count == 1)
    #expect(details.instructions.count == 1)
    #expect(details.photos.count == 1)
    let journal = try database.read { try JournalEntry.newestFirst(for: id).fetchAll($0) }
    #expect(journal.map(\.rating) == [0])
    let original = try database.read { try RecipeOriginal.request(for: id).fetchOne($0) }
    #expect(original != nil && original?.version == nil)
  }

  @Test func dropsEmptyRowsAndNumbersTheRest() throws {
    var details = RecipeDetails.empty
    details.recipe.name = "  Soup "
    details.recipe.notes = "  "
    details.ingredients = ["Water", "  ", "Salt"].map {
      RecipeIngredient(id: UUID(), recipeId: details.id, text: $0)
    }
    try save(details)
    let saved = try #require(try fetch(details.id))
    #expect(saved.recipe.name == "Soup")
    #expect(saved.recipe.notes == nil)
    #expect(saved.ingredients.map(\.text) == ["Water", "Salt"])
    #expect(saved.ingredients.map(\.position) == [0, 1])
  }

  @Test func readingAMissingRecipeGivesNothing() throws {
    #expect(try fetch(UUID()) == nil)
  }

  @Test func deletingARecipeDeletesItsRows() throws {
    try save(SampleRecipes.risotto)
    try database.write { try Recipe.find(SampleRecipes.risotto.id).delete().execute($0) }
    #expect(try database.read { try RecipeIngredient.fetchCount($0) } == 0)
  }

  @Test func seedsOnlyTheMissingSampleRecipes() throws {
    var risotto = SampleRecipes.risotto
    risotto.recipe.name = "My risotto"
    try save(risotto)

    try database.write { try SampleRecipes.insertMissing(in: $0) }

    #expect(try database.read { try Recipe.fetchCount($0) } == SampleRecipes.all.count)
    #expect(try fetch(risotto.id)?.recipe.name == "My risotto")
  }

  @Test(arguments: [
    (
      "",
      [
        "Creamy Mushroom Risotto", "Crème & one-pot soup", "Heirloom Tomato Bruschetta",
        "Thai Green Curry", "Weeknight Shakshuka",
      ]
    ),
    ("risotto", ["Creamy Mushroom Risotto"]),
    ("ba", ["Heirloom Tomato Bruschetta", "Thai Green Curry"]),
    ("garlic butter", ["Creamy Mushroom Risotto"]),
    ("CREME", ["Crème & one-pot soup"]),
    ("& one-pot", ["Crème & one-pot soup"]),
    ("italian basil", ["Heirloom Tomato Bruschetta"]),
    ("100%", []),
    ("\"", []),
  ])
  func searches(text: String, names: [String]) throws {
    try database.write { try SampleRecipes.insert(in: $0) }
    var soup = RecipeDetails.empty
    soup.recipe.name = "Crème & one-pot soup"
    try save(soup)
    #expect(try search(text) == names)
  }
}
