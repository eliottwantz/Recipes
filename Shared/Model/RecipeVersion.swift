import Foundation
import SQLiteData

/// The parts of a recipe that change how it's cooked, to compare before and after the user's edits.
struct RecipeVersion: Codable, Equatable, Sendable {
  struct Step: Codable, Equatable, Hashable, Sendable {
    var section: String?
    var text: String
  }

  var name: String
  var servings: Int
  var yield: String?
  var prepTimeMinutes: Int
  var cookTimeMinutes: Int
  var ingredients: [String]
  var steps: [Step]

  init(_ details: RecipeDetails) {
    name = details.recipe.name
    servings = details.recipe.servings
    yield = details.recipe.yield
    prepTimeMinutes = details.recipe.prepTimeMinutes
    cookTimeMinutes = details.recipe.cookTimeMinutes
    ingredients = details.ingredients.map(\.text)
    steps = details.instructions.map { Step(section: $0.section, text: $0.text) }
  }

  init?(json: String) {
    guard let version = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)) else {
      return nil
    }
    self = version
  }

  var json: String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
  }
}

extension RecipeOriginal {
  /// Nothing when iCloud hasn't delivered the content.
  var version: RecipeVersion? { RecipeVersion(json: content) }

  /// Two devices can each keep an original before they sync. The first one is right.
  static func request(for recipeId: Recipe.ID) -> SelectOf<RecipeOriginal> {
    Self.where { $0.recipeId.eq(recipeId) }.order { ($0.createdAt, $0.id) }
  }

  static func forget(for recipeId: Recipe.ID, in db: Database) throws {
    try Self.where { $0.recipeId.eq(recipeId) }.delete().execute(db)
  }
}

extension RecipeDetails {
  /// Saves the user's edits. The first time they change how someone else's recipe is cooked, its
  /// original is kept to compare with. Changing everything back removes it.
  func saveEdits(in db: Database) throws {
    let old = try Request(id: id).fetch(db)
    try save(in: db)
    guard let old else { return }

    let version = RecipeVersion(normalized())
    if let original = try RecipeOriginal.request(for: id).fetchOne(db) {
      if original.version == version { try RecipeOriginal.forget(for: id, in: db) }
    } else if old.recipe.author != nil || old.recipe.website != nil, RecipeVersion(old) != version {
      let original = RecipeOriginal(id: UUID(), recipeId: id, content: RecipeVersion(old).json)
      try RecipeOriginal.insert { original }.execute(db)
    }
  }

  /// Puts the original back, and leaves the rest, such as notes and photos, as it is.
  func restoring(_ version: RecipeVersion) -> Self {
    var copy = self
    copy.recipe.name = version.name
    copy.recipe.servings = version.servings
    copy.recipe.yield = version.yield
    copy.recipe.prepTimeMinutes = version.prepTimeMinutes
    copy.recipe.cookTimeMinutes = version.cookTimeMinutes
    // Keeps the rows that exist, so that iCloud only has to sync their texts.
    copy.ingredients = version.ingredients.enumerated().map { index, text in
      RecipeIngredient(
        id: ingredients.indices.contains(index) ? ingredients[index].id : UUID(), recipeId: id,
        position: index, text: text)
    }
    copy.instructions = version.steps.enumerated().map { index, step in
      RecipeInstruction(
        id: instructions.indices.contains(index) ? instructions[index].id : UUID(), recipeId: id,
        position: index, section: step.section, text: step.text)
    }
    return copy
  }
}

/// A line of a comparison between two lists of texts.
struct DiffLine: Equatable, Identifiable {
  enum Change { case same, removed, added }

  let id: Int
  let change: Change
  let text: String

  /// In the order of the new list, with what was removed where it used to be.
  static func compare(_ old: [String], _ new: [String]) -> [DiffLine] {
    var removed: Set<Int> = []
    var added: Set<Int> = []
    for change in new.difference(from: old) {
      switch change {
      case .remove(let offset, _, _): removed.insert(offset)
      case .insert(let offset, _, _): added.insert(offset)
      }
    }
    var lines: [DiffLine] = []
    func append(_ change: Change, _ text: String) {
      lines.append(DiffLine(id: lines.count, change: change, text: text))
    }
    var (oldIndex, newIndex) = (0, 0)
    while oldIndex < old.count || newIndex < new.count {
      if removed.contains(oldIndex) {
        append(.removed, old[oldIndex])
        oldIndex += 1
      } else if added.contains(newIndex) {
        append(.added, new[newIndex])
        newIndex += 1
      } else {
        append(.same, new[newIndex])
        oldIndex += 1
        newIndex += 1
      }
    }
    return lines
  }
}
