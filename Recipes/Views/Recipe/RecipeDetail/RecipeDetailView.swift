//
//  RecipeDetailView.swift
//  Recipes
//
//  Created by Eliott on 2025-11-09.
//

import SwiftUI

/// A recipe under its photo, with its ingredients and steps as tabs.
struct RecipeDetailView: View {
  let recipeDetails: RecipeDetails
  @Binding var scaleFactor: Double

  private enum Part: Hashable {
    case ingredients, steps
  }

  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @State private var part = Part.ingredients
  @State private var showsTitle = false
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  private var recipe: Recipe { recipeDetails.recipe }
  /// Lower in the tutorial, which is about what's under it.
  private var heroHeight: CGFloat { tutorial == nil ? 380 : 260 }

  var body: some View {
    ScrollView {
      VStack(spacing: 0) {
        RecipeHero(recipeDetails: recipeDetails, height: heroHeight)
        content
          .padding(.horizontal, 16)
          .padding(.top, 20)
          .padding(.bottom, 24)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Color.screenBackground, in: .rect(topLeadingRadius: 30, topTrailingRadius: 30))
          .padding(.top, -30)
      }
    }
    .background(Color.screenBackground)
    .ignoresSafeArea(.container, edges: .top)
    // A blur that the content shows through, rather than an opaque bar with a line under it.
    .scrollEdgeEffectStyle(.soft, for: .top)
    .onScrollGeometryChange(for: Bool.self) { [heroHeight] geometry in
      geometry.contentOffset.y > heroHeight - 120
    } action: { _, isPastHero in
      withAnimation(.easeOut(duration: 0.2)) { showsTitle = isPastHero }
    }
    .navigationTitle(showsTitle ? recipe.name : "")
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaBar(edge: .bottom) {
      VStack(spacing: 14) {
        TutorialBubble()
        if !recipeDetails.instructions.isEmpty { startButton }
      }
    }
    .onAppear {
      if recipeDetails.ingredients.isEmpty { part = .steps }
    }
  }

  @ViewBuilder private var content: some View {
    VStack(alignment: .leading, spacing: 26) {
      // The practice recipe's would push the servings under the bubble at large text sizes.
      if let summary = recipe.summary, tutorial == nil {
        Text(summary)
          .foregroundStyle(.secondary)
      }

      LastTimeCard(recipeId: recipe.id)
      OriginalLink(recipeDetails: recipeDetails)

      if !recipeDetails.ingredients.isEmpty, !recipeDetails.instructions.isEmpty {
        Picker("Show", selection: $part.animation(.snappy)) {
          Text("Ingredients").tag(Part.ingredients)
          Text("Steps · \(recipeDetails.instructions.count)").tag(Part.steps)
        }
        .pickerStyle(.segmented)
        .controlSize(.large)
        .disabledInTutorial()
      }

      switch part {
      case .ingredients where !recipeDetails.ingredients.isEmpty:
        IngredientsSection(recipeDetails: recipeDetails, scaleFactor: $scaleFactor)
          .transition(.opacity)
      case .steps where !recipeDetails.instructions.isEmpty:
        StepsSection(recipeDetails: recipeDetails, scaleFactor: scaleFactor)
          .transition(.opacity)
      default:
        EmptyView()
      }

      if let notes = recipe.notes {
        DetailSection("Notes") { Text(notes.shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric)).detailCard() }
      }
      // The practice recipe isn't in the database, so nothing can be added to it.
      if tutorial == nil {
        RecipeTechniquesSection(recipeId: recipe.id)
        JournalSection(recipeId: recipe.id)
        PhotosSection(recipeDetails: recipeDetails)
      }
      if let nutrition = recipe.nutrition, !nutrition.isEmpty {
        NutritionSection(nutrition: nutrition)
      }
      if recipe.author != nil || recipe.websiteURL != nil {
        source
      }
      if !tags.isEmpty {
        tagList
      }
    }
  }

  /// Categories, cuisine and keywords: useful for searching, so they come last.
  private var tagList: some View {
    DetailSection("Tags") { TagList(tags: tags) }
  }

  private var startButton: some View {
    Button {
      if let tutorial {
        tutorial.startCooking()
      } else {
        AppRouter.shared.openCookingScreen(for: recipeDetails.id, scaleFactor: scaleFactor)
      }
    } label: {
      Label("Start cooking", systemImage: "play.fill")
        .font(.headline)
        .foregroundStyle(Color.accentForeground)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
    .buttonStyle(.glassProminent)
    .controlSize(.large)
    .tutorialTarget(.startCooking, cornerRadius: 28)
    .padding(.horizontal, 16)
    .padding(.bottom, 4)
  }

  private var tags: [String] {
    [recipe.category, recipe.cuisine, recipe.keywords].compactMap(\.self)
      .flatMap { $0.split(separator: ",") }
      .map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
  }

  private var source: some View {
    DetailSection("Source") {
      VStack(alignment: .leading, spacing: 12) {
        if let author = recipe.author {
          Label(author, systemImage: "person")
        }
        if let url = recipe.websiteURL {
          SourceLink(url: url)
        }
      }
      .detailCard()
    }
  }
}

/// The photo, or artwork, stretching when pulled down, with the name and key facts over it.
private struct RecipeHero: View {
  let recipeDetails: RecipeDetails
  let height: CGFloat

  private var recipe: Recipe { recipeDetails.recipe }

  var body: some View {
    GeometryReader { geometry in
      let pull = max(0, geometry.frame(in: .scrollView).minY)
      RecipeArtwork(photo: recipeDetails.photos.first?.photoData, recipe: recipe)
        .frame(width: geometry.size.width, height: geometry.size.height + pull)
        .clipped()
        .overlay {
          LinearGradient(
            stops: [
              .init(color: .black.opacity(0.35), location: 0),
              .init(color: .clear, location: 0.3),
              .init(color: .clear, location: 0.5),
              .init(color: .black.opacity(0.7), location: 1),
            ],
            startPoint: .top, endPoint: .bottom)
        }
        .offset(y: -pull)
    }
    .frame(height: height)
    .overlay(alignment: .bottomLeading) {
      VStack(alignment: .leading, spacing: 12) {
        Text(recipe.name)
          .font(.largeTitle.bold())
          .foregroundStyle(.white)
          .lineLimit(3)
          .minimumScaleFactor(0.7)
          .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
          .accessibilityAddTraits(.isHeader)
        if !facts.isEmpty {
          HStack(spacing: 6) {
            ForEach(facts, id: \.text) { fact in
              Label(fact.text, systemImage: fact.symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .glassEffect(.clear, in: .capsule)
            }
          }
        }
      }
      .padding(.horizontal, 16)
      .padding(.bottom, 48)
    }
  }

  private var facts: [(text: String, symbol: String)] {
    var facts: [(String, String)] = []
    if recipe.totalTimeMinutes > 0 { facts.append((recipe.totalTimeMinutes.formattedAsMinutes, "clock")) }
    if let calories = recipe.nutrition?.calories {
      facts.append((calories.formatted(.number.precision(.fractionLength(0))) + " kcal", "flame"))
    }
    if let cuisine = recipe.cuisine?.split(separator: ",").first {
      facts.append((cuisine.trimmingCharacters(in: .whitespaces), "fork.knife"))
    }
    return facts
  }
}

/// The numbered steps, with a heading where each part of the recipe starts.
private struct StepsSection: View {
  let recipeDetails: RecipeDetails
  let scaleFactor: Double

  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault

  var body: some View {
    let instructions = recipeDetails.instructions
    let texts = recipeDetails.stepTexts(scaledBy: scaleFactor, metric: showsMetric)
    VStack(alignment: .leading, spacing: 12) {
      ForEach(Array(instructions.enumerated()), id: \.element.id) { index, step in
        if let section = step.section, index == 0 || instructions[index - 1].section != section {
          Text(section)
            .font(.headline)
            .padding(.top, index == 0 ? 0 : 10)
            .accessibilityAddTraits(.isHeader)
        }
        HStack(alignment: .firstTextBaseline, spacing: 12) {
          StepNumber(index + 1)
          StepText(
            text: texts[index].shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric))
        }
        .detailCard()
      }
    }
  }
}

// MARK: - Shared by the sections, and with techniques

struct TagList: View {
  let tags: [String]

  var body: some View {
    FlowLayout(spacing: 6) {
      ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in
        Text(verbatim: tag)
          .font(.footnote.weight(.medium))
          .foregroundStyle(.secondary)
          .padding(.horizontal, 10)
          .padding(.vertical, 5)
          .background(Color.cardBackground, in: .capsule)
      }
    }
  }
}

/// Opens the page something came from.
struct SourceLink: View {
  let url: URL

  var body: some View {
    Link(destination: url) {
      HStack {
        Label(url.host() ?? url.absoluteString, systemImage: "safari")
          .lineLimit(1)
        Spacer()
        Image(systemName: "arrow.up.right")
          .font(.caption)
      }
    }
  }
}

struct StepNumber: View {
  let number: Int

  init(_ number: Int) { self.number = number }

  var body: some View {
    Text("\(number)")
      .font(.subheadline.weight(.bold).monospacedDigit())
      .foregroundStyle(Color.accentForeground)
      .frame(minWidth: 26, minHeight: 26)
      .background(.tint, in: .circle)
      .accessibilityLabel("Step \(number)")
  }
}

struct DetailSection<Content: View, Actions: View>: View {
  private let title: LocalizedStringKey
  private let content: Content
  private let actions: Actions

  init(
    _ title: LocalizedStringKey,
    @ViewBuilder content: () -> Content,
    @ViewBuilder actions: () -> Actions = { EmptyView() }
  ) {
    self.title = title
    self.content = content()
    self.actions = actions()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(title)
          .font(.title3.weight(.bold))
          .accessibilityAddTraits(.isHeader)
        Spacer()
        actions
      }
      content
    }
  }
}

extension View {
  func detailCard() -> some View {
    frame(maxWidth: .infinity, alignment: .leading)
      .padding()
      .background(Color.cardBackground, in: .rect(cornerRadius: 20))
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    @Previewable @State var scaleFactor = 1.0
    NavigationStack {
      RecipeDetailView(recipeDetails: SampleRecipes.risotto, scaleFactor: $scaleFactor)
    }
  }
#endif
