//
//  String+IngredientParsing.swift
//  Recipes
//
//  Created by Eliott on 21-12-2025.
//

import Foundation

/// An ingredient line whose leading quantity, such as "2", "1½" or "2-3", has been located.
struct ParsedIngredient {
  struct Amount {
    let value: Double
    let range: Range<String.Index>
  }

  let text: String
  /// Two for a range such as "2-3", and none when the line doesn't start with a quantity.
  let amounts: [Amount]
  let unit: String?
  /// The quantity with its unit, which the app highlights.
  let quantityUnitRange: Range<String.Index>?

  /// Replaces the numbers and leaves the rest of the line exactly as written.
  func scaled(by multiplier: Double) -> String {
    guard multiplier != 1, multiplier.isFinite, multiplier > 0 else { return text }
    var result = ""
    var position = text.startIndex
    for amount in amounts {
      result += text[position..<amount.range.lowerBound]
      result += format(amount.value * multiplier)
      position = amount.range.upperBound
    }
    return result + text[position...]
  }

  private func format(_ value: Double) -> String {
    let whole = value.rounded()
    if whole >= 1, abs(value - whole) < 0.02 { return String(format: "%.0f", whole) }

    let isMetric = unit.map { Self.metricUnits.contains($0.lowercased()) } ?? false
    if !isMetric {
      let integer = value.rounded(.down)
      let symbol = Quantity.fractions
        .filter { Quantity.displayedFractions.contains($0.key) }
        .first { abs(value - integer - $0.value) < 0.02 }?.key
      if let symbol { return integer > 0 ? "\(Int(integer)) \(symbol)" : String(symbol) }
    }

    var number = String(format: value >= 10 ? "%.1f" : value >= 0.01 ? "%.2f" : "%.4f", value)
    while number.hasSuffix("0") { number.removeLast() }
    if number.hasSuffix(".") { number.removeLast() }
    return usesDecimalComma ? number.replacing(".", with: ",") : number
  }

  private var usesDecimalComma: Bool {
    amounts.contains { text[$0.range].contains(",") && $0.value < 1000 }
  }

  private static let metricUnits: Set = [
    "mg", "g", "gram", "grams", "gramme", "grammes",
    "kg", "kilogram", "kilograms", "kilogramme", "kilogrammes",
    "ml", "cl", "dl", "l", "liter", "liters", "litre", "litres",
  ]
}

extension String {
  func parseIngredient() -> ParsedIngredient {
    let unparsed = ParsedIngredient(text: self, amounts: [], unit: nil, quantityUnitRange: nil)
    guard let match = IngredientPattern.line.firstMatch(in: self, range: NSRange(startIndex..., in: self)),
      let firstRange = Range(match.range(withName: "first"), in: self)
    else { return unparsed }

    let secondRange = Range(match.range(withName: "second"), in: self)
    let unitRange = Range(match.range(withName: "unit"), in: self)
    let unit = unitRange.map { String(self[$0]) }
    guard let first = Quantity.value(of: self[firstRange], unit: unit) else { return unparsed }

    var amounts = [ParsedIngredient.Amount(value: first, range: firstRange)]
    if let secondRange, let second = Quantity.value(of: self[secondRange], unit: unit) {
      if second > first {
        amounts.append(.init(value: second, range: secondRange))
      } else if second < 1 {
        // "1-1/2 cups" means one and a half.
        amounts = [
          .init(value: first + second, range: firstRange.lowerBound..<secondRange.upperBound)
        ]
      }
    }
    let end = unitRange?.upperBound ?? secondRange?.upperBound ?? firstRange.upperBound
    return ParsedIngredient(
      text: self, amounts: amounts, unit: unit, quantityUnitRange: firstRange.lowerBound..<end)
  }
}

enum IngredientPattern {
  static let units = [
    "ml", "cl", "dl", "l", "lit(?:er|re)s?", "sticks?",
    "tsps?", "teaspoons?", "tbsps?", "tablespoons?", "cups?", "tasses?",
    #"fl\.?\s?oz"#, #"fluid\s?ounces?"#, "pints?", "quarts?", "gallons?",
    #"c\.?\s?à\s?(?:thé|soupe|café|s|c|t)\.?"#, #"cuill[èe]res?\s?à\s?(?:thé|soupe|café)"#,
    "mg", "kg", "kilogram(?:me)?s?", "g", "gram(?:me)?s?",
    "oz", "ounces?", "onces?", "lbs?", "pounds?", "livres?",
  ].joined(separator: "|")

  /// For amounts inside a text, where a number alone could be anything.
  static let amountWithUnit =
    #"\#(Quantity.pattern)(?:\s*(?:[-–—]|\b(?:to|or|à|ou)\b)\s*\#(Quantity.pattern))?"#
    + #"\s?(?:\#(units))(?!\p{L})"#

  static let line = try! NSRegularExpression(
    pattern: #"^\s*(?<first>\#(Quantity.pattern))"#
      // "10-inch tortilla" and "2% milk" don't start with an amount.
      + #"(?!\d|-\p{L}|\s?%)"#
      + #"(?:\s*(?:[-–—]|\b(?:to|or|à|ou)\b)\s*(?<second>\#(Quantity.pattern)))?"#
      + #"(?:\s?(?<unit>\#(units))(?!\p{L}))?"#,
    options: .caseInsensitive)
}

/// Numbers as people write them in recipes: "2", "1.5", "1,5", "1/2", "1 1/2", "½", "1½", "1,000".
enum Quantity {
  static let fractions: [Character: Double] = [
    "½": 1 / 2, "⅓": 1 / 3, "⅔": 2 / 3, "¼": 1 / 4, "¾": 3 / 4,
    "⅕": 1 / 5, "⅖": 2 / 5, "⅗": 3 / 5, "⅘": 4 / 5, "⅙": 1 / 6, "⅚": 5 / 6,
    "⅛": 1 / 8, "⅜": 3 / 8, "⅝": 5 / 8, "⅞": 7 / 8,
  ]
  /// The ones found on measuring cups and spoons.
  static let displayedFractions: Set<Character> = [
    "½", "⅓", "⅔", "¼", "¾", "⅙", "⅚", "⅛", "⅜", "⅝", "⅞",
  ]

  private static let symbols = "[" + String(fractions.keys) + "]"
  static let pattern =
    #"(?:\d+\s+\d+\s*[/⁄]\s*\d+|\d+\s*[/⁄]\s*\d+|\d+\s*\#(symbols)|\#(symbols)"#
    + #"|\d{1,3}(?:,\d{3})+(?!\d)|\d{1,3}(?:[\u00A0\u202F]\d{3}|\s000)+(?!\d)|\d+[.,]\d+|\d+)"#

  /// A number typed on the keypad, which has the region's decimal separator: "1,500" isn't 1500.
  static func typed(_ text: String) -> Double? {
    Double(text.replacing(Locale.current.decimalSeparator ?? ".", with: ".")) ?? value(of: text)
  }

  static func value(of text: some StringProtocol, unit: String? = nil) -> Double? {
    if let symbol = text.last, let fraction = fractions[symbol] {
      let whole = text.dropLast().trimmingCharacters(in: .whitespaces)
      return whole.isEmpty ? fraction : Double(whole).map { $0 + fraction }
    }

    if let slash = text.firstIndex(where: { $0 == "/" || $0 == "⁄" }) {
      let before = text[..<slash].split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
      let denominator = Double(
        text[text.index(after: slash)...].trimmingCharacters(in: .whitespaces))
      guard let numerator = before.last, let denominator, denominator != 0 else { return nil }
      return (before.count > 1 ? before[0] : 0) + numerator / denominator
    }

    let digits = String(text.filter { !$0.isWhitespace })
    // A comma followed by three digits separates thousands ("1,000 g"), except where that would
    // be absurd: "0,125 l" and "1,250 kg" are decimals.
    let parts = digits.split(separator: ",")
    let isLargeUnit = unit?.lowercased().firstMatch(of: #/^(?:kg|kilo.*|l|lit.*)$/#) != nil
    if parts.count > 1, parts[0] != "0", !isLargeUnit, parts.dropFirst().allSatisfy({ $0.count == 3 }) {
      return Double(parts.joined())
    }
    return Double(digits.replacing(",", with: "."))
  }
}
