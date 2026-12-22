import SwiftUI

/// The ingredient list, with a stepper to change the servings and a button to copy it.
struct IngredientsSection: View {
  let recipeDetails: RecipeDetails
  @Binding var scaleFactor: Double

  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @State private var copies = 0
  /// The ingredient being used to scale the recipe.
  @State private var scaledIngredient: RecipeIngredient?

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        ServingsStepper(servings: recipeDetails.recipe.servings, scaleFactor: $scaleFactor)
        Spacer()
        if scaleFactor != 1 {
          Button("Reset") { withAnimation(.snappy) { scaleFactor = 1 } }
            .font(.subheadline.weight(.semibold))
            .transition(.opacity)
        }
        Button("Copy ingredients", systemImage: "doc.on.doc", action: copy)
          .labelStyle(.iconOnly)
          .font(.body.weight(.semibold))
          .frame(width: 40, height: 40)
          .glassEffect(.regular.interactive(), in: .circle)
          .sensoryFeedback(.success, trigger: copies)
      }

      VStack(alignment: .leading, spacing: 0) {
        ForEach(recipeDetails.ingredients) { ingredient in
          if ingredient.id != recipeDetails.ingredients.first?.id {
            Divider()
          }
          row(ingredient)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 4)
      .background(Color.cardBackground, in: .rect(cornerRadius: 20))

      Text("Tap an ingredient to scale the recipe to how much you have.")
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
    }
    .sheet(item: $scaledIngredient) { ingredient in
      ScaleToIngredientSheet(
        ingredient: ingredient.text, servings: recipeDetails.recipe.servings,
        scaleFactor: $scaleFactor)
    }
  }

  @ViewBuilder private func row(_ ingredient: RecipeIngredient) -> some View {
    let text = IngredientText(ingredient.text, scaleFactor: scaleFactor)
      .padding(.vertical, 11)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(.rect)
    if ScalableAmount(ingredient.text, metric: showsMetric) != nil {
      Button { scaledIngredient = ingredient } label: { text.multilineTextAlignment(.leading) }
        .buttonStyle(.plain)
        .accessibilityHint("Scales the recipe to how much you have")
    } else {
      text
    }
  }

  private func copy() {
    let ingredients = recipeDetails.ingredients
    UIPasteboard.general.string =
      ingredients
      .map { $0.text.ingredientText(scaledBy: scaleFactor, metric: showsMetric) }
      .joined(separator: "\n")
    ToastManager.shared.show(
      icon: "doc.on.doc", title: "Copied",
      subtitle: "^[\(ingredients.count) ingredient](inflect: true)")
    copies += 1
  }
}

/// Changes the servings when the recipe has them, and the amounts by halves otherwise.
private struct ServingsStepper: View {
  /// 0 when unknown.
  let servings: Int
  @Binding var scaleFactor: Double

  private var scaledServings: Int { max(1, Int((Double(servings) * scaleFactor).rounded())) }

  private var value: Text {
    servings > 0
      ? Text("^[\(scaledServings) serving](inflect: true)")
      : Text("× \(scaleFactor.formatted(.number.precision(.fractionLength(0...1))))")
  }

  private var canDecrease: Bool { servings > 0 ? scaledServings > 1 : scaleFactor > 0.5 }

  var body: some View {
    HStack(spacing: 4) {
      button("Fewer", systemImage: "minus", by: -1).disabled(!canDecrease)
      value
        .font(.headline.monospacedDigit())
        .contentTransition(.numericText(value: scaleFactor))
        .frame(minWidth: servings > 0 ? 104 : 56)
      button("More", systemImage: "plus", by: 1).disabled(scaleFactor >= 20)
    }
    .padding(4)
    .background(Color.cardBackground, in: .capsule)
    .sensoryFeedback(.selection, trigger: scaleFactor)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(servings > 0 ? "Servings" : "Amounts")
    .accessibilityValue(value)
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: change(by: 1)
      case .decrement: if canDecrease { change(by: -1) }
      @unknown default: break
      }
    }
  }

  private func button(_ title: LocalizedStringKey, systemImage: String, by step: Int) -> some View {
    Button(title, systemImage: systemImage) { change(by: step) }
      .labelStyle(.iconOnly)
      .font(.subheadline.weight(.bold))
      .frame(width: 34, height: 34)
      .background(Color.secondary.opacity(0.15), in: .circle)
      .buttonStyle(.plain)
  }

  private func change(by step: Int) {
    withAnimation(.snappy) {
      if servings > 0 {
        scaleFactor = Double(max(1, scaledServings + step)) / Double(servings)
      } else {
        scaleFactor = max(0.5, scaleFactor + 0.5 * Double(step))
      }
    }
  }
}
