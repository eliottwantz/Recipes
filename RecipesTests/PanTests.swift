import Foundation
import Testing

@testable import Recipes

struct PanTests {
  @Test(arguments: [
    ("Grease a 20 cm round tin.", Pan(shape: .round, width: 20, unit: .centimeters)),
    ("Pour into a 9-inch springform pan.", Pan(shape: .round, width: 9, unit: .inches)),
    ("Line an 8-inch square baking pan.", Pan(shape: .square, width: 8, unit: .inches)),
    ("Use an 8x8-inch pan.", Pan(shape: .square, width: 8, unit: .inches)),
    ("Butter a 9x13 inch baking dish.", Pan(shape: .rectangle, width: 9, length: 13, unit: .inches)),
    ("Butter a 9 x 13 in. casserole dish.", Pan(shape: .rectangle, width: 9, length: 13, unit: .inches)),
    ("Butter a 13\" x 9\" dish.", Pan(shape: .rectangle, width: 9, length: 13, unit: .inches)),
    ("Beurrer un moule de 24 cm de diamètre.", Pan(shape: .round, width: 24, unit: .centimeters)),
    ("Verser dans un moule carré de 20 cm.", Pan(shape: .square, width: 20, unit: .centimeters)),
    ("Un plat de 20 x 30 cm.", Pan(shape: .rectangle, width: 20, length: 30, unit: .centimeters)),
    ("Cut into 2 cm cubes. Grease a 22 cm tin.", Pan(shape: .round, width: 22, unit: .centimeters)),
  ])
  func findsThePan(text: String, expected: Pan) {
    #expect(Pan(in: text) == expected)
  }

  @Test(arguments: [
    "Cut into 2 cm cubes.", "Roll it out to a 30 cm circle.", "Heat a 12-inch frying pan.",
    "Line a 12-cup muffin tin.", "Chauffer une poêle de 28 cm.", "Bake for 20 minutes in the tin.",
    "Add 2 in the pan.", "Heat a 12-inch skillet.", "Put 12 in a dish.", "Use a 9-inch loaf pan.", "Leave 5 cm between them on the sheet pan.", "",
  ])
  func ignoresTheRest(text: String) {
    #expect(Pan(in: text) == nil)
  }

  @Test func scalesByWhatThePansHold() throws {
    let small = Pan(shape: .round, width: 20, unit: .centimeters)
    let large = Pan(shape: .round, width: 24, unit: .centimeters)
    #expect(try #require(small.scale(to: large)).isApproximately(1.44))
    let square = Pan(shape: .square, width: 20, unit: .centimeters)
    #expect(try #require(small.scale(to: square)).isApproximately(1.273))
    let inches = Pan(shape: .round, width: 8, unit: .inches)
    #expect(try #require(inches.scale(to: small)).isApproximately(0.969))
    #expect(small.scale(to: Pan(shape: .round, width: 0, unit: .centimeters)) == nil)
    #expect(small.scale(to: Pan(shape: .rectangle, width: 20, unit: .centimeters)) == nil)
  }

  @Test func convertsToSizesThatAreSold() {
    let pan = Pan(shape: .rectangle, width: 9, length: 13, unit: .inches)
    #expect(pan.converted(to: .centimeters).sizeText == "23 × 33\u{A0}cm")
  }

  @Test func findsItAnywhereInTheRecipe() {
    #expect(SampleRecipes.risotto.pan == nil)
    var details = SampleRecipes.risotto
    details.recipe.notes = "Made in a 20 cm tin"
    #expect(details.pan?.width == 20)
  }
}

extension Double {
  fileprivate func isApproximately(_ other: Double) -> Bool { abs(self - other) < 0.001 }
}
