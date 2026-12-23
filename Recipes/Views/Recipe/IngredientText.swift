import SwiftUI

/// An ingredient with its quantity highlighted, scaled if needed. In metric, the other
/// measure and the recipe's own amount follow, dimmed.
struct IngredientText: View {
  let ingredient: String
  let scaleFactor: Double

  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault

  init(_ ingredient: String, scaleFactor: Double = 1) {
    self.ingredient = ingredient
    self.scaleFactor = scaleFactor
  }

  var body: some View {
    Text(attributedText)
  }

  private var attributedText: AttributedString {
    if showsMetric, let metric = ingredient.metricAmount(scaledBy: scaleFactor) {
      // Keeps "8 oz" on one line. A longer one, such as "1 cuillère à soupe", may need to wrap.
      let amounts = [metric.other, metric.original].compactMap(\.self)
        .map { $0.count > 10 ? $0 : $0.replacing(" ", with: "\u{A0}") }
      var details = AttributedString(amounts.isEmpty ? "" : " (\(amounts.joined(separator: ", ")))")
      details.foregroundColor = .secondary
      return highlighted(AttributedString(metric.text)) + AttributedString(metric.rest) + details
    }
    let shown = ingredient.ingredientText(scaledBy: scaleFactor, metric: showsMetric)
    var text = AttributedString(shown)
    if let quantity = shown.parseIngredient().quantityUnitRange,
      let range = Range(quantity, in: text)
    {
      text.replaceSubrange(range, with: highlighted(AttributedString(text[range])))
    }
    return text
  }

  private func highlighted(_ quantity: AttributedString) -> AttributedString {
    var quantity = quantity
    quantity.foregroundColor = .accent
    quantity.inlinePresentationIntent = .stronglyEmphasized
    return quantity
  }
}
