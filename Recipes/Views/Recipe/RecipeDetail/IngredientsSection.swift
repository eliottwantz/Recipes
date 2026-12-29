import SQLiteData
import SwiftUI

/// The ingredient list, with a stepper to change the servings and a button to copy it.
struct IngredientsSection: View {
  let recipeDetails: RecipeDetails
  @Binding var scaleFactor: Double

  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @State private var copies = 0
  /// Whether the ingredients were just copied.
  @State private var showsCopied = false
  /// The ingredient being used to scale the recipe.
  @State private var scaledIngredient: RecipeIngredient?
  @State private var showsPanSize = false
  @Environment(Tutorial.self) private var tutorial: Tutorial?
  @Fetch private var techniques: RecipeTechniques

  init(recipeDetails: RecipeDetails, scaleFactor: Binding<Double>) {
    self.recipeDetails = recipeDetails
    _scaleFactor = scaleFactor
    _techniques = Fetch(
      wrappedValue: RecipeTechniques(), RecipeTechniques.Request(recipeId: recipeDetails.id))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      ViewThatFits(in: .horizontal) {
        HStack {
          stepper
          Spacer()
          resetButton
          copyButton
        }
        // For large text.
        VStack(alignment: .leading) {
          HStack {
            stepper
            Spacer()
            copyButton
          }
          resetButton
        }
      }

      if let pan = recipeDetails.pan {
        Button {
          showsPanSize = true
        } label: {
          Label("Made for a \(pan.sizeText) pan", systemImage: "arrow.up.left.and.arrow.down.right")
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.leading)
        }
        .accessibilityHint("Scales the recipe to your pan")
        .sheet(isPresented: $showsPanSize) {
          PanSizeSheet(recipeDetails: recipeDetails, scaleFactor: $scaleFactor)
        }
      }

      VStack(alignment: .leading, spacing: 0) {
        ForEach(recipeDetails.ingredients) { ingredient in
          if ingredient.id != recipeDetails.ingredients.first?.id {
            Divider()
          }
          HStack(spacing: 8) {
            row(ingredient)
            if tutorial == nil, let technique = techniques.byIngredient[ingredient.id] {
              TechniqueButton(technique: technique)
            }
          }
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 4)
      .background(Color.cardBackground, in: .rect(cornerRadius: 20))

      if tutorial == nil {
        Text("Tap an ingredient to scale the recipe to how much you have.")
          .font(.footnote)
          .foregroundStyle(.secondary)
          .padding(.horizontal, 16)
      }
    }
    .sheet(item: $scaledIngredient) { ingredient in
      ScaleToIngredientSheet(
        ingredient: ingredient.text, servings: recipeDetails.recipe.servings,
        scaleFactor: $scaleFactor)
    }
  }

  private var stepper: some View {
    ServingsStepper(servings: recipeDetails.recipe.servings, scaleFactor: $scaleFactor)
  }

  @ViewBuilder private var resetButton: some View {
    if scaleFactor != 1, tutorial == nil {
      Button("Reset") { withAnimation(.snappy) { scaleFactor = 1 } }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .transition(.opacity)
    }
  }

  private var copyButton: some View {
    Button(
      showsCopied ? "Copied" : "Copy ingredients",
      systemImage: showsCopied ? "checkmark" : "doc.on.doc", action: copy
    )
      .labelStyle(.iconOnly)
      .contentTransition(.symbolEffect(.replace))
      .font(.body.weight(.semibold))
      .foregroundStyle(showsCopied ? AnyShapeStyle(.green) : AnyShapeStyle(.primary))
      // Larger ones don't fit the circle.
      .dynamicTypeSize(...DynamicTypeSize.xxLarge)
      .frame(width: 40, height: 40)
      .glassEffect(.regular.interactive(), in: .circle)
      .opacity(tutorial == nil ? 1 : 0.4)
      .disabledInTutorial()
      .sensoryFeedback(.success, trigger: copies)
      .task(id: copies) {
        guard copies > 0 else { return }
        withAnimation { showsCopied = true }
        // Not when copied again, which starts over.
        guard (try? await Task.sleep(for: .seconds(2))) != nil else { return }
        withAnimation { showsCopied = false }
      }
  }

  @ViewBuilder private func row(_ ingredient: RecipeIngredient) -> some View {
    let text = IngredientText(ingredient.text, scaleFactor: scaleFactor)
      .padding(.vertical, 11)
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(.rect)
    if tutorial == nil, ScalableAmount(ingredient.text, metric: showsMetric) != nil {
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
    AccessibilityNotification.Announcement(String(localized: "Copied")).post()
    copies += 1
  }
}

/// Changes the servings when the recipe has them, and the amounts by halves otherwise.
private struct ServingsStepper: View {
  /// 0 when unknown.
  let servings: Int
  @Binding var scaleFactor: Double

  /// Not always whole after scaling to an ingredient. Rounded to undo the division by the servings.
  private var exactServings: Double { (Double(servings) * scaleFactor * 1000).rounded() / 1000 }

  private var value: Text {
    let whole = Int(exactServings.rounded())
    return if servings == 0 || whole == 0 {
      Text("× \(scaleFactor.formatted(.number.precision(.fractionLength(0...2))))")
    } else if exactServings == Double(whole) {
      Text("\(whole) servings")
    } else {
      Text("≈ \(whole) servings")
    }
  }

  private var canDecrease: Bool { servings > 0 ? exactServings > 1 : scaleFactor > 0.5 }

  var body: some View {
    HStack(spacing: 4) {
      button("Fewer", systemImage: "minus", by: -1).disabled(!canDecrease).disabledInTutorial()
      value
        .font(.headline.monospacedDigit())
        .lineLimit(1)
        .contentTransition(.numericText(value: scaleFactor))
        .frame(minWidth: servings > 0 ? 104 : 56)
      button("More", systemImage: "plus", by: 1).disabled(scaleFactor >= 20)
    }
    .padding(4)
    .background(Color.cardBackground, in: .capsule)
    .tutorialTarget(.servings, cornerRadius: 21)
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
        // To the next whole number of servings.
        let next = step > 0 ? exactServings.rounded(.down) + 1 : exactServings.rounded(.up) - 1
        scaleFactor = max(1, next) / Double(servings)
      } else {
        scaleFactor = max(0.5, scaleFactor + 0.5 * Double(step))
      }
    }
  }
}
