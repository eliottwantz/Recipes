import CryptoKit
import Foundation

extension RecipeDetails {
  /// Photos are left out, because they have to be downloaded: see `RecipeImporter`.
  ///
  /// Every ID derives from the recipe's, so that importing the same recipe twice, or on two
  /// devices at once, produces the same rows instead of duplicates once iCloud syncs them.
  init(_ source: SchemaRecipe, id: UUID? = nil) {
    let id = id ?? source.id ?? UUID()
    let prepMinutes = source.prepMinutes ?? 0
    self.init(
      recipe: Recipe(
        id: id,
        name: source.name ?? "",
        summary: source.description,
        author: source.author,
        category: source.category,
        cuisine: source.cuisine,
        keywords: source.keywords,
        website: source.url,
        // "4", "4 servings" and "Serves 4" add nothing to the number.
        yield: source.yield.flatMap {
          $0.wholeMatch(of: #/(?i)(?:serves|pour)?\s*\d*\s*(?:servings?|portions?|people|persons?|personnes?|parts?)?/#)
            == nil ? $0 : nil
        },
        servings: source.servings ?? 0,
        prepTimeMinutes: prepMinutes,
        // Without a cooking time, show whatever the total leaves after preparation.
        cookTimeMinutes: source.cookMinutes
          ?? source.totalMinutes.map { max(0, $0 - prepMinutes) } ?? 0,
        nutrition: source.nutrition,
        notes: source.notes,
        createdAt: source.dateCreated ?? .now
      ),
      ingredients: source.ingredients.enumerated().map { index, text in
        RecipeIngredient(
          id: id.derived("ingredient", index), recipeId: id, position: index, text: text)
      },
      instructions: source.steps.enumerated().map { index, step in
        RecipeInstruction(
          id: id.derived("instruction", index), recipeId: id, position: index,
          section: step.section, text: step.text)
      }
    )
  }
}

extension SchemaRecipe {
  /// - Parameter includesPhotos: Embeds the photos, which makes the file large but complete.
  init(_ details: RecipeDetails, includesPhotos: Bool) {
    let recipe = details.recipe
    self.init(
      id: recipe.id,
      name: recipe.name,
      description: recipe.summary,
      author: recipe.author,
      url: recipe.website,
      images: includesPhotos
        ? details.photos.map { "data:image/jpeg;base64," + $0.photoData.base64EncodedString() }
        : [],
      category: recipe.category,
      cuisine: recipe.cuisine,
      keywords: recipe.keywords,
      yield: recipe.yield,
      servings: recipe.servings > 0 ? recipe.servings : nil,
      prepMinutes: recipe.prepTimeMinutes > 0 ? recipe.prepTimeMinutes : nil,
      cookMinutes: recipe.cookTimeMinutes > 0 ? recipe.cookTimeMinutes : nil,
      totalMinutes: recipe.prepTimeMinutes > 0 && recipe.cookTimeMinutes > 0
        ? recipe.prepTimeMinutes + recipe.cookTimeMinutes : nil,
      ingredients: details.ingredients.map(\.text),
      steps: details.instructions.map { Step(section: $0.section, text: $0.text) },
      nutrition: recipe.nutrition,
      dateCreated: recipe.createdAt,
      notes: recipe.notes
    )
  }
}

extension UUID {
  func derived(_ kind: String, _ index: Int) -> UUID {
    let digest = SHA256.hash(data: Data("\(uuidString)/\(kind)/\(index)".utf8))
    var bytes = Array(digest.prefix(16))
    bytes[6] = bytes[6] & 0x0F | 0x80  // Version 8: custom
    bytes[8] = bytes[8] & 0x3F | 0x80
    return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
  }
}
