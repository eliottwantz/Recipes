import SQLiteData
import SwiftUI

/// The dishes of the meal, with the texts of their steps as the app shows them.
struct Meal {
  let dishes: MealDishes
  /// As in the recipe, with the amounts of the ingredients.
  private let stepTexts: [Recipe.ID: [String]]
  private let colors: [Recipe.ID: Color]
  private let fahrenheitFirst: Bool
  private let showsMetric: Bool

  init(recipes: [RecipeDetails], fahrenheitFirst: Bool, showsMetric: Bool) {
    dishes = MealDishes(recipes)
    stepTexts = Dictionary(
      recipes.map { ($0.id, $0.stepTexts(metric: showsMetric)) }, uniquingKeysWith: { $1 })
    colors = Self.colors(for: recipes)
    self.fahrenheitFirst = fahrenheitFirst
    self.showsMetric = showsMetric
  }

  var recipes: [RecipeDetails] { dishes.recipes }

  /// Without the user's units and temperatures, for the views that add them.
  func plainText(of task: MealTask) -> String {
    guard let step = task.step else { return String(localized: "Get the ingredients ready") }
    let texts = stepTexts[task.id.recipeId] ?? []
    return texts.indices.contains(step) ? texts[step] : task.text
  }

  func text(of task: MealTask) -> String {
    plainText(of: task).shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric)
  }

  /// "🍛 Add chicken…", to recognize the dish by.
  func shortText(of task: MealTask) -> String {
    let emoji = dishes[task.id.recipeId].map { RecipeEmoji.emoji(for: $0.recipe) }
    return [emoji, text(of: task)].compactMap(\.self).joined(separator: " ")
  }

  func color(of id: Recipe.ID) -> Color { colors[id] ?? .secondary }

  /// A different one for each dish, wherever it shows. Close to its artwork, unless another dish
  /// has that one.
  private static func colors(for recipes: [RecipeDetails]) -> [Recipe.ID: Color] {
    var free = DishColor.allCases
    var colors: [Recipe.ID: Color] = [:]
    for details in recipes {
      let favorite = DishColor(artworkOf: details.recipe)
      let color = free.contains(favorite) ? favorite : free.first ?? favorite
      free.removeAll { $0 == color }
      colors[details.id] = color.color
    }
    return colors
  }
}

private enum DishColor: CaseIterable {
  case blue, orange, green, pink, purple

  init(artworkOf recipe: Recipe) {
    self =
      switch RecipeArtwork.hue(of: recipe) {
      case .sand, .red, .yellow, .orange: .orange
      case .green: .green
      case .purple: .purple
      case .blue: .blue
      case .pink: .pink
      }
  }

  /// Lighter in dark mode, to be read as text.
  var color: Color {
    let (light, dark) =
      switch self {
      case .blue: (0x1F6FB5, 0x7CC0F8)
      case .orange: (0xB9521A, 0xFF9F64)
      case .green: (0x2F7D3B, 0x7FD48A)
      case .pink: (0xB03A68, 0xFF9DBF)
      case .purple: (0x6B4BB8, 0xC3A8FF)
      }
    return Color(
      uiColor: UIColor { traits in
        let hex = traits.userInterfaceStyle == .dark ? dark : light
        return UIColor(
          red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
          blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
      })
  }
}

/// Loads the dishes, and follows their changes from other devices.
struct MealLoader<Content: View>: View {
  @ViewBuilder private let content: (Meal) -> Content
  @Fetch private var recipes: [RecipeDetails]
  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  /// Kept, because finding the times and amounts in every step takes a while.
  @State private var meal: Meal?

  init(ids: [Recipe.ID], @ViewBuilder content: @escaping (Meal) -> Content) {
    self.content = content
    _recipes = Fetch(wrappedValue: [], MealRecipes(ids: ids))
  }

  var body: some View {
    ZStack {
      if let meal, !meal.recipes.isEmpty { content(meal) }
    }
    .onChange(of: recipes, initial: true) { load() }
    .onChange(of: [fahrenheitFirst, showsMetric]) { load() }
  }

  private func load() {
    meal = Meal(recipes: recipes, fahrenheitFirst: fahrenheitFirst, showsMetric: showsMetric)
  }
}

/// The recipes of a meal, in the order they were chosen. Leaves out the ones deleted since.
private struct MealRecipes: FetchKeyRequest {
  let ids: [Recipe.ID]

  func fetch(_ db: Database) throws -> [RecipeDetails] {
    try ids.compactMap { try RecipeDetails.Request(id: $0).fetch(db) }
  }
}

/// A dish's photo or artwork, as a small circle.
struct DishIcon: View {
  let details: RecipeDetails
  var size: CGFloat = 32

  var body: some View {
    RecipeArtwork(photo: details.photos.first?.thumbnailData, recipe: details.recipe)
      .frame(width: size, height: size)
      .clipShape(.circle)
      .accessibilityHidden(true)
  }
}
