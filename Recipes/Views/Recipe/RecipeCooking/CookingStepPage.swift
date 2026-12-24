import SwiftUI

/// A step in large type, with the ingredients it uses to check off.
struct CookingStepPage<Header: View>: View {
  /// The step's text with the amounts of its ingredients.
  let text: String
  let ingredients: [RecipeIngredient]
  let scaleFactor: Double
  /// The ingredients the user just asked about.
  let highlightedIDs: Set<RecipeIngredient.ID>
  /// The timers that are counting down, by the index of their time in the step.
  let timers: [Int: CookingTimer]
  @Binding var checkedIDs: Set<RecipeIngredient.ID>
  var showsIngredientsTitle = true
  /// For a time without a timer.
  let onTimeTap: (Int, DetectedTime) -> Void
  @ViewBuilder let header: Header

  /// The timer whose time was tapped.
  @State private var tappedTimer: CookingTimer?
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        header

        StepText(
          text: text.shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric),
          timers: timers
        ) { index, time in
          guard tutorial.allows(.timer) else { return }
          if let timer = timers[index], !timer.hasEnded(at: .now) {
            tappedTimer = timer
          } else {
            onTimeTap(index, time)
          }
        }
        .confirmationDialog(
          "Timer", isPresented: Binding { tappedTimer != nil } set: { if !$0 { tappedTimer = nil } },
          presenting: tappedTimer
        ) { timer in
          TimerActions(timer: timer, recipeId: timer.recipeId, onGoToStep: nil)
        }
        .font(.system(.largeTitle, weight: .bold))
        .frame(maxWidth: .infinity, alignment: .leading)

        if !ingredients.isEmpty {
          VStack(alignment: .leading, spacing: 4) {
            if showsIngredientsTitle {
              Text("This step uses")
                .font(.caption.weight(.bold).monospaced())
                .textCase(.uppercase)
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
            }
            ForEach(ingredients) { ingredient in
              ingredientRow(ingredient)
                .disabledInTutorial()
            }
          }
          .padding(.top, 10)
        }
      }
      .padding(.horizontal, 22)
      .padding(.top, 22)
      .padding(.bottom, 20)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollIndicators(.hidden)
  }

  private func ingredientRow(_ ingredient: RecipeIngredient) -> some View {
    let isChecked = checkedIDs.contains(ingredient.id)
    return Button {
      withAnimation(.snappy) { checkedIDs.formSymmetricDifference([ingredient.id]) }
    } label: {
      HStack(spacing: 12) {
        Image(systemName: isChecked ? "checkmark.square.fill" : "square")
          .font(.title2)
          .foregroundStyle(isChecked ? Color.accentColor : .secondary)
          .accessibilityHidden(true)
        IngredientText(ingredient.text, scaleFactor: scaleFactor)
          .font(.title3.weight(.semibold))
          .strikethrough(isChecked)
          .opacity(isChecked ? 0.45 : 1)
          .multilineTextAlignment(.leading)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 6)
      .background {
        if highlightedIDs.contains(ingredient.id) {
          RoundedRectangle(cornerRadius: 14)
            .fill(.tint.opacity(0.2))
            .strokeBorder(.tint, lineWidth: 2)
            .padding(.horizontal, -10)
            .transition(.opacity)
        }
      }
      .contentShape(.rect)
      .animation(.snappy, value: highlightedIDs)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isChecked ? .isSelected : [])
  }
}

/// "Step 2 of 5", and the part of the recipe it's in.
struct RecipeStepHeader: View {
  let number: Int
  let count: Int
  let section: String?

  var body: some View {
    // Side by side, a long section name would be split in the middle of a word.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 8) {
        stepNumber
        if let section = section {
          Text(verbatim: "·")
          Text(section)
        }
      }
      .lineLimit(1)
      VStack(alignment: .leading, spacing: 4) {
        stepNumber
        if let section = section { Text(section) }
      }
    }
    .font(.subheadline.weight(.bold).monospaced())
    .foregroundStyle(.secondary)
    .textCase(.uppercase)
  }

  private var stepNumber: some View {
    Text("Step \(number) of \(count)")
      .foregroundStyle(.tint)
  }
}
