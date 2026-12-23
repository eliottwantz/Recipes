import Testing

@testable import Recipes

struct ScalableAmountTests {
  @Test(arguments: [
    ("600 g chicken", "g", 420, 0.7),
    ("1 kg potatoes", "g", 500, 0.5),
    ("1 kg potatoes", "kg", 1.5, 1.5),
    ("1 lb chicken thighs", "g", 453.6, 1),
    ("1 lb chicken thighs", "lb", 2, 2),
    ("2 cups flour", "g", 120, 0.5),
    ("2 cups flour", "cups", 1, 0.5),
    ("2 cups fresh basil", "cups", 3, 1.5),
    ("500 ml milk", "L", 1, 2),
    ("4 eggs", "", 3, 0.75),
    ("1 cup plus 2 tbsp flour", "g", 135, 1),
    ("1 cup plus 2 tbsp flour", "cup", 1.125, 1),
  ])
  func scales(ingredient: String, unit: String, available: Double, expected: Double) throws {
    let amount = try #require(ScalableAmount(ingredient, metric: true))
    let unit = try #require(amount.units.first { $0.name == unit })
    let scale = try #require(amount.scale(toUse: available, unit))
    #expect(abs(scale - expected) < 0.001)
  }

  @Test func startsInTheUnitTheAppShows() {
    #expect(ScalableAmount("2 cups flour", metric: true)?.shownUnit.name == "g")
    #expect(ScalableAmount("2 cups flour", metric: false)?.shownUnit.name == "cups")
    #expect(ScalableAmount("3 lb beef", metric: true)?.shownUnit.name == "kg")
  }

  @Test func comparesWeightsWithVolumes() throws {
    let butter = try #require(ScalableAmount("2 tbsp (30 ml) butter", metric: true))
    #expect(butter.shownUnit.name == "g")
    let milliliters = try #require(butter.units.first { $0.name == "ml" })
    #expect(abs(try #require(butter.scale(toUse: 60, milliliters)) - 2) < 0.001)
    #expect(ScalableAmount("30 ml butter", metric: false)?.shownUnit.name == "ml")
  }

  @Test func needsAnAmount() throws {
    #expect(ScalableAmount("Salt", metric: true) == nil)
    let amount = try #require(ScalableAmount("4 eggs", metric: true))
    #expect(amount.scale(toUse: 0, amount.shownUnit) == nil)
  }
}
