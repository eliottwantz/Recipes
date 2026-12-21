import SQLiteData
import SwiftUI

/// A recipe in the library's grid: its photo or artwork, name, time and servings.
struct RecipeCard: View {
  let recipe: Recipe
  /// `nil` when the library isn't selecting.
  var isSelected: Bool?
  /// Loaded per card, so only for the recipes on screen.
  @FetchOne private var thumbnail: Data?

  init(recipe: Recipe, isSelected: Bool? = nil) {
    self.recipe = recipe
    self.isSelected = isSelected
    _thumbnail = .thumbnail(of: recipe.id)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Color.clear
        .aspectRatio(4 / 3, contentMode: .fit)
        .overlay { RecipeArtwork(photo: thumbnail, recipe: recipe) }
        .clipped()

      VStack(alignment: .leading, spacing: 3) {
        Text(recipe.name)
          .font(.subheadline.weight(.semibold))
          .lineLimit(2, reservesSpace: true)
          .multilineTextAlignment(.leading)
        RecipeFacts(recipe: recipe)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 10)
    }
    .background(Color.cardBackground)
    .clipShape(.rect(cornerRadius: 22))
    .overlay {
      if isSelected == true {
        RoundedRectangle(cornerRadius: 22).strokeBorder(.tint, lineWidth: 3)
      }
    }
    .overlay(alignment: .topTrailing) {
      if let isSelected {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .font(.title2)
          .symbolRenderingMode(.palette)
          .foregroundStyle(isSelected ? Color.accentForeground : .white, isSelected ? Color.accentColor : .black.opacity(0.25))
          .padding(10)
          .accessibilityHidden(true)
      }
    }
    .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
    .contentShape(.rect(cornerRadius: 22))
    .accessibilityElement(children: .combine)
  }
}

/// "45 min · 4 servings", leaving out what isn't known.
struct RecipeFacts: View {
  let recipe: Recipe

  var body: some View {
    HStack(spacing: 4) {
      if recipe.totalTimeMinutes > 0 {
        Text(recipe.totalTimeMinutes.formattedAsMinutes)
      }
      if recipe.totalTimeMinutes > 0, recipe.servings > 0 {
        Text(verbatim: "·").accessibilityHidden(true)
      }
      if recipe.servings > 0 {
        Text("^[\(recipe.servings) serving](inflect: true)")
      }
    }
    .lineLimit(1)
  }
}

extension FetchOne where Value == Data? {
  /// The thumbnail of a recipe's first photo.
  static func thumbnail(of recipeId: Recipe.ID) -> Self {
    FetchOne(
      wrappedValue: nil,
      RecipePhoto.where { $0.recipeId.eq(recipeId) }
        .order { ($0.position, $0.id) }
        .limit(1)
        .select(\.thumbnailData)
    )
  }
}
