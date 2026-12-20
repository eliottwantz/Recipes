import SQLiteData
import SwiftUI

/// A recipe in a list, with its photo, servings and time.
struct RecipeRow: View {
  let recipe: Recipe
  /// Loaded per row, so only for the recipes on screen.
  @FetchOne private var thumbnail: Data?

  init(recipe: Recipe) {
    self.recipe = recipe
    _thumbnail = FetchOne(
      wrappedValue: nil,
      RecipePhoto.where { $0.recipeId.eq(recipe.id) }
        .order { ($0.position, $0.id) }
        .limit(1)
        .select(\.thumbnailData)
    )
  }

  var body: some View {
    HStack(spacing: 16) {
      DataImage(thumbnail)
        .frame(width: 100, height: 100)
        .clipShape(.rect(cornerRadius: 12))

      VStack(alignment: .leading) {
        Text(recipe.name)
          .font(.headline)
          .lineLimit(2)

        if recipe.servings > 0 || recipe.totalTimeMinutes > 0 {
          HStack(spacing: 8) {
            if recipe.servings > 0 {
              fact("\(recipe.servings)", systemImage: "person.2.fill")
                .accessibilityLabel("\(recipe.servings) servings")
            }
            if recipe.totalTimeMinutes > 0 {
              fact(recipe.totalTimeMinutes.formattedAsMinutes, systemImage: "clock.fill")
            }
          }
          .foregroundStyle(.secondary)
          .padding(.vertical, 4)
          .padding(.horizontal, 8)
          .background(.gray.opacity(0.3), in: .capsule)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func fact(_ text: String, systemImage: String) -> some View {
    HStack(spacing: 4) {
      Image(systemName: systemImage)
        .font(.footnote)
        .accessibilityHidden(true)
      Text(text)
        .font(.subheadline.weight(.medium))
    }
  }
}
