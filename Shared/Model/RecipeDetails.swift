import Foundation
import SQLiteData

/// A recipe with everything that belongs to it.
struct RecipeDetails: Equatable, Identifiable, Sendable {
  var recipe: Recipe
  var ingredients: [RecipeIngredient] = []
  var instructions: [RecipeInstruction] = []
  var photos: [RecipePhoto] = []

  var id: Recipe.ID { recipe.id }

  static var empty: RecipeDetails { RecipeDetails(recipe: Recipe(id: UUID())) }
}

// MARK: - Storage

extension RecipeDetails {
  /// The value is nil when the recipe doesn't exist, for example after another device deleted it.
  struct Request: FetchKeyRequest {
    let id: Recipe.ID

    func fetch(_ db: Database) throws -> RecipeDetails? {
      guard let recipe = try Recipe.find(id).fetchOne(db) else { return nil }
      return RecipeDetails(
        recipe: recipe,
        ingredients: try RecipeIngredient.where { $0.recipeId.eq(id) }
          .order { ($0.position, $0.id) }.fetchAll(db),
        instructions: try RecipeInstruction.where { $0.recipeId.eq(id) }
          .order { ($0.position, $0.id) }.fetchAll(db),
        photos: try RecipePhoto.where { $0.recipeId.eq(id) }
          .order { ($0.position, $0.id) }.fetchAll(db)
      )
    }
  }

  /// Creates or updates the recipe. Only writes rows that changed, so that iCloud only has to
  /// sync those and can merge them with changes from other devices.
  func save(in db: Database) throws {
    var new = normalized()
    let old = try Request(id: id).fetch(db)

    if new != old {
      if old != nil { new.recipe.updatedAt = .now }
      try Recipe.upsert { new.recipe }.execute(db)
    }

    for row in new.ingredients where old?.ingredients.contains(row) != true {
      try RecipeIngredient.upsert { row }.execute(db)
    }
    for row in new.instructions where old?.instructions.contains(row) != true {
      try RecipeInstruction.upsert { row }.execute(db)
    }
    for row in new.photos where old?.photos.contains(row) != true {
      try RecipePhoto.upsert { row }.execute(db)
    }

    guard let old else { return }
    let keptIDs = Set(
      new.ingredients.map(\.id) + new.instructions.map(\.id) + new.photos.map(\.id))
    for row in old.ingredients where !keptIDs.contains(row.id) {
      try RecipeIngredient.delete(row).execute(db)
    }
    for row in old.instructions where !keptIDs.contains(row.id) {
      try RecipeInstruction.delete(row).execute(db)
    }
    for row in old.photos where !keptIDs.contains(row.id) {
      try RecipePhoto.delete(row).execute(db)
    }
  }

  /// Trims texts, drops empty rows and numbers the rest in order.
  func normalized() -> Self {
    var copy = self
    copy.recipe.name = recipe.name.trimmingCharacters(in: .whitespacesAndNewlines)
    for keyPath in [
      \Recipe.summary, \.author, \.category, \.cuisine, \.keywords, \.website, \.yield, \.notes,
    ] {
      copy.recipe[keyPath: keyPath] = recipe[keyPath: keyPath]?.trimmedOrNil
    }
    if recipe.nutrition?.isEmpty == true { copy.recipe.nutrition = nil }

    copy.ingredients = ingredients
      .compactMap { row in
        var row = row
        guard let text = row.text.trimmedOrNil else { return nil }
        row.text = text
        return row
      }
    copy.instructions = instructions
      .compactMap { row in
        var row = row
        guard let text = row.text.trimmedOrNil else { return nil }
        row.text = text
        row.section = row.section?.trimmedOrNil
        return row
      }
    for index in copy.ingredients.indices { copy.ingredients[index].position = index }
    for index in copy.instructions.indices { copy.instructions[index].position = index }
    for index in copy.photos.indices { copy.photos[index].position = index }
    return copy
  }
}

extension String {
  fileprivate var trimmedOrNil: String? {
    let text = trimmingCharacters(in: .whitespacesAndNewlines)
    return text.isEmpty ? nil : text
  }
}
