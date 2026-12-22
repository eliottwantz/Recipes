import Foundation
import SQLiteData
import Testing

@testable import Recipes

struct RecipeVersionTests {
  private let database: any DatabaseWriter
  private var details = SampleRecipes.risotto

  init() throws {
    database = try Storage.openDatabase()
    details.recipe.website = "https://example.com/risotto"
    try save(details)
  }

  private func save(_ details: RecipeDetails) throws {
    try database.write { try details.saveEdits(in: $0) }
  }

  private func original() throws -> RecipeVersion? {
    try database.read { try RecipeOriginal.request(for: details.id).fetchOne($0)?.version }
  }

  @Test func keepsTheOriginalOnce() throws {
    #expect(try original() == nil)

    var edited = details
    edited.ingredients[0].text = "5 cups vegetable broth"
    try save(edited)
    #expect(try original() == RecipeVersion(details))

    edited.instructions.removeLast()
    try save(edited)
    #expect(try original() == RecipeVersion(details))
    #expect(try database.read { try RecipeOriginal.fetchCount($0) } == 1)

    // Changed back by hand.
    try save(details)
    #expect(try original() == nil)
  }

  @Test func ignoresNotesAndTheUsersOwnRecipes() throws {
    var edited = details
    edited.recipe.notes = "Lovely"
    try save(edited)
    #expect(try original() == nil)

    var own = SampleRecipes.bruschetta
    own.recipe.website = nil
    own.recipe.author = nil
    try save(own)
    own.ingredients.removeLast()
    try save(own)
    #expect(try database.read { try RecipeOriginal.fetchCount($0) } == 0)
  }

  @Test func restoresTheOriginal() throws {
    var edited = details
    edited.recipe.servings = 9
    edited.recipe.notes = "Lovely"
    edited.ingredients.removeFirst(2)
    edited.instructions[1].text = "Something else"
    try save(edited)

    let version = try #require(try original())
    let restored = edited.restoring(version)
    #expect(RecipeVersion(restored) == RecipeVersion(details))
    #expect(restored.recipe.notes == "Lovely")
    try save(restored)
    #expect(try original() == nil)
  }

  @Test func comparesLists() {
    let lines = DiffLine.compare(["flour", "salt", "eggs"], ["flour", "less salt", "eggs", "milk"])
    #expect(lines.map(\.text) == ["flour", "salt", "less salt", "eggs", "milk"])
    #expect(lines.map(\.change) == [.same, .removed, .added, .same, .added])
    #expect(DiffLine.compare([], []) == [])
  }
}
