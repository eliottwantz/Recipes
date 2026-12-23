import Foundation
import Testing

@testable import Recipes

struct StepAmountTests {
  private func steps(
    _ ingredients: [String], _ steps: [String], scale: Double = 1, metric: Bool = true
  ) -> [String] {
    var details = RecipeDetails.empty
    details.ingredients = ingredients.map {
      RecipeIngredient(id: UUID(), recipeId: details.id, text: $0)
    }
    details.instructions = steps.map {
      RecipeInstruction(id: UUID(), recipeId: details.id, text: $0)
    }
    return details.stepTexts(scaledBy: scale, metric: metric).map {
      $0.replacing("\u{A0}", with: " ")
    }
  }

  @Test(arguments: [
    ("2 cups flour", "Add the flour and stir.", "Add the flour (240 g) and stir."),
    ("2 tbsp olive oil", "Heat the oil in a pan.", "Heat the oil (30 ml) in a pan."),
    ("2 cloves garlic, minced", "Fry garlic.", "Fry garlic (2 cloves)."),
    ("2 cloves garlic", "Peel the garlic cloves.", "Peel the garlic cloves (2 cloves)."),
    ("2 tbsp butter", "Cook for 5 minutes in butter.", "Cook for 5 minutes in butter (28 g)."),
    ("4 eggs", "Crack in the eggs, then cover.", "Crack in the eggs (4), then cover."),
    ("1 lb chicken thighs, sliced", "Add chicken.", "Add chicken (454 g)."),
    ("1 can coconut milk", "Stir in coconut milk.", "Stir in coconut milk (1 can)."),
    ("1 red bell pepper", "Soften the pepper.", "Soften the pepper (1)."),
    ("250 g de farine", "Ajouter la farine.", "Ajouter la farine (250 g)."),
    ("2 c. à s. d'huile d'olive", "Chauffer l'huile.", "Chauffer l'huile (30 ml)."),
    ("3 œufs", "Battre les œufs.", "Battre les œufs (3)."),
  ])
  func addsTheAmount(ingredient: String, step: String, expected: String) {
    #expect(steps([ingredient], [step]) == [expected])
  }

  /// Splitting an ingredient, or naming something else.
  @Test(arguments: [
    ("4 tbsp butter", "Melt 2 tbsp butter."),
    ("4 tbsp butter", "Melt half the butter."),
    ("4 tbsp butter, divided", "Melt the butter."),
    ("4 eggs", "Beat the egg yolks."),
    ("4 œufs", "Battre les jaunes d'œufs."),
    ("2 tbsp olive oil", "Add the olives."),
    ("1 tbsp fish sauce", "Simmer the sauce."),
    ("4 cups chicken broth", "Brown the chicken."),
    ("2 cups flour", "Add the flour mixture."),
    ("2 cups tomatoes", "Pour in the tomato sauce."),
    ("Salt", "Season with salt."),
    ("1 cup warm water", "Keep warm."),
  ])
  func addsNothingWhenUnsure(ingredient: String, step: String) {
    #expect(steps([ingredient], [step]).map { $0.contains("(") } == [false])
  }

  @Test(arguments: [
    ("4 tbsp butter", "Melt 2 tbsp butter.", "Melt 4 tbsp butter."),
    ("4 tbsp butter", "Melt 2 tbsp of the butter.", "Melt 4 tbsp of the butter."),
    ("4 tbsp butter", "Melt the butter (4 tbsp).", "Melt the butter (8 tbsp)."),
    ("2 cups basil", "Add 1 cup plus 2 tbsp basil.", "Add 2 cup plus 4 tbsp basil."),
    ("340 g mushrooms", "Add 340 g (12 oz) mushrooms.", "Add 680 g (24 oz) mushrooms."),
    ("4 eggs", "Beat 2 large eggs.", "Beat 4 large eggs."),
    ("4 eggs", "Beat the eggs (4).", "Beat the eggs (8)."),
    ("2 c. à s. d'huile", "Chauffer 1 c. à s. d'huile.", "Chauffer 2 c. à s. d'huile."),
    ("Salt", "Add 1 cup water and stir.", "Add 2 cup water and stir."),
    ("4 cups broth", "Add 1 cup broth at a time.", "Add 1 cup broth at a time."),
    ("1 cup cheese", "Top each with 1 tbsp cheese.", "Top each with 1 tbsp cheese."),
    ("Salt", "Fill a 2 L pot and cook for 5 minutes.", "Fill a 2 L pot and cook for 5 minutes."),
    (
      "2 tbsp butter", "Bake for 10 minutes in butter at 180°C.",
      "Bake for 10 minutes in butter (4 tbsp) at 180°C."
    ),
  ])
  func scalesAmountsInTheStep(ingredient: String, step: String, expected: String) {
    #expect(steps([ingredient], [step], scale: 2, metric: false) == [expected])
  }

  @Test func anotherIngredientsAmountDoesNotCount() {
    #expect(
      steps(["2 tbsp oil", "340 g mushrooms"], ["Heat 2 tbsp oil and the mushrooms."])
        == ["Heat 2 tbsp oil and the mushrooms (340 g)."])
  }

  @Test func doesNotRepeatAnAmountTheStepAlreadyGives() {
    #expect(
      steps(["340 g (12 oz) mushrooms"], ["Add the mushrooms (340 g)."])
        == ["Add the mushrooms (340 g)."])
    #expect(
      steps(["340 g (12 oz) mushrooms"], ["Add the mushrooms."]) == ["Add the mushrooms (340 g)."])
    #expect(
      steps(["340 g mushrooms"], ["Add 340 g (12 oz) mushrooms."])
        == ["Add 340 g (12 oz) mushrooms."])
    #expect(
      steps(["1 lb chicken"], ["Fry the chicken (10 minutes)."])
        == ["Fry the chicken (454 g) (10 minutes)."])
  }

  @Test(arguments: [
    ("Heat the oil (30 ml) and garlic (2 cloves).", ["30 ml", "2 cloves"]),
    ("Beat the eggs (4) with 1 1/2 cups sugar.", ["4", "1 1/2 cups"]),
    ("Fry the chicken (454 g) (10 minutes).", ["454 g"]),
    ("Bake for 10 minutes at 180°C (356°F) in a 9-inch pan.", []),
    ("Ajouter 2 c. à s. d'huile, puis cuire 5 min.", ["2 c. à s."]),
  ])
  func findsTheAmountsToColor(step: String, expected: [String]) {
    #expect(step.amountRanges().map { String(step[$0]) } == expected)
  }

  @Test func onlyAddsItToTheFirstMention() {
    #expect(
      steps(["8 oz mushrooms"], ["Fry the mushrooms.", "Fold in the mushrooms."])
        == ["Fry the mushrooms (227 g).", "Fold in the mushrooms."])
  }

  @Test func aLaterSplitCountsForEveryStep() {
    #expect(
      steps(["4 tbsp butter"], ["Melt the butter.", "Stir in the remaining butter."])
        == ["Melt the butter.", "Stir in the remaining butter."])
  }

  /// "en" is in the bacon's text too, but isn't about it.
  @Test func readsAFrenchRecipe() {
    let texts = steps(
      [
        "1/2 lb (240 g) de bacon en tranches", "2 cups (480 ml) de lait",
        "6 oz (170 g) de cheddar râpé", "1 tbsp de poivre",
      ],
      [
        "Ajouter le lait et le cheddar râpé. Finaliser en ajoutant le poivre",
        "Garnir avec le bacon cuit émietté, puis servir.",
      ])
    #expect(
      texts == [
        "Ajouter le lait (480 ml) et le cheddar râpé (170 g). Finaliser en ajoutant le poivre (7 g)",
        "Garnir avec le bacon (240 g) cuit émietté, puis servir.",
      ])
  }

  @Test(arguments: [
    ("200 g de jambon en tranches", "Couper le pain en tranches."),
    ("200 g de jambon sans os", "Cuire sans couvrir."),
    ("500 g mussels and clams", "Stir and serve."),
    ("500 g de moules et palourdes", "Remuer et servir."),
    ("500 g de tofu bien ferme", "Bien mélanger."),
  ])
  func ignoresWordsThatDontNameTheIngredient(ingredient: String, step: String) {
    #expect(steps([ingredient], [step]) == [step])
  }

  @Test func tellsSimilarIngredientsApart() {
    #expect(
      steps(["1 cup sugar", "1/2 cup brown sugar", "2 tbsp butter", "1 cup peanut butter"],
        ["Mix the brown sugar, peanut butter, butter and sugar."])
        == ["Mix the brown sugar (105 g), peanut butter (260 g), butter (28 g) and sugar (200 g)."])
    // It could be either.
    #expect(
      steps(["1 tsp black pepper", "1 bell pepper"], ["Add the pepper."]) == ["Add the pepper."])
  }

  @Test func followsTheServingsAndTheUnits() {
    #expect(steps(["2 cups flour"], ["Add the flour."], scale: 2) == ["Add the flour (480 g)."])
    #expect(steps(["2 cups flour"], ["Add the flour."], metric: false) == ["Add the flour (2 cups)."])
  }

  @Test func readsTheSampleRecipes() {
    let texts = SampleRecipes.risotto.stepTexts(metric: true).map { $0.replacing("\u{A0}", with: " ") }
    #expect(texts[0] == "Sauté mushrooms (227 g) in olive oil (30 ml) for 8 to 10 minutes.")
    #expect(texts[2].hasPrefix("Cook shallot (1) and garlic (2 cloves) in butter (28 g)"))
  }
}
