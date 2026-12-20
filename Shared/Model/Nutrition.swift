import Foundation

/// Nutrition facts per serving, named and measured like schema.org's `NutritionInformation`.
struct Nutrition: Codable, Hashable, Sendable {
  var servingSize: String?
  /// In kilocalories.
  var calories: Double?
  /// In grams.
  var fatContent: Double?
  var saturatedFatContent: Double?
  var transFatContent: Double?
  var unsaturatedFatContent: Double?
  var carbohydrateContent: Double?
  var fiberContent: Double?
  var sugarContent: Double?
  var proteinContent: Double?
  /// In milligrams.
  var cholesterolContent: Double?
  var sodiumContent: Double?

  var isEmpty: Bool { self == Nutrition() }

  enum Unit: String {
    case kilocalories = "kcal"
    case grams = "g"
    case milligrams = "mg"

    /// Reads values such as "518 kcal", "2,167 kJ", "0.4 g" or "741mg".
    func value(from text: String) -> Double? {
      guard let match = text.firstMatch(of: #/(\d[\d.,\s\u00A0\u202F]*)\s*(\p{L}*)/#) else {
        return nil
      }
      let digits = match.1.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
      guard let number = Quantity.value(of: digits) else { return nil }
      switch (self, match.2.lowercased()) {
      case (.kilocalories, "kj"), (.kilocalories, "kilojoules"): return (number / 4.184).rounded()
      case (.grams, "mg"): return number / 1000
      case (.milligrams, "g"): return number * 1000
      default: return number
      }
    }

    func text(for value: Double) -> String {
      let number = value.formatted(
        .number.precision(.fractionLength(0...2)).grouping(.never)
          .locale(Locale(identifier: "en_US_POSIX")))
      return "\(number) \(rawValue)"
    }
  }

  struct Field: Sendable {
    /// Its name in schema.org.
    let name: String
    let label: LocalizedStringResource
    let keyPath: WritableKeyPath<Nutrition, Double?> & Sendable
    let unit: Unit
  }

  /// In the order of a nutrition label.
  static let fields: [Field] = [
    Field(name: "calories", label: "Calories", keyPath: \.calories, unit: .kilocalories),
    Field(name: "fatContent", label: "Fat", keyPath: \.fatContent, unit: .grams),
    Field(
      name: "saturatedFatContent", label: "Saturated fat", keyPath: \.saturatedFatContent,
      unit: .grams),
    Field(
      name: "unsaturatedFatContent", label: "Unsaturated fat", keyPath: \.unsaturatedFatContent,
      unit: .grams),
    Field(
      name: "transFatContent", label: "Trans fat", keyPath: \.transFatContent,
      unit: .grams),
    Field(
      name: "cholesterolContent", label: "Cholesterol", keyPath: \.cholesterolContent,
      unit: .milligrams),
    Field(name: "sodiumContent", label: "Sodium", keyPath: \.sodiumContent, unit: .milligrams),
    Field(
      name: "carbohydrateContent", label: "Carbohydrates", keyPath: \.carbohydrateContent,
      unit: .grams),
    Field(name: "fiberContent", label: "Fiber", keyPath: \.fiberContent, unit: .grams),
    Field(name: "sugarContent", label: "Sugar", keyPath: \.sugarContent, unit: .grams),
    Field(name: "proteinContent", label: "Protein", keyPath: \.proteinContent, unit: .grams),
  ]
}
