import Testing

@testable import Recipes

struct IngredientParsingTests {
  @Test(arguments: [
    ("2 cups flour", "4 cups flour"),
    ("200g butter", "400g butter"),
    ("1½ cups flour", "3 cups flour"),
    ("1 ½ cups flour", "3 cups flour"),
    ("1 1/2 cups milk", "3 cups milk"),
    ("1-1/2 cups milk", "3 cups milk"),
    ("1/3 cup sugar", "⅔ cup sugar"),
    ("2-3 cloves garlic", "4-6 cloves garlic"),
    ("2 à 3 gousses d'ail", "4 à 6 gousses d'ail"),
    ("1,000 g flour", "2000 g flour"),
    ("1,5 kg de pommes", "3 kg de pommes"),
    ("0,125 l de lait", "0,25 l de lait"),
    ("1 (14 oz) can tomatoes", "2 (14 oz) can tomatoes"),
    ("  2 cups rice", "  4 cups rice"),
    ("10-inch tortilla", "10-inch tortilla"),
    ("2% milk", "2% milk"),
    ("Salt", "Salt"),
    ("", ""),
  ])
  func doubles(text: String, expected: String) {
    #expect(text.parseIngredient().scaled(by: 2) == expected)
  }

  @Test(arguments: [
    ("3 eggs", "1 ½ eggs"),
    ("250 g flour", "125 g flour"),
    ("1 kg potatoes", "0.5 kg potatoes"),
    ("1,5 kg de pommes", "0,75 kg de pommes"),
  ])
  func halves(text: String, expected: String) {
    #expect(text.parseIngredient().scaled(by: 0.5) == expected)
  }

  @Test(arguments: [0, -1, .infinity, .nan])
  func ignoresImpossibleScales(multiplier: Double) {
    #expect("2 eggs".parseIngredient().scaled(by: multiplier) == "2 eggs")
  }

  @Test(arguments: [
    ("2 c. à s. d'huile", "2 c. à s."),
    ("2 cuillères à soupe de sel", "2 cuillères à soupe"),
    ("3 large eggs", "3"),
    ("2-3 cups water", "2-3 cups"),
    ("Salt", nil),
  ])
  func highlightsQuantityAndUnit(text: String, expected: String?) {
    #expect(text.parseIngredient().quantityUnitRange.map { String(text[$0]) } == expected)
  }
}
