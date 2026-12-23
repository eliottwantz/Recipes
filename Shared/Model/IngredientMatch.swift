import Foundation
import SQLiteData

/// A saved recipe that uses ingredients the user has.
struct IngredientMatch: Equatable, Identifiable, Sendable {
  let recipe: Recipe
  /// How many of the recipe's ingredients the user has.
  let ingredientCount: Int
  /// How many ingredients the recipe has in all.
  var totalCount: Int
  /// The names of the ingredients the user doesn't have, in the recipe's order.
  var missing: [String]

  var id: Recipe.ID { recipe.id }

  /// Finds the recipes that use the most of the given ingredients, best first.
  struct Request: FetchKeyRequest {
    let words: Set<String>
    var limit = 10

    init(ingredients: String) {
      words = Self.words(in: ingredients)
    }

    func fetch(_ db: Database) throws -> [IngredientMatch] {
      guard !words.isEmpty else { return [] }
      var found: [Recipe.ID: (words: Set<String>, ingredients: Int)] = [:]
      var all: [Recipe.ID: (count: Int, missing: [String])] = [:]
      for ingredient in try RecipeIngredient.order(by: \.position).fetchAll(db) {
        all[ingredient.recipeId, default: (0, [])].count += 1
        let matching = words.intersection(Self.words(in: ingredient.text))
        guard !matching.isEmpty else {
          all[ingredient.recipeId, default: (0, [])].missing.append(ingredient.text.ingredientName)
          continue
        }
        found[ingredient.recipeId, default: ([], 0)].words.formUnion(matching)
        found[ingredient.recipeId, default: ([], 0)].ingredients += 1
      }
      return try Recipe.where { $0.id.in(Array(found.keys)) }.fetchAll(db)
        .sorted {
          let (first, second) = (found[$0.id]!, found[$1.id]!)
          return (second.words.count, second.ingredients, $0.name)
            < (first.words.count, first.ingredients, $1.name)
        }
        .prefix(limit)
        .map {
          IngredientMatch(
            recipe: $0, ingredientCount: found[$0.id]!.ingredients,
            totalCount: all[$0.id]?.count ?? 0, missing: all[$0.id]?.missing ?? [])
        }
    }

    /// Words without case, accents or plural endings, so that "Tomatoes" matches "tomato".
    static func words(in text: String) -> Set<String> {
      Set(
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
          .replacing("œ", with: "oe")
          .split { !$0.isLetter }
          .filter { $0.count > 2 && !ignoredWords.contains(String($0)) }
          .map { word in
            for ending in ["oes", "aux", "s", "x"] where word.hasSuffix(ending) && word.count > 4 {
              let stem = word.dropLast(ending.count)
              return ending == "oes" ? stem + "o" : ending == "aux" ? stem + "au" : String(stem)
            }
            return String(word)
          })
    }

    private static let ignoredWords: Set<String> = [
      "and", "the", "some", "with", "have", "for", "cup", "cups", "tbsp", "tsp", "fresh",
      "large", "small", "chopped", "minced", "sliced", "diced", "taste", "extra",
      "avec", "des", "les", "une", "pour", "soupe", "cafe", "cuillere", "cuilleres", "frais",
    ]
  }
}
