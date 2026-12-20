import SwiftUI

/// An ingredient with its quantity highlighted, scaled if needed.
struct IngredientText: View {
  private let text: AttributedString

  init(_ ingredient: String, scaleFactor: Double = 1) {
    let scaled = ingredient.parseIngredient().scaled(by: scaleFactor)
    var text = AttributedString(scaled)
    if let quantity = scaled.parseIngredient().quantityUnitRange,
      let range = Range(quantity, in: text)
    {
      text[range].foregroundColor = .accent
      text[range].inlinePresentationIntent = .stronglyEmphasized
    }
    self.text = text
  }

  var body: some View {
    Text(text)
  }
}
