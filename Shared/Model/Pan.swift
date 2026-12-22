import Foundation

/// A cake tin or a baking dish, to compare how much two of them hold.
struct Pan: Equatable, Sendable {
  enum Shape: String, CaseIterable, Sendable {
    case round, square, rectangle
  }

  enum LengthUnit: String, CaseIterable, Sendable {
    case centimeters = "cm"
    case inches = "in"

    var inCentimeters: Double { self == .inches ? 2.54 : 1 }

    static func preferred(for system: Locale.MeasurementSystem) -> Self {
      system == .us ? .inches : .centimeters
    }
  }

  var shape: Shape
  /// The diameter of a round pan.
  var width: Double
  /// Only for rectangles.
  var length: Double = 0
  var unit: LengthUnit

  /// In square centimeters, or nil without usable measurements.
  var area: Double? {
    let width = width * unit.inCentimeters
    let length = length * unit.inCentimeters
    let area: Double =
      switch shape {
      case .round: .pi * width * width / 4
      case .square: width * width
      case .rectangle: width * length
      }
    return area.isFinite && area > 0 ? area : nil
  }

  /// What to multiply the recipe by to fill the other pan as high as this one.
  func scale(to other: Pan) -> Double? {
    guard let area, let otherArea = other.area else { return nil }
    let scale = otherArea / area
    return (0.05...20).contains(scale) ? scale : nil
  }

  /// The same pan in the other unit, to the nearest size sold.
  func converted(to unit: LengthUnit) -> Pan {
    guard unit != self.unit else { return self }
    let factor = self.unit.inCentimeters / unit.inCentimeters
    var pan = self
    pan.unit = unit
    pan.width = (width * factor).rounded()
    pan.length = (length * factor).rounded()
    return pan
  }

  /// "20 cm", or "23 × 33 cm".
  var sizeText: String {
    func format(_ value: Double) -> String {
      value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
    }
    let size = shape == .rectangle ? "\(format(width)) × \(format(length))" : format(width)
    return "\(size)\u{A0}\(unit.rawValue)"
  }
}

// MARK: - Finding the recipe's pan

extension Pan {
  /// The first pan a text gives the size of, such as "a 9x13-inch baking dish" or "un moule de
  /// 24 cm". Frying pans and pots don't count, since what's in them doesn't have to fill them.
  init?(in text: String) {
    for match in Self.size.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      func group(_ name: String) -> String? {
        Range(match.range(withName: name), in: text).map { String(text[$0]) }
      }
      guard let range = Range(match.range, in: text),
        let first = group("first").flatMap({ Quantity.value(of: $0) }),
        let unitText = (group("unit") ?? group("earlyUnit"))?.lowercased()
      else { continue }

      // The words around it, up to the punctuation.
      let before = text[..<range.lowerBound].split(omittingEmptySubsequences: false) { ".;:!?(".contains($0) }.last ?? ""
      let after = text[range.upperBound...].split(omittingEmptySubsequences: false) { ".,;:!?(".contains($0) }.first ?? ""
      let nearby =
        (before.split(separator: " ").suffix(5) + ["|"] + after.split(separator: " ").prefix(6))
        .joined(separator: " ").folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
      guard nearby.contains(Self.pan), !nearby.contains(Self.otherCookware) else { continue }

      let unit: LengthUnit = unitText.hasPrefix("c") ? .centimeters : .inches
      if let second = group("second").flatMap({ Quantity.value(of: $0) }) {
        self = Pan(
          shape: first == second ? .square : .rectangle, width: min(first, second),
          length: first == second ? 0 : max(first, second), unit: unit)
      } else if nearby.contains(Self.square) {
        self = Pan(shape: .square, width: first, unit: unit)
      } else if nearby.contains(Self.long) {
        // Only one side of it is known.
        continue
      } else {
        self = Pan(shape: .round, width: first, unit: unit)
      }
      let sides = [width * unit.inCentimeters, length * unit.inCentimeters]
      guard (8...60).contains(sides[0]), sides[1] <= 80 else { continue }
      return
    }
    return nil
  }

  private static var pan: Regex<Substring> {
    /\b(?:pans?|tins?|dish(?:es)?|moulds?|molds?|springform|moules?|plats?|cercles?|tourtiere|cocotte)\b/
  }
  /// Pans that are only filled by what's cooked in them when it's baked, so they say too little.
  private static var otherCookware: Regex<Substring> {
    /\b(?:frying|saute|sauce|saucepan|stock|poele|muffin|cupcake|sheet|plaque|ramekins?|ramequins?|parchment|loaf|cake a)\b/
  }
  private static var square: Regex<Substring> { /\b(?:square|carree?)\b/ }
  private static var long: Regex<Substring> { /\b(?:rectangular|rectangulaire|oval|ovale)\b/ }

  private static let size: NSRegularExpression = {
    let number = #"\d{1,2}(?:[.,]\d|\s?[½¼¾]|\s\d/\d)?"#
    let unit = #"(?:cm|centim[eè]tres?|centimeters?|inch(?:es)?|in\.|in(?=-|\s(?!(?:the|an?|your|each|one)\b))|pouces?|po\b|["”″])"#
    return try! NSRegularExpression(
      pattern: #"(?<![\p{L}\p{N}.,/])(?<first>\#(number))"#
        + #"(?:[\s-]?(?<earlyUnit>\#(unit))?\s?(?:x|×|by|sur)\s?(?<second>\#(number)))?"#
        + #"[\s-]?(?<unit>\#(unit))"#,
      options: .caseInsensitive)
  }()
}

extension RecipeDetails {
  /// The pan the recipe was written for, when it says so.
  var pan: Pan? {
    // Step by step, and then the rest, where it's sometimes noted.
    (instructions.map(\.text) + ingredients.map(\.text)
      + [recipe.yield, recipe.summary, recipe.notes, recipe.name].compactMap(\.self))
      .lazy.compactMap { Pan(in: $0) }.first
  }
}
