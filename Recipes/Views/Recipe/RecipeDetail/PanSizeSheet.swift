import SwiftUI

/// Scales the recipe from the pan it was written for to the one the user has.
struct PanSizeSheet: View {
  /// 0 when unknown.
  let servings: Int
  private let isFromRecipe: Bool
  @Binding var scaleFactor: Double

  @Environment(\.dismiss) private var dismiss
  @State private var recipePan: Pan
  @State private var ownPan: Pan

  init(recipeDetails: RecipeDetails, scaleFactor: Binding<Double>) {
    servings = recipeDetails.recipe.servings
    _scaleFactor = scaleFactor
    let unit = Pan.LengthUnit.preferred(for: Locale.current.measurementSystem)
    let found = recipeDetails.pan
    isFromRecipe = found != nil
    let pan = found ?? Pan(shape: .round, width: unit == .inches ? 9 : 24, unit: unit)
    _recipePan = State(initialValue: pan)
    _ownPan = State(initialValue: pan.converted(to: unit))
  }

  private var newScale: Double? { recipePan.scale(to: ownPan) }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          PanFields(pan: $recipePan)
        } header: {
          Text("The recipe's pan")
        } footer: {
          if isFromRecipe { Text("Found in the recipe.") }
        }
        Section("Your pan") {
          PanFields(pan: $ownPan)
        }
        if let newScale {
          Section {
            if servings > 0 {
              LabeledContent("Servings") {
                Text((Double(servings) * newScale).formatted(.number.precision(.fractionLength(0...1))))
              }
            }
            LabeledContent("Amounts") {
              Text("× \(newScale.formatted(.number.precision(.fractionLength(0...2))))")
            }
          } header: {
            Text("The recipe becomes")
          } footer: {
            Text("It fills your pan to the same height, so the baking time stays about the same. Start checking a little early.")
          }
        }
      }
      .scrollDismissesKeyboard(.interactively)
      .navigationTitle("Pan Size")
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
  }
}

private struct PanFields: View {
  @Binding var pan: Pan

  var body: some View {
    Picker("Shape", selection: $pan.shape) {
      ForEach(Pan.Shape.allCases, id: \.self) { Text($0.title).tag($0) }
    }
    sizeField(pan.shape == .round ? "Diameter" : pan.shape == .square ? "Side" : "Width", $pan.width)
    if pan.shape == .rectangle { sizeField("Length", $pan.length) }
    Picker("Unit", selection: $pan.unit) {
      Text("Centimeters").tag(Pan.LengthUnit.centimeters)
      Text("Inches").tag(Pan.LengthUnit.inches)
    }
  }

  private func sizeField(_ title: LocalizedStringKey, _ value: Binding<Double>) -> some View {
    LabeledContent(title) { SizeField(title: title, value: value) }
  }
}

/// Follows what's typed, whereas a field for numbers waits until it's left.
private struct SizeField: View {
  let title: LocalizedStringKey
  @Binding var value: Double
  @State private var text: String
  @State private var selection: TextSelection?
  @FocusState private var isFocused: Bool

  init(title: LocalizedStringKey, value: Binding<Double>) {
    self.title = title
    _value = value
    let size = value.wrappedValue
    _text = State(
      initialValue: size > 0
        ? size.formatted(.number.precision(.fractionLength(0...2)).grouping(.never)) : "")
  }

  var body: some View {
    TextField(title, text: $text, selection: $selection)
      .focused($isFocused)
      .keyboardType(.decimalPad)
      .multilineTextAlignment(.trailing)
      .monospacedDigit()
      .onChange(of: text) { _, text in value = Quantity.typed(text) ?? 0 }
      .onChange(of: isFocused) { _, isFocused in
        guard isFocused else { return }
        // Typing replaces the size. After the tap, which places the cursor.
        Task { selection = TextSelection(range: text.startIndex..<text.endIndex) }
      }
  }
}

extension Pan.Shape {
  fileprivate var title: LocalizedStringResource {
    switch self {
    case .round: "Round"
    case .square: "Square"
    case .rectangle: "Rectangular"
    }
  }
}

#if DEBUG
  #Preview {
    @Previewable @State var scaleFactor = 1.0
    PanSizeSheet(recipeDetails: SampleRecipes.risotto, scaleFactor: $scaleFactor)
  }
#endif
