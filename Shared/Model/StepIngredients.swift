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
