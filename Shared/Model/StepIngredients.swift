import Foundation

extension String {
  /// The ingredient without its amount or preparation: "8 oz mushrooms, sliced" is "mushrooms",
  /// and "2 tbsp (30 ml) de beurre" is "beurre".
  var ingredientName: String {
    let parsed = parseIngredient()
    var name = parsed.quantityUnitRange.map { String(self[$0.upperBound...]) } ?? self
    name = name.replacing(/^\s*\([^)]*\)/, with: "")
      .replacing(/^\s*(?:(?:of|de|du|des)\s+|d['’]\s?)/.ignoresCase(), with: "")
    if let cut = name.firstIndex(where: { $0 == "," || $0 == "(" }) { name = String(name[..<cut]) }
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? self : trimmed
  }
}

extension RecipeDetails {
  /// The ingredients a step mentions, in the recipe's order.
  func ingredients(usedIn step: RecipeInstruction) -> [RecipeIngredient] {
    let stepWords = IngredientMatch.Request.words(in: step.text)
    guard !stepWords.isEmpty else { return [] }
    return ingredients.filter { ingredient in
      let words = IngredientMatch.Request.words(in: ingredient.text.ingredientName)
        .subtracting(Self.vagueWords)
      return !words.isDisjoint(with: stepWords)
    }
  }

  /// Words that describe an ingredient but would match unrelated steps.
  private static let vagueWords: Set<String> = [
    "white", "red", "green", "black", "yellow", "dry", "whole", "ground", "grated", "warm",
    "hot", "cold", "room", "temperature", "unsalted", "salted", "plain", "purpose", "clove",
    "blanc", "rouge", "vert", "noir", "sec", "chaud", "froid", "rape", "moulu",
  ]
}
