import SwiftUI

/// The welcome, the practice recipe, and how to add a first real one.
struct TutorialScreen: View {
  @Bindable var tutorial: Tutorial
  /// The one outside of the tutorial.
  let colorScheme: ColorScheme

  var body: some View {
    Group {
      switch tutorial.page {
      case .welcome: WelcomePage(tutorial: tutorial)
      case .units: UnitsPage(tutorial: tutorial)
      case .invitation: InvitationPage(tutorial: tutorial)
      case .library: library
      case .recipe: recipe
      case .cooking:
        RecipeCookingScreen(
          recipeDetails: tutorial.recipe, scaleFactor: tutorial.scaleFactor,
          currentStep: $tutorial.currentStep)
      case .finished: FinishedPage(tutorial: tutorial)
      case .addRecipe: AddRecipePage()
      }
    }
    .transition(.opacity)
    .environment(tutorial)
    // Said outright, or the pages after the cooking screen would stay dark like it.
    .preferredColorScheme(tutorial.page == .cooking ? .dark : colorScheme)
  }

  private var library: some View {
    LibraryScreen()
      .sheet(isPresented: $tutorial.showsForm, onDismiss: tutorial.formDidClose) {
        PracticeForm(tutorial: tutorial)
      }
  }

  private var recipe: some View {
    NavigationStack {
      RecipeDetailView(recipeDetails: tutorial.recipe, scaleFactor: $tutorial.scaleFactor)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { AppRouter.shared.closeTutorial() }
          }
        }
        .onChange(of: tutorial.scaleFactor) { tutorial.scaled(to: tutorial.scaleFactor) }
    }
  }
}

/// The form for a new recipe, which only the tutorial fills in. Nothing is saved.
private struct PracticeForm: View {
  @Bindable var tutorial: Tutorial

  var body: some View {
    let canSave = tutorial.lesson == .saveRecipe
    NavigationStack {
      RecipeEditFormView(
        recipeDetails: $tutorial.draft, isLocked: true, shownPart: tutorial.filledPart
      )
        .navigationTitle("Add a recipe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { AppRouter.shared.closeTutorial() }
          }
          ToolbarItem(placement: .primaryAction) {
            Button("Add") { tutorial.saveRecipe() }
              .buttonStyle(.glassProminent)
              .foregroundStyle(canSave ? Color.accentForeground : .secondary)
              .disabled(!canSave)
          }
        }
        .safeAreaBar(edge: .bottom) { TutorialBubble().padding(.bottom, 8) }
    }
    .interactiveDismissDisabled()
  }
}

// MARK: - Pages

private struct WelcomePage: View {
  let tutorial: Tutorial

  var body: some View {
    TutorialPage {
      FannedArtwork(names: ["Curry", "Pancake", "Salad"])
      PageText(
        title: "Recipes made for cooking",
        message: "Collect them from anywhere. Cook them with your hands full.")
    } buttons: {
      PrimaryButton("Get started") { tutorial.show(.units) }
      SecondaryButton("Skip") { AppRouter.shared.closeTutorial() }
    }
  }
}

private struct UnitsPage: View {
  let tutorial: Tutorial

  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault

  var body: some View {
    TutorialPage {
      Text("How do you measure?")
        .font(.largeTitle.bold())
        .multilineTextAlignment(.center)
        .accessibilityAddTraits(.isHeader)
      VStack(spacing: 10) {
        choice("Grams and milliliters", example: butter(metric: true), isOn: showsMetric) {
          showsMetric = true
        }
        choice("As the recipe says", example: butter(metric: false), isOn: !showsMetric) {
          showsMetric = false
        }
      }
      VStack(spacing: 10) {
        choice("Celsius first", example: oven(fahrenheitFirst: false), isOn: !fahrenheitFirst) {
          fahrenheitFirst = false
        }
        choice("Fahrenheit first", example: oven(fahrenheitFirst: true), isOn: fahrenheitFirst) {
          fahrenheitFirst = true
        }
      }
      Text("You can change this later in Settings.")
        .font(.footnote)
        .foregroundStyle(.secondary)
    } buttons: {
      PrimaryButton("Continue") { tutorial.show(.invitation) }
      SecondaryButton("Skip") { AppRouter.shared.closeTutorial() }
    }
    .sensoryFeedback(.selection, trigger: [showsMetric, fahrenheitFirst])
  }

  private func butter(metric: Bool) -> String {
    let text = tutorial.recipe.ingredients[1].text
    guard metric, let amount = text.metricAmount(scaledBy: 1) else { return text }
    return amount.text + amount.rest
  }

  private func oven(fahrenheitFirst: Bool) -> String {
    "180°C".showingBothTemperatures(fahrenheitFirst: fahrenheitFirst)
  }

  private func choice(
    _ title: LocalizedStringKey, example: String, isOn: Bool, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(title).fontWeight(.semibold)
          Text(example).font(.subheadline).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        Spacer()
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
          .font(.title3)
          .foregroundStyle(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
          .accessibilityHidden(true)
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .background(Color.cardBackground, in: .rect(cornerRadius: 20))
      .overlay {
        if isOn { RoundedRectangle(cornerRadius: 20).strokeBorder(.tint, lineWidth: 2) }
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }
}

private struct InvitationPage: View {
  let tutorial: Tutorial

  var body: some View {
    TutorialPage {
      FannedArtwork(names: [tutorial.recipe.recipe.name])
      PageText(
        title: "Try a practice recipe",
        message: "Add garlic toast to your library, then cook it. No kitchen needed, just 3 minutes.")
    } buttons: {
      PrimaryButton("Let’s cook") { tutorial.show(.library) }
      SecondaryButton("Explore on my own") { AppRouter.shared.closeTutorial() }
    }
  }
}

private struct FinishedPage: View {
  let tutorial: Tutorial

  var body: some View {
    TutorialPage {
      Image(systemName: "checkmark")
        .font(.system(size: 54, weight: .heavy))
        .foregroundStyle(Color.accentForeground)
        .frame(width: 120, height: 120)
        .background(.tint, in: .circle)
        .accessibilityHidden(true)
      PageText(
        title: "You’re ready to cook",
        message: "The practice recipe isn’t kept. After a real one, you can save a photo and a note for next time.")
    } buttons: {
      PrimaryButton("Continue") { tutorial.show(.addRecipe) }
    }
    .sensoryFeedback(.success, trigger: true) { _, _ in true }
  }
}

private struct AddRecipePage: View {
  var body: some View {
    TutorialPage {
      Text("Add your recipes")
        .font(.largeTitle.bold())
        .multilineTextAlignment(.center)
        .accessibilityAddTraits(.isHeader)
      VStack(spacing: 10) {
        row(
          "Share from Safari", "On a recipe page, tap Share, then Recipes.",
          systemImage: "square.and.arrow.up")
        Button {
          AppRouter.shared.closeTutorial(to: .addFromLink)
        } label: {
          row(
            "Paste a link", "Works with most recipe sites.", systemImage: "link", isButton: true)
        }
        Button {
          AppRouter.shared.closeTutorial(to: .writeRecipe)
        } label: {
          row(
            "Write your own", "Type it in yourself.",
            systemImage: "square.and.pencil", isButton: true)
        }
      }
      .buttonStyle(.plain)
      Text("Found a recipe in a video? Muse can add it for you. Set it up in Settings.")
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    } buttons: {
      PrimaryButton("Go to my library") { AppRouter.shared.closeTutorial() }
    }
  }

  private func row(
    _ title: LocalizedStringKey, _ message: LocalizedStringKey, systemImage: String,
    isButton: Bool = false
  ) -> some View {
    HStack(spacing: 14) {
      Image(systemName: systemImage)
        .font(.title3.weight(.semibold))
        .foregroundStyle(.tint)
        .frame(width: 32)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(title).font(.headline)
        Text(message).font(.subheadline).foregroundStyle(.secondary)
      }
      .multilineTextAlignment(.leading)
      Spacer(minLength: 0)
      if isButton {
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.bold))
          .foregroundStyle(.tertiary)
          .accessibilityHidden(true)
      }
    }
    .detailCard()
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Shared by the pages

/// Content in the middle, which scrolls when the text is large, over its buttons.
private struct TutorialPage<Content: View, Buttons: View>: View {
  @ViewBuilder let content: Content
  @ViewBuilder let buttons: Buttons

  var body: some View {
    GeometryReader { geometry in
      ScrollView {
        VStack(spacing: 24) { content }
          .padding(.horizontal, 24)
          .padding(.vertical, 20)
          .frame(maxWidth: 560)
          .frame(maxWidth: .infinity, minHeight: geometry.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
    .safeAreaBar(edge: .bottom) {
      VStack(spacing: 6) { buttons }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
    }
    .background(Color.screenBackground)
  }
}

private struct PageText: View {
  let title: LocalizedStringKey
  let message: LocalizedStringKey

  var body: some View {
    VStack(spacing: 12) {
      Text(title)
        .font(.largeTitle.bold())
        .accessibilityAddTraits(.isHeader)
      Text(message)
        .font(.title3)
        .foregroundStyle(.secondary)
    }
    .multilineTextAlignment(.center)
  }
}

private struct PrimaryButton: View {
  let title: LocalizedStringKey
  let action: () -> Void

  init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
    self.title = title
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.headline)
        .foregroundStyle(Color.accentForeground)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
    .buttonStyle(.glassProminent)
    .controlSize(.large)
  }
}

private struct SecondaryButton: View {
  let title: LocalizedStringKey
  let action: () -> Void

  init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
    self.title = title
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.body.weight(.medium))
        .multilineTextAlignment(.center)
        .foregroundStyle(.secondary)
        .padding(12)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

/// The app's artwork for a few dishes, like a hand of cards.
private struct FannedArtwork: View {
  /// Not shown. They choose the emoji.
  let names: [String]

  var body: some View {
    ZStack {
      ForEach(Array(names.enumerated()), id: \.offset) { index, name in
        let offset = Double(index) - Double(names.count - 1) / 2
        RecipeArtwork(photo: nil, recipe: recipe(named: name))
          .frame(width: 118, height: 156)
          .clipShape(.rect(cornerRadius: 26))
          .shadow(color: .black.opacity(0.18), radius: 12, y: 6)
          .rotationEffect(.degrees(offset * 12))
          .offset(x: offset * 98, y: abs(offset) * 14)
          .zIndex(-abs(offset))
      }
    }
    .padding(.bottom, 16)
    .accessibilityHidden(true)
  }

  private func recipe(named name: String) -> Recipe {
    var recipe = Recipe(id: UUID())
    recipe.name = name
    return recipe
  }
}

#Preview("Welcome") { TutorialScreen(tutorial: Tutorial(startingAt: .welcome), colorScheme: .light) }
#Preview("Add") { TutorialScreen(tutorial: Tutorial(startingAt: .addRecipe), colorScheme: .light) }
