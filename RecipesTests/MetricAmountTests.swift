import Testing

@testable import Recipes

struct MetricAmountTests {
  @Test(arguments: [
    ("1 cup flour", "120 g flour (1 cup)"),
    ("2 cups all-purpose flour, sifted", "240 g all-purpose flour, sifted (2 cups)"),
    ("1 cup of packed brown sugar", "215 g of packed brown sugar (1 cup)"),
    ("1/2 cup dry white wine", "120 ml dry white wine (1/2 cup)"),
    ("4 cups vegetable broth", "960 ml vegetable broth (4 cups)"),
    ("6 cups water", "1.44 L water (6 cups)"),
    ("2 tbsp butter, melted", "28 g butter, melted (2 tbsp)"),
    ("2 tbsp peanut butter", "32 g peanut butter (2 tbsp)"),
    ("1 cup coconut milk", "240 ml coconut milk (1 cup)"),
    ("1 tsp salt", "6 g salt (1 tsp)"),
    ("1/8 tsp black pepper", "300 mg black pepper (1/8 tsp)"),
    ("8 oz cremini mushrooms", "227 g cremini mushrooms (8 oz)"),
    ("3 lb chicken thighs", "1.36 kg chicken thighs (3 lb)"),
    ("8 oz milk", "235 ml milk (8 oz)"),
    ("1 stick butter", "113 g butter (1 stick)"),
    ("1-2 cups sugar", "200-400 g sugar (1-2 cups)"),
    ("1 cup plus 2 tbsp flour", "135 g flour (1 cup + 2 tbsp)"),
    ("1 lb 4 oz ground beef", "567 g ground beef (1 lb + 4 oz)"),
    ("1 cup (125 g) flour", "125 g flour (1 cup)"),
    ("1 cup / 237 ml milk", "237 ml milk (1 cup)"),
    ("1 cup flour (125 g), sifted", "125 g flour, sifted (1 cup)"),
    ("1 cup (8 oz / 227 g) butter", "227 g butter (1 cup)"),
    ("12 oz (340 g) mushrooms", "340 g mushrooms (12 oz)"),
    ("12 oz mushrooms (340 g)", "340 g mushrooms (12 oz)"),
    ("340 g (12 oz) mushrooms", "340 g mushrooms (12 oz)"),
    ("340g (about 12 oz) mushrooms, sliced", "340 g mushrooms, sliced (12 oz)"),
    ("340 g mushrooms (12 oz)", "340 g mushrooms (12 oz)"),
    ("340 g / 12 oz mushrooms", "340 g mushrooms (12 oz)"),
    ("250 g flour (2 cups)", "250 g flour (2 cups)"),
    ("20 g fresh basil leaves (1/2 cup)", "20 g fresh basil leaves (1/2 cup)"),
    ("1 (14 oz) can tomatoes", "1 (397 g) can tomatoes"),
    ("2 c. à s. d'huile d'olive", "30 ml d'huile d'olive (2 c. à s.)"),
    ("1 cuillère à café de sel", "6 g de sel (1 cuillère à café)"),
    ("1 tasse de lait de coco", "250 ml de lait de coco (1 tasse)"),
    ("1 tasse de farine", "125 g de farine (1 tasse)"),
  ])
  func converts(ingredient: String, expected: String) {
    #expect(shown(ingredient) == expected)
  }

  /// Foods it can't weigh dependably, and amounts that are already metric or aren't measured.
  @Test(arguments: [
    "1 cup fresh basil leaves", "1 tsp kosher salt", "1 cup flour tortillas", "2 cups red pepper",
    "250 g flour", "340 g (340 g) mushrooms", "3 eggs", "1 stick cinnamon", "1 can coconut milk", "8-inch pan", "Salt", "",
  ])
  func leavesTheRestAlone(ingredient: String) {
    #expect(shown(ingredient) == ingredient)
  }

  @Test func scalesBeforeRounding() {
    #expect(shown("1 cup flour", scale: 2) == "240 g flour (2 cup)")
    #expect(shown("1 cup (125 g) flour", scale: 2) == "250 g flour (2 cup)")
    #expect(shown("340 g (12 oz) mushrooms", scale: 2) == "680 g mushrooms (24 oz)")
    #expect(shown("1/8 tsp salt", scale: 4) == "3 g salt (½ tsp)")
  }

  @Test(arguments: [
    ("340 g (12 oz) mushrooms", "680 g (24 oz) mushrooms"),
    ("340 g mushrooms (12 oz), sliced", "680 g mushrooms (24 oz), sliced"),
    ("340 g / 12 oz mushrooms", "680 g / 24 oz mushrooms"),
    ("1 cup (8 oz / 227 g) butter", "2 cup (16 oz / 454 g) butter"),
    ("1 cup plus 2 tbsp flour", "2 cup plus 4 tbsp flour"),
    ("1 lb 4 oz ground beef", "2 lb 8 oz ground beef"),
    // The size of a can or a pot, and not of the ingredient.
    ("1 (14 oz) can tomatoes", "2 (14 oz) can tomatoes"),
    ("2 lb steaks (8 oz each)", "4 lb steaks (8 oz each)"),
    ("1 cup water, in a pot (3 L)", "2 cup water, in a pot (3 L)"),
    ("2 eggs", "4 eggs"), ("Salt", "Salt"),
  ])
  func scalesEveryAmount(ingredient: String, expected: String) {
    #expect(ingredient.ingredientText(scaledBy: 2, metric: false) == expected)
  }

  @Test func keepsTheRecipesUnitsWhenOff() {
    #expect("1 cup flour".ingredientText(scaledBy: 2, metric: false) == "2 cup flour")
  }

  @Test(arguments: [
    ("Stir in 1/2 cup of the sugar and 2 tbsp butter.", "Stir in 100 g of the sugar and 28 g butter."),
    ("Add 1 cup broth, 2 tbsp at a time.", "Add 240 ml broth, 2 tbsp at a time."),
    ("Add 340 g (12 oz) mushrooms.", "Add 340 g mushrooms."),
    ("Pour 1 cup water into a pot (3 L).", "Pour 240 ml water into a pot (3 L)."),
    ("Bake for 5 minutes in a 9-inch pan.", "Bake for 5 minutes in a 9-inch pan."),
    ("Ajouter 1 c. à s. d'huile et mélanger.", "Ajouter 15 ml d'huile et mélanger."),
  ])
  func convertsInsideSteps(step: String, expected: String) {
    #expect(step.showingMetricAmounts().replacing("\u{A0}", with: " ") == expected)
  }

  private func shown(_ ingredient: String, scale: Double = 1) -> String {
    ingredient.ingredientText(scaledBy: scale, metric: true).replacing("\u{A0}", with: " ")
  }
}
