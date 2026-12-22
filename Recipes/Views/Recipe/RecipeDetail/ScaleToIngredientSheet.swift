import SwiftUI

/// Asks how much of an ingredient there is, and scales the whole recipe to use it up.
struct ScaleToIngredientSheet: View {
  let ingredient: String
  /// 0 when unknown.
  let servings: Int
  @Binding var scaleFactor: Double

  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @Environment(\.dismiss) private var dismiss
  @State private var text = ""
  @State private var unit: ScalableAmount.Unit?
  @FocusState private var isFocused: Bool

  private var amount: ScalableAmount? { ScalableAmount(ingredient, metric: showsMetric) }

  /// The keypad types the region's decimal separator, so "0,125" isn't 125.
  private var available: Double? {
    Double(text.replacing(Locale.current.decimalSeparator ?? ".", with: "."))
      ?? Quantity.value(of: text)
  }

  private var newScale: Double? {
    guard let amount, let available else { return nil }
    return amount.scale(toUse: available, unit ?? amount.shownUnit)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          HStack {
            TextField("Amount", text: $text)
              .keyboardType(.decimalPad)
              .focused($isFocused)
              .font(.title2.weight(.semibold).monospacedDigit())
            if let amount { unitPicker(amount) }
          }
        } header: {
          Text("How much do you have?")
        } footer: {
          Text("The recipe uses \(ingredient.ingredientText(scaledBy: 1, metric: showsMetric)).")
        }

        if let newScale {
          Section("The recipe becomes") {
            if servings > 0 {
              LabeledContent("Servings") {
                Text((Double(servings) * newScale).formatted(.number.precision(.fractionLength(0...1))))
              }
            }
            LabeledContent("Amounts") {
              Text("× \(newScale.formatted(.number.precision(.fractionLength(0...2))))")
            }
          }
        }
      }
      .navigationTitle("Scale Recipe")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
        ToolbarItem(placement: .primaryAction) {
          Button("Scale") {
            guard let newScale else { return }
            withAnimation(.snappy) { scaleFactor = newScale }
            dismiss()
          }
          .buttonStyle(.glassProminent)
          .foregroundStyle(newScale == nil ? .secondary : Color.accentForeground)
          .disabled(newScale == nil)
        }
      }
    }
    .presentationDetents([.medium, .large])
    .onAppear { isFocused = true }
  }

  @ViewBuilder private func unitPicker(_ amount: ScalableAmount) -> some View {
    let selection = Binding { unit ?? amount.shownUnit } set: { unit = $0 }
    if amount.units.count > 1 {
      Picker("Unit", selection: selection) {
        ForEach(amount.units, id: \.self) { Text(verbatim: $0.name).tag($0) }
      }
      .labelsHidden()
      .fixedSize()
    } else {
      Text(verbatim: amount.shownUnit.name)
        .foregroundStyle(.secondary)
    }
  }
}

#if DEBUG
  #Preview {
    @Previewable @State var scaleFactor = 1.0
    ScaleToIngredientSheet(
      ingredient: "1 lb chicken thighs, sliced", servings: 4, scaleFactor: $scaleFactor)
  }
#endif
