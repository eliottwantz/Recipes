import Foundation
import Testing

@testable import Recipes

struct SchemaRecipeTests {
  private func read(_ json: String) throws -> SchemaRecipe {
    try JSONDecoder().decode(SchemaRecipe.self, from: Data(json.utf8))
  }

  @Test func readsARichRecipe() throws {
    let recipe = try read(
      """
      {
        "@type": "Recipe", "name": " Cr&egrave;me br&ucirc;l&eacute;e ",
        "description": "<p>Rich &amp; creamy.</p><p>Make ahead.</p>",
        "author": [{"@type": "Person", "name": "Ada"}, {"name": "Bo"}],
        "image": [{"@type": "ImageObject", "url": "https://example.com/a.jpg"}, "b.jpg"],
        "recipeCategory": ["Dessert"], "recipeCuisine": "French", "keywords": "eggs, cream",
        "recipeYield": ["6", "6 ramekins"],
        "prepTime": "PT20M", "cookTime": "P0DT1H5M", "totalTime": "PT1H25M",
        "recipeIngredient": ["500&nbsp;ml cream", "  6 egg   yolks "],
        "recipeInstructions": [
          {"@type": "HowToSection", "name": "Custard", "itemListElement": [
            {"@type": "HowToStep", "text": "Warm the cream.\\r\\nDon't boil it."},
            {"@type": "HowToStep", "name": "Whisk", "text": "Whisk the yolks."}]},
          {"@type": "HowToStep", "text": "Bake."}, "Chill."],
        "nutrition": {"calories": "2,167 kJ", "fatContent": "38 g", "sodiumContent": "0.7 g",
          "proteinContent": 6, "servingSize": "1 ramekin"}
      }
      """)
    #expect(recipe.name == "Crème brûlée")
    #expect(recipe.description == "Rich & creamy.\nMake ahead.")
    #expect(recipe.author == "Ada, Bo")
    #expect(recipe.images == ["https://example.com/a.jpg", "b.jpg"])
    #expect(recipe.yield == "6 ramekins")
    #expect(recipe.servings == 6)
    #expect(recipe.prepMinutes == 20)
    #expect(recipe.cookMinutes == 65)
    #expect(recipe.ingredients == ["500\u{A0}ml cream", "6 egg yolks"])
    #expect(
      recipe.steps == [
        .init(section: "Custard", text: "Warm the cream. Don't boil it."),
        .init(section: "Custard", text: "Whisk the yolks."),
        .init(text: "Bake."),
        .init(text: "Chill."),
      ])
    #expect(
      recipe.nutrition
        == Nutrition(
          servingSize: "1 ramekin", calories: 518, fatContent: 38, proteinContent: 6,
          sodiumContent: 700))
  }

  @Test func splitsInstructionsGivenAsOneText() throws {
    let recipe = try read(
      #"{"name": "Toast", "recipeInstructions": "<ol><li>Slice.</li><li>Toast.</li></ol>"}"#)
    #expect(recipe.steps.map(\.text) == ["Slice.", "Toast."])
  }

  @Test(arguments: [
    ("PT45M", 45), ("PT1H30M", 90), ("P1DT2H", 1560), ("PT90S", 2), ("PT1.5H", 90),
    ("P0Y0M0DT0H35M0.000S", 35), ("30 minutes", 30), ("PT0M", nil), ("soon", nil),
  ])
  func readsDurations(text: String, minutes: Int?) {
    #expect(SchemaRecipe.minutes(from: text) == minutes)
  }

  @Test func survivesExportAndImport() throws {
    var original = SampleRecipes.risotto
    original.recipe.notes = "Use <less> salt\nnext time"
    original.recipe.yield = "1 large pan"
    let data = try JSONEncoder().encode(SchemaRecipe(original, includesPhotos: false))
    var copy = RecipeDetails(try JSONDecoder().decode(SchemaRecipe.self, from: data))
    copy.recipe.createdAt = original.recipe.createdAt
    copy.recipe.updatedAt = original.recipe.updatedAt
    // "1 large pan" also looks like a number of servings.
    copy.recipe.servings = original.recipe.servings
    #expect(copy == original)
  }

  @Test func exportsStandardSchema() throws {
    let data = try JSONEncoder().encode(SchemaRecipe(SampleRecipes.risotto, includesPhotos: false))
    let json = try JSONDecoder().decode(JSONValue.self, from: data)
    #expect(json["@context"]?.string == "https://schema.org")
    #expect(json["@type"]?.string == "Recipe")
    #expect(json["cookTime"]?.string == "PT35M")
    #expect(json["nutrition"]?["sodiumContent"]?.string == "640 mg")
    #expect(json["recipeInstructions"]?.elements.map { $0["@type"]?.string } == [
      "HowToSection", "HowToSection",
    ])
  }

  @Test func ignoresYieldsThatOnlyRepeatTheServings() {
    for yield in ["4", "4 servings", "Serves 4", "pour 4 personnes"] {
      #expect(RecipeDetails(SchemaRecipe(yield: yield, servings: 4)).recipe.yield == nil)
    }
    #expect(RecipeDetails(SchemaRecipe(yield: "24 cookies")).recipe.yield == "24 cookies")
  }
}
