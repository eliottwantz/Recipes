import Foundation
import SQLiteData
import Testing

@testable import Recipes

struct RecipeEmojiTests {
  @Test(arguments: [
    ("Creamy Mushroom Risotto", "🍚"),
    ("Easy pancakes", "🥞"),
    ("Crêpes au sucre", "🥞"),
    ("Tarte aux pommes", "🥧"),
    ("Thai green curry", "🍛"),
    ("Spaghetti carbonara", "🍝"),
    ("Strawberries and cream", "🍓"),
    ("Grandma's special", RecipeEmoji.fallback),
  ])
  func guessesFromTheName(name: String, emoji: String) {
    #expect(RecipeEmoji.emoji(for: Recipe(id: UUID(), name: name)) == emoji)
  }

  @Test func fallsBackToTheCategory() {
    let recipe = Recipe(id: UUID(), name: "Grandma's special", category: "Soup")
    #expect(RecipeEmoji.emoji(for: recipe) == "🍲")
  }

  @Test func keepsTheSamePaletteForAName() {
    let first = RecipeEmoji.paletteIndex(for: "Creamy Mushroom Risotto", count: 8)
    #expect(first == RecipeEmoji.paletteIndex(for: "Creamy Mushroom Risotto", count: 8))
    #expect((0..<8).contains(first))
  }
}

struct StepIngredientsTests {
  @Test(arguments: [
    ("8 oz cremini mushrooms, sliced", "cremini mushrooms"),
    ("1/2 cup dry white wine", "dry white wine"),
    ("Salt and pepper to taste", "Salt and pepper to taste"),
    ("200 g de farine (type 55)", "de farine"),
  ])
  func namesIngredients(text: String, name: String) {
    #expect(text.ingredientName == name)
  }

  @Test func findsTheIngredientsOfEachStep() {
    let risotto = SampleRecipes.risotto
    let used = risotto.instructions.map { step in
      risotto.ingredients(usedIn: step).map(\.text)
    }
    #expect(used[0] == ["8 oz cremini mushrooms, sliced", "2 tbsp olive oil"])
    #expect(used[1] == ["4 cups vegetable broth"])
    #expect(
      used[2] == ["1 cup arborio rice", "1 shallot, minced", "2 cloves garlic, minced", "2 tbsp butter"])
  }
}

struct IngredientMatchTests {
  @Test func tellsWhatIsMissing() throws {
    let database = try Storage.openDatabase()
    try database.write { try SampleRecipes.insert(in: $0) }
    let matches = try database.read {
      try IngredientMatch.Request(ingredients: "rice, mushrooms, broth").fetch($0)
    }
    let risotto = try #require(matches.first)
    #expect(risotto.recipe.name == "Creamy Mushroom Risotto")
    #expect(risotto.ingredientCount == 3)
    #expect(risotto.totalCount == 10)
    #expect(risotto.missing.first == "shallot")
  }
}

struct InflectionTests {
  @Test func appliesInflection() {
    #expect(String(inflecting: "^[\(1) more](inflect: true)") == "1 more")
    #expect(String(inflecting: "^[\(2) serving](inflect: true)") == "2 servings")
  }
}
