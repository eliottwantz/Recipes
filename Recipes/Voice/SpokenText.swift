import Foundation
import NaturalLanguage

extension String {
  /// The text as it should be read aloud: units in full, ranges in words, and temperatures in one
  /// scale only.
  func spoken(in language: String) -> String {
    // "350°F / 180°C" is for reading. The first one is what the user chose.
    var text = replacing(/(°[CF])[\s\u{A0}]*\/\s*[\d\s\u{A0}.,–-]+°[CF]/) { String($0.1) }
      .replacing(/[\u{A0}\u{202F}]/, with: " ")
    // "1-1/2 cups" is one and a half, not a range.
    text = text.replacing(/(^|[^\d\/⁄.,])(\d+)-(?=\d+[\/⁄]\d)/) { "\($0.1)\($0.2) " }
    // The voice leaves out the dash, which makes "720-960" one number.
    if let to = ["en": "to", "fr": "à"][language] {
      text = text.replacing(/([\d½⅓⅔¼¾⅛])\s?[-‐‑‒–—−]\s?(?=[\d½⅓⅔¼¾⅛])/) { "\($0.1) \(to) " }
    }
    for (pattern, names) in Self.spokenUnits[language] ?? [] {
      let regex = try! NSRegularExpression(
        pattern: #"(?<=[\d½⅓⅔¼¾⅛])\s?(?:\#(pattern))(?!\p{L})(?:\.(?=\s\p{Ll}))?"#, options: .caseInsensitive)
      while let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
        let range = Range(match.range, in: text)
      {
        let isOne = text[..<range.lowerBound].contains(/(?:^|[^\d.,\/⁄½⅓⅔¼¾⅛])(?:1|[½⅓⅔¼¾⅛])$/)
        text.replaceSubrange(range, with: " " + (isOne ? names.one : names.other))
      }
    }
    return text
  }

  private static let spokenUnits: [String: [(String, (one: String, other: String))]] = [
    "en": [
      ("kg", ("kilogram", "kilograms")), ("mg", ("milligram", "milligrams")),
      ("g", ("gram", "grams")), ("ml", ("milliliter", "milliliters")),
      ("cl", ("centiliter", "centiliters")), ("l", ("liter", "liters")),
      (#"tbsps?"#, ("tablespoon", "tablespoons")), (#"tsps?"#, ("teaspoon", "teaspoons")),
      (#"fl\.? ?oz"#, ("fluid ounce", "fluid ounces")), (#"oz"#, ("ounce", "ounces")),
      (#"lbs?"#, ("pound", "pounds")), (#"mins?"#, ("minute", "minutes")),
      ("cup", ("cup", "cups")),
    ],
    "fr": [
      ("kg", ("kilogramme", "kilogrammes")), ("mg", ("milligramme", "milligrammes")),
      ("g", ("gramme", "grammes")), ("ml", ("millilitre", "millilitres")),
      ("cl", ("centilitre", "centilitres")), ("l", ("litre", "litres")),
      (#"c\.? ?à ?(?:s|soupe)"#, ("cuillère à soupe", "cuillères à soupe")),
      (#"c\.? ?à ?(?:c|café|t|thé)"#, ("cuillère à café", "cuillères à café")),
      (#"(?:min|mn)"#, ("minute", "minutes")),
    ],
  ]
}

extension RecipeDetails {
  /// The language the steps are written in, such as "fr", for the voice that reads them.
  var spokenLanguage: String {
    let text = instructions.map(\.text).joined(separator: "\n")
    return NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
      ?? Locale.current.language.languageCode?.identifier ?? "en"
  }

  /// The ingredients that best match what was asked about.
  func ingredients(matching food: String) -> [RecipeIngredient] {
    let asked = IngredientMatch.Request.words(in: food)
    func isSame(_ first: String, _ second: String) -> Bool {
      // "egg" and "eggs", whose plural is too short to be removed.
      first == second || first.dropLast(first.hasSuffix("s") ? 1 : 0) == second.dropLast(second.hasSuffix("s") ? 1 : 0)
    }
    let matches = ingredients.map { ingredient in
      let words = IngredientMatch.Request.words(in: ingredient.text.ingredientName)
      return (ingredient, count: asked.filter { word in words.contains { isSame($0, word) } }.count)
    }
    guard let best = matches.map(\.count).max(), best > 0 else { return [] }
    return matches.filter { $0.count == best }.map(\.0)
  }
}

extension RecipeIngredient {
  /// With the amount the app shows, without the one the recipe gives.
  func answer(scaledBy scale: Double, metric: Bool) -> String {
    if metric, let amount = text.metricAmount(scaledBy: scale) { return amount.text + amount.rest }
    return text.ingredientText(scaledBy: scale, metric: metric)
  }
}
