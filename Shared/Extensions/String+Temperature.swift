//
//  String+Temperature.swift
//  Recipes
//

import Foundation

enum TemperatureScale {
  case celsius, fahrenheit

  /// The setting that puts Fahrenheit before Celsius. Until it's changed, it follows the region.
  static let fahrenheitFirstKey = "showsFahrenheitFirst"
  static var isFahrenheitFirstByDefault: Bool { Locale.current.measurementSystem == .us }

  var symbol: String { self == .celsius ? "°C" : "°F" }
  var other: Self { self == .celsius ? .fahrenheit : .celsius }

  /// Converts to the other scale. Oven temperatures become ones found in recipes and on ovens:
  /// 180°C is 350°F, not 356°F. Others, such as the inside of a roast or a syrup, stay precise.
  func converted(_ value: Double) -> Int {
    let isOven = value.truncatingRemainder(dividingBy: 5) == 0
    switch self {
    case .celsius:
      let exact = value * 9 / 5 + 32
      guard isOven, value >= 120 else { return Int(exact.rounded()) }
      let common = (exact / 25).rounded() * 25
      return Int(abs(common - exact) <= 8 ? common : (exact / 5).rounded() * 5)
    case .fahrenheit:
      let exact = (value - 32) * 5 / 9
      return Int(isOven && value >= 250 ? (exact / 10).rounded() * 10 : exact.rounded())
    }
  }
}

extension String {
  /// Writes every temperature in both scales, such as "350°F / 180°C". When the text already has
  /// both, its own numbers are kept.
  func showingBothTemperatures(fahrenheitFirst: Bool) -> String {
    let first: TemperatureScale = fahrenheitFirst ? .fahrenheit : .celsius
    var result = ""
    var position = startIndex
    var temperatures = Temperature.all(in: self)[...]

    while let temperature = temperatures.popFirst() {
      var end = temperature.range.upperBound
      var texts = [
        temperature.scale: temperature.text,
        temperature.scale.other: temperature.convertedText,
      ]
      if let next = temperatures.first,
        let pairEnd = temperature.endOfPair(with: next, in: self)
      {
        texts[next.scale] = next.text
        end = pairEnd
        temperatures.removeFirst()
      }
      result += self[position..<temperature.range.lowerBound]
      // Only breaks after the slash.
      result += "\(texts[first]!)\u{A0}/ \(texts[first.other]!)"
      position = end
    }
    return result + self[position...]
  }
}

/// A temperature written in a text, or a range such as "350-375°F".
private struct Temperature {
  let range: Range<String.Index>
  let scale: TemperatureScale
  /// As written, two for a range.
  let numbers: [String]
  /// What separates the two numbers of a range.
  let connector: String
  /// French puts a space before the symbol.
  let isSpaced: Bool

  private var values: [Double] { numbers.compactMap(Self.value) }

  var text: String { text(numbers, scale) }

  var convertedText: String {
    var converted = values.map { String(scale.converted($0)) }
    if converted.count == 2, converted[0] == converted[1] { converted.removeLast() }
    return text(converted, scale.other)
  }

  private func text(_ numbers: [String], _ scale: TemperatureScale) -> String {
    numbers.joined(separator: connector) + (isSpaced ? "\u{A0}" : "") + scale.symbol
  }

  /// Where the pair ends if the next temperature is this one in the other scale, as in
  /// "350°F (180°C)" or "180°C/350°F".
  func endOfPair(with next: Temperature, in text: String) -> String.Index? {
    guard next.scale != scale, next.values.count == values.count,
      // Recipes round differently, so 350°F may come with 170°C or 180°C.
      zip(values, next.values).allSatisfy({ abs(Double(scale.converted($0)) - $1) <= 20 })
    else { return nil }

    let between = text[range.upperBound..<next.range.lowerBound]
      .trimmingCharacters(in: .whitespaces).lowercased()
    if between == "(" || between == "[" {
      let end = next.range.upperBound
      // "350°F (180°C, fan)" has more to say in its parentheses, so it stays as two.
      guard end < text.endIndex, text[end] == ")" || text[end] == "]" else { return nil }
      return text.index(after: end)
    }
    return ["/", "|", "-", "–", "or", "ou", "="].contains(between) ? next.range.upperBound : nil
  }

  static func all(in text: String) -> [Temperature] {
    pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
      func group(_ name: String) -> Range<String.Index>? {
        Range(match.range(withName: name), in: text)
      }
      guard var range = Range(match.range, in: text), let last = group("last"),
        let value = value(String(text[last]))
      else { return nil }

      let scale: TemperatureScale
      if let letter = group("letter") ?? group("bareLetter") {
        scale = "cC℃".contains(text[letter].first!) ? .celsius : .fahrenheit
      } else if (275...550).contains(value), value != 360 {
        // "350 degrees" is too hot to be Celsius, and 360 is a full turn.
        scale = .fahrenheit
      } else if (100..<275).contains(value), text.contains(frenchOven) {
        scale = .celsius
      } else {
        return nil
      }

      var numbers = [String(text[last])]
      var connector = ""
      if let first = group("first"), let firstValue = Self.value(String(text[first])) {
        // In "1 h 30 à 180°C", the 30 belongs to the time.
        if firstValue < value, firstValue * 2 >= value || value <= 50 {
          numbers.insert(String(text[first]), at: 0)
          connector = String(text[first.upperBound..<last.lowerBound])
        } else {
          range = last.lowerBound..<range.upperBound
        }
      }

      // "Lower the oven by 25°F" is a difference, which converts differently.
      if value <= 50, text[..<range.lowerBound].contains(difference) { return nil }

      let unitStart = text[last.upperBound...]
      return Temperature(
        range: range, scale: scale, numbers: numbers, connector: connector,
        isSpaced: unitStart.first?.isWhitespace == true
          && unitStart.drop(while: \.isWhitespace).first.map { "°º˚℃℉".contains($0) } == true)
    }
  }

  private static func value(_ number: String) -> Double? {
    Double(number.replacing(",", with: ".").replacing("−", with: "-"))
  }

  private static var frenchOven: Regex<Substring> { /(?i)\b(?:four|enfourne[rz]?|pr[ée]chauffe[rz]?)\b/ }
  private static var difference: Regex<Substring> { /(?i)\b(?:by|de)\s+$/ }

  private static let pattern: NSRegularExpression = {
    let number = #"\d{1,3}(?:[.,]\d)?"#
    let degrees = #"(?:[°º˚]|[\s-]?(?:degrees?|degr[ée]s?|deg\.?)(?!\p{L}))"#
    let letter = #"(?<letter>celsius|centigrades?|fahrenheit|[cf])(?!\p{L})"#
    return try! NSRegularExpression(
      pattern: #"(?<![\p{L}\p{N}]|\d[.,/⁄])"#
        + #"(?:(?<first>\#(number))(?:\s?[°º˚])?(?=\s*(?:[-–—]|to\b|and\b|or\b|à\b|et\b|ou\b))"#
        + #"\s*(?:[-–—]|to|and|or|à|et|ou)\s*)?"#
        + #"(?<last>(?<![\d°º˚]\s?)[-−]?\#(number))"#
        + #"(?:\s?\#(degrees)\s?(?:\#(letter))?|\s?(?<bareLetter>(?-i:(?<=\d{3}\s?)[CF](?!\p{L}))|[℃℉]))"#,
      options: .caseInsensitive)
  }()
}
