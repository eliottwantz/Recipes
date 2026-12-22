//
//  String+MetricAmounts.swift
//  Recipes
//

import Foundation

/// The setting that shows amounts in grams and milliliters.
enum MetricAmounts {
  static let key = "showsMetricAmounts"
  static let isOnByDefault = true
}

/// An amount in cups, spoons, ounces or pounds, and what it is on a scale or in a measuring jug.
struct MetricAmount {
  /// "120 g"
  let text: String
  /// "1 cup", for whoever wants to check or has no scale.
  let original: String
  /// Everything after the amount, usually with a space first.
  let rest: String
  /// In grams or milliliters before rounding, two for a range.
  let values: [Double]
  let isLiquid: Bool
}

extension String {
  /// Converts the amount an ingredient starts with. Returns `nil` when it's only given in metric,
  /// isn't a weight or a volume, or is a volume of something that can't be weighed dependably.
  func metricAmount(scaledBy scale: Double = 1) -> MetricAmount? {
    let first = parseIngredient()
    guard let firstEnd = first.quantityUnitRange?.upperBound,
      let firstUnit = first.unit.flatMap(KitchenUnit.init)
    else { return nil }
    if firstUnit.isMetric {
      return first.metricAmount(in: firstUnit, before: String(self[firstEnd...]), scaledBy: scale)
    }

    var parts = [(amount: first, unit: firstUnit)]
    var rest = String(self[firstEnd...])

    // "1 cup plus 2 tablespoons flour" and "1 lb 4 oz beef" are one amount.
    while first.amounts.count == 1 {
      let next = rest.replacing(/^\s*(?:plus|and|et|\+|&)\s+/.ignoresCase(), with: "")
      let amount = next.parseIngredient()
      guard amount.amounts.count == 1, let end = amount.quantityUnitRange?.upperBound,
        let unit = amount.unit.flatMap(KitchenUnit.init), !unit.isMetric
      else { break }
      parts.append((amount, unit))
      rest = String(next[end...])
    }

    let original = parts.map { part in
      String(part.amount.text[part.amount.quantityUnitRange!]).trimmingCharacters(in: .whitespaces)
        .parseIngredient().scaled(by: scale)
    }.joined(separator: " + ")

    let food = FoodMeasure(foodAfterAmount: rest)
    var totals: [Double]? = [Double](repeating: 0, count: first.amounts.count)
    var isLiquid: Bool?
    for part in parts {
      guard let measured = part.unit.measured(food), isLiquid == nil || isLiquid == measured.isLiquid
      else {
        totals = nil
        break
      }
      isLiquid = measured.isLiquid
      for index in first.amounts.indices {
        totals?[index] += part.amount.amounts[index].value * measured.size * scale
      }
    }

    // "1 cup (125 g) flour": the author weighed it, which beats any table.
    if let stated = OtherAmounts(in: rest),
      let (amount, unit) = stated.amounts.first(where: { $0.unit.isMetric })
    {
      let values = amount.amounts.map { $0.value * unit.size * scale }
      if stated.isAdjacent || totals == nil
        || (isLiquid == unit.isVolume && values[0].isClose(to: totals![0]))
      {
        let text = Self.format(
          values, connector: amount.connector, isLiquid: unit.isVolume, isExact: true)
        return MetricAmount(
          text: text, original: original, rest: stated.rest, values: values,
          isLiquid: unit.isVolume)
      }
    }

    guard let totals else { return nil }
    let text = Self.format(
      totals, connector: first.connector, isLiquid: isLiquid == true,
      isExact: parts.allSatisfy { !$0.unit.isVolume } && isLiquid == false)
    return MetricAmount(
      text: text, original: original, rest: rest, values: totals, isLiquid: isLiquid == true)
  }

  /// Converts the amounts anywhere in a text, such as a step.
  func showingMetricAmounts() -> String {
    var result = ""
    var rest = self
    while let match = Self.amountInText.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)),
      let range = Range(match.range, in: rest)
    {
      result += rest[..<range.lowerBound]
      if let metric = String(rest[range.lowerBound...]).metricAmount() {
        result += metric.text
        rest = metric.rest
      } else {
        result += rest[range]
        rest = String(rest[range.upperBound...])
      }
    }
    return result + rest
  }

  /// An ingredient as the app shows it, such as "120 g flour (1 cup)".
  func ingredientText(scaledBy scale: Double, metric: Bool) -> String {
    if metric, let amount = metricAmount(scaledBy: scale) {
      return "\(amount.text)\(amount.rest) (\(amount.original))"
    }
    let scaled = scaledIngredient(by: scale).map { $0.amount + $0.rest } ?? self
    // For "1 (14 oz) can tomatoes".
    return metric ? scaled.showingMetricAmounts() : scaled
  }

  /// Multiplies the amount an ingredient starts with, wherever it's written: all of "1 cup plus
  /// 2 tbsp flour", and both of "340 g (12 oz) mushrooms". The size of a can stays the same.
  func scaledIngredient(by scale: Double) -> (amount: String, rest: String)? {
    let first = parseIngredient()
    guard let end = first.quantityUnitRange?.upperBound else { return nil }
    var amount = String(self[..<end]).parseIngredient().scaled(by: scale)
    var rest = String(self[end...])
    guard let unit = first.unit.flatMap(KitchenUnit.init) else { return (amount, rest) }

    while first.amounts.count == 1,
      let separator = rest.prefixMatch(of: /\s*(?:(?:plus|and|et|\+|&)\s+)?/.ignoresCase())
    {
      let next = String(rest[separator.range.upperBound...])
      let part = next.parseIngredient()
      guard part.amounts.count == 1, let end = part.quantityUnitRange?.upperBound,
        part.unit.flatMap(KitchenUnit.init) != nil
      else { break }
      amount += rest[separator.range] + String(next[..<end]).parseIngredient().scaled(by: scale)
      rest = String(next[end...])
    }
    if let others = OtherAmounts(in: rest), others.isSame(as: first, in: unit) {
      rest = others.scaled(by: scale)
    }
    return (amount, rest)
  }

  /// Multiplies what's in parentheses after an ingredient's name in a step: "30 g", "8 oz / 227 g",
  /// "4" or "2 cloves".
  func scaledInParentheses(by scale: Double) -> String? {
    let text = "(\(self))"
    if let others = OtherAmounts(in: text) {
      return String(others.scaled(by: scale).dropFirst().dropLast())
    }
    guard detectTimes().isEmpty, wholeMatch(of: /[^\p{L}]+(?:\s\p{L}+)?/) != nil else { return nil }
    let count = parseIngredient()
    return count.amounts.isEmpty ? nil : count.scaled(by: scale)
  }

  /// The amounts in a step that a food follows, such as "1 cup" in "Add 1 cup water".
  func amountsOfKnownFoods() -> [Range<String.Index>] {
    Self.amountInText.matches(in: self, range: NSRange(startIndex..., in: self)).compactMap {
      guard let range = Range($0.range, in: self),
        FoodMeasure(foodAfterAmount: String(self[range.upperBound...])) != nil
      else { return nil }
      return range
    }
  }

  /// A step or note with its amounts and temperatures as chosen in the settings.
  func shownInRecipe(fahrenheitFirst: Bool, metric: Bool) -> String {
    (metric ? showingMetricAmounts() : self)
      .showingBothTemperatures(fahrenheitFirst: fahrenheitFirst)
  }

  /// Where a step says how much of something to use: "120 g", or "(4)" and "(2 cloves)" after an
  /// ingredient's name.
  func amountRanges() -> [Range<String.Index>] {
    let times = detectTimes().map(\.range)
    let whole = NSRange(startIndex..., in: self)
    let measured = Self.amountInText.matches(in: self, range: whole).map(\.range)
    let counted = Self.countInParentheses.matches(in: self, range: whole)
      .map { $0.range(withName: "count") }
    return Set((measured + counted).compactMap { Range($0, in: self) })
      .filter { range in !times.contains { $0.overlaps(range) } }
      .sorted { $0.lowerBound < $1.lowerBound }
  }

  private static let countInParentheses = try! NSRegularExpression(
    pattern: #"(?<=\p{L}\s)\((?<count>\#(Quantity.pattern)(?:\s\p{L}+)?)\)"#)

  private static let amountInText = try! NSRegularExpression(
    pattern: #"(?<![\p{L}\p{N}]|[.,/⁄½⅓⅔¼¾-])"# + IngredientPattern.amountWithUnit,
    options: .caseInsensitive)

  /// Rounds to what a kitchen scale or a jug can show. Volumes turned into weights are estimates,
  /// so they're rounded more.
  fileprivate static func format(
    _ values: [Double], connector: String, isLiquid: Bool, isExact: Bool
  ) -> String {
    let largest = values.max() ?? 0
    let (unit, size): (String, Double) =
      largest >= 999.5 ? (isLiquid ? "L" : "kg", 1000)
      : !isLiquid && largest < 0.95 ? ("mg", 0.001) : (isLiquid ? "ml" : "g", 1)
    let numbers = values.map { value in
      let step: Double =
        switch unit {
        case "kg", "L": 10
        case "mg": 0.05
        default: value < 10 ? 0.5 : value < 100 || isExact ? 1 : 5
        }
      let rounded = Swift.max(step, (value / step).rounded() * step) / size
      return rounded.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }
    let isSingle = Set(numbers).count == 1
    return (isSingle ? numbers[0] : numbers.joined(separator: connector)) + "\u{A0}" + unit
  }
}

/// The same amount in other units, which some recipes add: "340 g (12 oz) mushrooms",
/// "340 g mushrooms (12 oz)" or "340 g / 12 oz mushrooms".
private struct OtherAmounts {
  private let text: String
  let amounts: [(amount: ParsedIngredient, unit: KitchenUnit)]
  /// The text without them.
  let rest: String
  /// Whether they directly follow the first amount. Further on, they could be about something else.
  let isAdjacent: Bool

  /// The text with them multiplied.
  func scaled(by scale: Double) -> String {
    var result = ""
    var remaining = text[...]
    for (amount, _) in amounts {
      guard let range = remaining.range(of: amount.text) else { continue }
      result += remaining[..<range.lowerBound] + amount.scaled(by: scale)
      remaining = remaining[range.upperBound...]
    }
    return result + remaining
  }

  /// Whether they repeat the first amount, rather than being about something else further on.
  func isSame(as first: ParsedIngredient, in unit: KitchenUnit) -> Bool {
    let food = FoodMeasure(foodAfterAmount: rest)
    guard !isAdjacent, let measured = unit.measured(food), let (other, otherUnit) = amounts.first,
      let otherMeasured = otherUnit.measured(food)
    else { return true }
    return measured.isLiquid == otherMeasured.isLiquid
      && (first.amounts[0].value * measured.size)
        .isClose(to: other.amounts[0].value * otherMeasured.size)
  }

  init?(in text: String) {
    self.text = text
    if let match = text.prefixMatch(
      of: /([^()\d.,;:]{0,40})\((?:about|approx\.?|approximately|environ|~|≈)?\s*([^()]*)\)/.ignoresCase())
    {
      // "8 oz / 227 g", but not the slash of "1/2 cup".
      let pieces = match.2.replacing(/(\p{L}\.?)\s*(?:[\/;,]|\bor\b|\bou\b)\s*(?=[\d½⅓⅔¼¾⅛])/) { "\($0.1)|" }
        .split(separator: "|")
      amounts = pieces.compactMap { piece in
        let amount = piece.trimmingCharacters(in: .whitespaces).parseIngredient()
        guard amount.quantityUnitRange?.upperBound == amount.text.endIndex,
          let unit = amount.unit.flatMap(KitchenUnit.init)
        else { return nil }
        return (amount, unit)
      }
      guard !amounts.isEmpty, amounts.count == pieces.count else { return nil }
      let before = String(match.1).replacing(/\s+$/, with: "")
      isAdjacent = before.isEmpty
      rest = before + text[match.range.upperBound...]
    } else if let slash = text.prefixMatch(of: /\s*\/\s*/) {
      let amount = String(text[slash.range.upperBound...]).parseIngredient()
      guard let end = amount.quantityUnitRange?.upperBound,
        let unit = amount.unit.flatMap(KitchenUnit.init)
      else { return nil }
      amounts = [(String(amount.text[..<end]).parseIngredient(), unit)]
      isAdjacent = true
      rest = String(amount.text[end...])
    } else {
      return nil
    }
  }
}

extension Double {
  /// Whether both could be the same amount, given how much a cup of something varies.
  fileprivate func isClose(to other: Double) -> Bool { (0.6...1.6).contains(self / other) }
}

/// An ingredient's amount in units it can be compared in, to work out how much of the recipe an
/// available amount makes.
struct ScalableAmount: Equatable {
  struct Unit: Hashable {
    /// Empty for things that are counted, such as eggs.
    let name: String
    /// In grams or milliliters, or 1 for the recipe's own unit when it can't be converted.
    let size: Double
  }

  /// In the same measure as the units' sizes. The middle of a range.
  let value: Double
  let units: [Unit]
  /// The one the app shows the ingredient in.
  let shownUnit: Unit

  /// - Returns: What to multiply the recipe by to use exactly this much of the ingredient.
  func scale(toUse amount: Double, _ unit: Unit) -> Double? {
    let scale = amount * unit.size / value
    return scale.isFinite && (0.01...100).contains(scale) ? scale : nil
  }

  init?(_ ingredient: String, metric: Bool) {
    func middle(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }
    let parsed = ingredient.parseIngredient()
    guard !parsed.amounts.isEmpty else { return nil }
    let written = middle(parsed.amounts.map(\.value))
    guard written > 0 else { return nil }

    let isVolume: Bool
    if let amount = ingredient.metricAmount() {
      (value, isVolume) = (middle(amount.values), amount.isLiquid)
    } else if let unit = parsed.unit.flatMap(KitchenUnit.init), unit.isMetric {
      (value, isVolume) = (written * unit.size, unit.isVolume)
    } else {
      value = written
      shownUnit = Unit(name: parsed.unit ?? "", size: 1)
      units = [shownUnit]
      return
    }

    let metricUnits =
      isVolume
      ? [Unit(name: "ml", size: 1), Unit(name: "L", size: 1000)]
      : [Unit(name: "g", size: 1), Unit(name: "kg", size: 1000)]
    let otherUnits =
      isVolume
      ? [Unit(name: "fl oz", size: 29.57)]
      : [Unit(name: "oz", size: 28.35), Unit(name: "lb", size: 453.6)]
    let shownMetricUnit = metricUnits[value >= 999.5 ? 1 : 0]

    if let unit = parsed.unit, KitchenUnit(unit)?.isMetric == false {
      // For "1 cup plus 2 tbsp", a cup is still a cup.
      let own = Unit(name: unit, size: ingredient.sizeOfFirstUnit ?? value / written)
      shownUnit = metric ? shownMetricUnit : own
      units = metricUnits + otherUnits.filter { $0.name != unit.lowercased() } + [own]
    } else {
      shownUnit = shownMetricUnit
      units = metricUnits + otherUnits
    }
  }
}

extension String {
  /// How much one of the first unit is, when several make up the amount.
  fileprivate var sizeOfFirstUnit: Double? {
    guard let amount = metricAmount(), amount.original.contains(" + ") else { return nil }
    let first = parseIngredient()
    guard let range = first.quantityUnitRange, first.amounts.count == 1,
      let alone = (self[range] + amount.rest).metricAmount()
    else { return nil }
    return alone.values[0] / first.amounts[0].value
  }
}

extension ParsedIngredient {
  /// This metric amount, when the recipe also gives it in other units. Those are kept as written
  /// rather than converted, which would show the same amount twice.
  fileprivate func metricAmount(
    in unit: KitchenUnit, before rest: String, scaledBy scale: Double
  ) -> MetricAmount? {
    guard let others = OtherAmounts(in: rest), others.isSame(as: self, in: unit) else { return nil }
    let originals = others.amounts.filter { !$0.unit.isMetric }
    guard !originals.isEmpty else { return nil }
    let values = amounts.map { $0.value * unit.size * scale }
    return MetricAmount(
      text: String.format(values, connector: connector, isLiquid: unit.isVolume, isExact: true),
      original: originals.map { $0.amount.scaled(by: scale) }.joined(separator: " / "),
      rest: others.rest, values: values, isLiquid: unit.isVolume)
  }

  /// What separates the two numbers of a range.
  fileprivate var connector: String {
    amounts.count == 2 ? String(text[amounts[0].range.upperBound..<amounts[1].range.lowerBound]) : ""
  }
}

/// A unit found in recipes, in grams or milliliters.
private struct KitchenUnit {
  let size: Double
  let isVolume: Bool
  var isMetric = false
  private var isOunce = false
  private var isFluid = false
  private var isStick = false

  init?(_ text: String) {
    let name = text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
      .filter(\.isLetter)
    func starts(_ prefixes: String...) -> Bool { prefixes.contains(where: name.hasPrefix) }

    switch name {
    case "mg": (size, isVolume, isMetric) = (0.001, false, true)
    case _ where name == "g" || starts("gram"): (size, isVolume, isMetric) = (1, false, true)
    case _ where name == "kg" || starts("kilo"): (size, isVolume, isMetric) = (1000, false, true)
    case "ml": (size, isVolume, isMetric) = (1, true, true)
    case "cl": (size, isVolume, isMetric) = (10, true, true)
    case "dl": (size, isVolume, isMetric) = (100, true, true)
    case _ where name == "l" || starts("lit"): (size, isVolume, isMetric) = (1000, true, true)
    case _ where starts("oz", "ounce", "once"): (size, isVolume, isOunce) = (28.35, false, true)
    case _ where starts("lb", "pound"): (size, isVolume) = (453.6, false)
    // 500 g at a French market, but the imperial pound in Canada.
    case _ where starts("livre"):
      (size, isVolume) = (Locale.current.region == .canada ? 453.6 : 500, false)
    case _ where starts("stick"): (size, isVolume, isStick) = (113.4, false, true)
    case _ where starts("fl"): (size, isVolume, isFluid) = (29.57, true, true)
    case _ where starts("cup"): (size, isVolume) = (240, true)
    case _ where starts("tasse"): (size, isVolume) = (250, true)
    case _ where starts("tbsp", "tablespoon"): (size, isVolume) = (15, true)
    case _ where starts("tsp", "teaspoon"): (size, isVolume) = (5, true)
    case _ where starts("pint"): (size, isVolume) = (473, true)
    case _ where starts("quart"): (size, isVolume) = (946, true)
    case _ where starts("gallon"): (size, isVolume) = (3785, true)
    // "c. à s." and "cuillère à soupe", then "c. à c.", "c. à thé" and "cuillère à café".
    case _ where name.hasPrefix("c") && (name.hasSuffix("as") || name.hasSuffix("soupe")):
      (size, isVolume) = (15, true)
    case _ where name.hasPrefix("c"): (size, isVolume) = (5, true)
    default: return nil
    }
  }

  /// One of this unit of a food: milliliters for liquids, and grams for the rest.
  func measured(_ food: FoodMeasure?) -> (size: Double, isLiquid: Bool)? {
    if isFluid { return (size, true) }
    // "8 oz milk" means fluid ounces.
    if isOunce, food == .liquid { return (29.57, true) }
    if isStick { return food == .solid(gramsPerCup: 227) ? (size, false) : nil }
    guard isVolume else { return (size, false) }
    return switch food {
    case .liquid: (size, true)
    case .solid(let gramsPerCup): (size * gramsPerCup / 240, false)
    case nil: nil
    }
  }
}
