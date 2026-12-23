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
    ("200 g de farine (type 55)", "farine"),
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

  @Test(arguments: [
    ("Couper le pain en tranches.", ["1/2 lb de bacon en tranches", "1 pain"], ["1 pain"]),
    ("Garnir avec le bacon cuit.", ["1/2 lb de bacon en tranches", "1 pain"], ["1/2 lb de bacon en tranches"]),
    ("Faire revenir les oignons.", ["2 oignons", "3 oignons verts"], ["2 oignons"]),
    ("Parsemer d'oignons verts.", ["2 oignons", "3 oignons verts"], ["3 oignons verts"]),
    ("Fry the onions.", ["1 red onion", "1 yellow onion"], ["1 red onion", "1 yellow onion"]),
    ("Fry the mushrooms.", ["8 oz cremini mushrooms", "1 oz dried porcini mushrooms"],
      ["8 oz cremini mushrooms", "1 oz dried porcini mushrooms"]),
    ("Pour in the stock.", ["2 cups chicken stock", "1 lb chicken thighs"], ["2 cups chicken stock"]),
    ("Brown the chicken.", ["2 cups chicken stock", "1 lb chicken thighs"], ["1 lb chicken thighs"]),
    ("Top with parmesan.", ["1/2 cup parmesan cheese", "1 cup cream cheese"], ["1/2 cup parmesan cheese"]),
    ("Add the lemon juice.", ["1 lemon", "2 tbsp olive oil"], ["1 lemon"]),
    ("Simmer the sauce.", ["2 tbsp soy sauce"], []),
    ("Fold in the flour mixture.", ["2 cups flour"], []),
  ])
  func findsOnlyWhatAStepMentions(step: String, ingredients: [String], used: [String]) {
    var recipe = RecipeDetails.empty
    recipe.ingredients = ingredients.map {
      RecipeIngredient(id: UUID(), recipeId: recipe.id, text: $0)
    }
    let step = RecipeInstruction(id: UUID(), recipeId: recipe.id, text: step)
    #expect(recipe.ingredients(usedIn: step).map(\.text) == used)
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

struct PluralTests {
  @Test(arguments: [
    ("en", 1, "Delete 1 recipe?", "1 serving", "1 more"),
    ("en", 2, "Delete 2 recipes?", "2 servings", "2 more"),
    ("fr", 1, "Supprimer 1 recette ?", "1 portion", "1 autre"),
    ("fr", 2, "Supprimer 2 recettes ?", "2 portions", "2 autres"),
  ])
  func agreesWithTheCount(
    language: String, count: Int, deletion: String, servings: String, more: String
  ) throws {
    let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
    let bundle = try #require(Bundle(path: path))
    // French puts a no-break space before the question mark.
    let title = String(localized: "Delete \(count) recipes?", bundle: bundle)
      .replacing("\u{A0}", with: " ").replacing("\u{202F}", with: " ")
    #expect(title == deletion)
    #expect(String(localized: "\(count) servings", bundle: bundle) == servings)
    #expect(String(localized: "\(count) more", bundle: bundle) == more)
  }
}
