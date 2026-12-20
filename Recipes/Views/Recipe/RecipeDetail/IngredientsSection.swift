import SwiftUI

/// The ingredient list, which can be scaled and copied.
struct IngredientsSection: View {
  let recipeDetails: RecipeDetails
  @Binding var scaleFactor: Double

  @State private var showsScalingControl = false
  @State private var copies = 0

  var body: some View {
    DetailSection("Ingredients") {
      if showsScalingControl {
        ScalingControl(servings: recipeDetails.recipe.servings, scaleFactor: $scaleFactor)
      }
      VStack(alignment: .leading, spacing: 12) {
        ForEach(recipeDetails.ingredients) { ingredient in
          if ingredient.id != recipeDetails.ingredients.first?.id { Divider() }
          IngredientText(ingredient.text, scaleFactor: scaleFactor)
        }
      }
      .detailCard()
    } actions: {
      HStack(spacing: 12) {
        Button {
          withAnimation(.snappy) { showsScalingControl.toggle() }
        } label: {
          scaleLabel
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
        }
        .glassEffect(.regular.interactive().tint(.accent.opacity(0.22)), in: .capsule)

        Button(action: copy) {
          Label("Copy", systemImage: "doc.on.doc")
            .labelStyle(.iconOnly)
            .font(.subheadline.weight(.semibold))
            .padding(6)
        }
        .glassEffect(.regular.interactive().tint(.accent.opacity(0.22)), in: .circle)
        .sensoryFeedback(.success, trigger: copies)
      }
    }
  }

  private var scaleLabel: Text {
    scaleFactor == 1
      ? Text("Scale")
      : Text("Scale: x \(scaleFactor.formatted(.number.precision(.fractionLength(0...2))))")
  }

  private func copy() {
    let ingredients = recipeDetails.ingredients
    UIPasteboard.general.string =
      ingredients
      .map { $0.text.parseIngredient().scaled(by: scaleFactor) }
      .joined(separator: "\n")
    ToastManager.shared.show(
      icon: "doc.on.doc", title: "Clipboard", subtitle: "\(ingredients.count) ingredients")
    copies += 1
  }
}

private struct ScalingControl: View {
  private enum Mode: String {
    case amount, serving
  }

  /// 0 when unknown, which leaves only the multiplier.
  let servings: Int
  @Binding var scaleFactor: Double
  @State private var mode = Mode.amount

  private static let limits = 0.1...100.0

  var body: some View {
    VStack(spacing: 16) {
      if servings > 0 {
        Picker("Scale Mode", selection: $mode) {
          Text("ScalingMode.amount").tag(Mode.amount)
          Text("ScalingMode.serving").tag(Mode.serving)
        }
        .pickerStyle(.segmented)
      }

      HStack(spacing: 16) {
        if mode == .serving {
          control(
            value: scaledServings, range: 1...Double(max(30, servings * 2)), step: 1,
            systemImage: "person.2.fill", keyboard: .numberPad)
        } else {
          control(
            value: multiplier, range: 0.5...10, step: 0.5, systemImage: "xmark",
            keyboard: .decimalPad)
        }

        if scaleFactor != 1 {
          Button("Reset scale", systemImage: "xmark.circle.fill") {
            withAnimation { scaleFactor = 1 }
          }
          .labelStyle(.iconOnly)
          .foregroundStyle(.secondary)
          .transition(.opacity)
        }
      }
    }
    .padding()
    .card()
  }

  private var multiplier: Binding<Double> {
    Binding {
      scaleFactor
    } set: {
      scaleFactor = min(max($0, Self.limits.lowerBound), Self.limits.upperBound)
    }
  }

  private var scaledServings: Binding<Double> {
    Binding {
      (Double(servings) * scaleFactor).rounded()
    } set: {
      multiplier.wrappedValue = max($0.rounded(), 1) / Double(servings)
    }
  }

  @ViewBuilder
  private func control(
    value: Binding<Double>, range: ClosedRange<Double>, step: Double, systemImage: String,
    keyboard: UIKeyboardType
  ) -> some View {
    Slider(value: value, in: range, step: step) { Text("Scale amount") }
      .tint(.accent)

    HStack(spacing: 8) {
      Image(systemName: systemImage)
        .font(.footnote)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
      TextField("Scale amount", value: value, format: .number.precision(.fractionLength(0...2)))
        .keyboardType(keyboard)
        .font(.title3.weight(.semibold))
        .foregroundStyle(.accent)
        .frame(width: 50)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .background(.secondary.opacity(0.2), in: .rect(cornerRadius: 12))
  }
}
