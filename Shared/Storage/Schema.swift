import Foundation
import SQLiteData

// MARK: - Synced with iCloud

@Table("recipes")
struct Recipe: Identifiable, Hashable, Sendable {
  let id: UUID
  var name = ""
  var summary: String?
  var author: String?
  var category: String?
  var cuisine: String?
  /// Separated by commas, like in schema.org.
  var keywords: String?
  var website: String?
  /// What the recipe makes when that isn't simply servings, such as "24 cookies".
  var yield: String?
  /// 0 when unknown, like both times.
  var servings = 0
  var prepTimeMinutes = 0
  var cookTimeMinutes = 0
  @Column(as: Nutrition?.JSONRepresentation.self)
  var nutrition: Nutrition?
  /// Written by the user. Imports never fill them in.
  var notes: String?
  var createdAt: Date = .now
  var updatedAt: Date = .now
}

@Table("recipe_ingredients")
struct RecipeIngredient: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var position = 0
  var text = ""
}

@Table("recipe_instructions")
struct RecipeInstruction: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var position = 0
  /// The part of the recipe this step belongs to, such as "For the sauce".
  var section: String?
  var text = ""
}

@Table("recipe_photos")
struct RecipePhoto: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var position = 0
  /// Enough for the recipe list, which would be slow if it loaded full-size photos.
  var thumbnailData = Data()
  var photoData = Data()
}

// MARK: - Only on this device

/// A running timer. Alarms belong to one device, so these are never synced.
@Table("cooking_timers")
struct CookingTimer: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var recipeName = ""
  var instructionStep: Int?
  var endDate: Date = .now
}

extension Recipe {
  var websiteURL: URL? {
    website.flatMap(URL.init(string:)).flatMap {
      ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil
    }
  }

  var totalTimeMinutes: Int { prepTimeMinutes + cookTimeMinutes }
}

extension Recipe {
  /// Recipes that contain every word of the search, in any text a recipe is known by.
  static func matching(_ search: String) -> Where<Recipe> {
    search.split(whereSeparator: \.isWhitespace).map(String.init)
      .reduce(Recipe.all) { query, word in
        query.where { recipe in
          let inIngredients =
            RecipeIngredient
            .where { $0.recipeId.eq(recipe.id) && $textContains($0.text, word) }
            .exists()
          let texts = #sql(
            """
            concat_ws(char(10), \(recipe.name), \(recipe.author), \(recipe.category), \
            \(recipe.cuisine), \(recipe.keywords))
            """,
            as: String.self
          )
          $textContains(texts, word) || inIngredients
        }
      }
  }
}
