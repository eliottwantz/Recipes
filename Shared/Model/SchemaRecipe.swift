import Foundation

/// A recipe in the schema.org format that recipe sites embed, Muse sends and the app exports.
/// Reading accepts every variant found in the wild, and writing sticks to the standard.
struct SchemaRecipe: Equatable, Sendable {
  struct Step: Equatable, Sendable {
    var section: String?
    var text: String
  }

  var id: UUID?
  var name: String?
  var description: String?
  var author: String?
  var url: String?
  /// Links, or `data:` URLs holding the photo itself.
  var images: [String] = []
  var category: String?
  var cuisine: String?
  var keywords: String?
  /// Such as "4 servings" or "24 cookies".
  var yield: String?
  var servings: Int?
  var prepMinutes: Int?
  var cookMinutes: Int?
  var totalMinutes: Int?
  var ingredients: [String] = []
  var steps: [Step] = []
  var nutrition: Nutrition?
  /// When the recipe was added to the app, if it was exported from it.
  var dateCreated: Date?
  /// The user's own notes, which schema.org has no property for.
  var notes: String?
  /// The user's cooking journal, which schema.org has no property for either.
  var journal: [JournalRecord] = []
  /// The recipe before the user changed it.
  var original: RecipeVersion?

  struct JournalRecord: Equatable, Sendable {
    var date: Date
    var rating: Int
    var note: String
    /// A `data:` URL.
    var photo: String?
  }
}

// MARK: - Reading

extension SchemaRecipe: Decodable {
  init(from decoder: any Decoder) throws {
    self.init(try JSONValue(from: decoder))
  }

  init(_ json: JSONValue) {
    func text(_ key: String) -> String? { json[key]?.elements.first?.string?.plainText }
    func list(_ key: String) -> String? {
      let values = (json[key]?.elements ?? []).compactMap { $0.string?.plainText }
      return values.isEmpty ? nil : values.joined(separator: ", ")
    }

    id = json["@id"]?.string.flatMap { value in
      value.hasPrefix(Self.idPrefix) ? UUID(uuidString: String(value.dropFirst(Self.idPrefix.count))) : nil
    }
    name = text("name")
    description = json["description"]?.string.flatMap { value in
      let lines = value.plainTextLines
      return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
    url = json["url"]?.string
    notes = json[Self.notesKey]?.string
    original = json[Self.originalKey]?.string.flatMap(RecipeVersion.init(json:))
    journal = (json[Self.journalKey]?.elements ?? []).compactMap { entry in
      guard let date = entry["date"]?.string.flatMap({ try? Date($0, strategy: Self.dateStyle) })
      else { return nil }
      let rating = entry["rating"]?.string.flatMap { Int($0) } ?? 0
      return JournalRecord(
        date: date, rating: min(max(rating, 0), 5), note: entry["note"]?.string ?? "",
        photo: entry["photo"]?.string)
    }
    dateCreated = json["dateCreated"]?.string.flatMap { try? Date($0, strategy: Self.dateStyle) }
    category = list("recipeCategory")
    cuisine = list("recipeCuisine")
    keywords = list("keywords")

    let authors = (json["author"]?.elements ?? [])
      .compactMap { ($0.string ?? $0["name"]?.string)?.plainText }
    author = authors.isEmpty ? nil : authors.joined(separator: ", ")

    images = (json["image"]?.elements ?? []).compactMap { image in
      image.string ?? image["url"]?.elements.first?.string ?? image["contentUrl"]?.string
    }

    // Sites often give both "4" and "4 servings".
    let yields = (json["recipeYield"]?.elements ?? []).compactMap { $0.string?.plainText }
    yield = yields.max { $0.count < $1.count }
    servings = yields.lazy
      .compactMap { $0.firstMatch(of: #/\d+/#).flatMap { Int($0.output) } }
      .first { $0 > 0 }

    prepMinutes = json["prepTime"]?.string.flatMap(Self.minutes)
    cookMinutes = json["cookTime"]?.string.flatMap(Self.minutes)
    totalMinutes = json["totalTime"]?.string.flatMap(Self.minutes)

    let ingredientLines = json["recipeIngredient"] ?? json["ingredients"]
    if let single = ingredientLines?.string {
      ingredients = single.plainTextLines
    } else {
      ingredients = (ingredientLines?.elements ?? []).compactMap {
        ($0.string ?? $0["text"]?.string ?? $0["name"]?.string)?.plainText
      }
    }
    steps = json["recipeInstructions"].map { Self.steps(from: $0, section: nil) } ?? []
    nutrition = json["nutrition"].flatMap(Nutrition.init(schema:))
  }

  private static func steps(from json: JSONValue, section: String?) -> [Step] {
    switch json {
    case .string(let text):
      // Some sites put every step in one text, one per line.
      return text.plainTextLines.map { Step(section: section, text: $0) }
    case .array(let values):
      return values.flatMap { steps(from: $0, section: section) }
    case .object(let object):
      let name = object["name"]?.string?.plainText
      if let items = object["itemListElement"] {
        let isSection = object["@type"]?.string?.hasSuffix("HowToSection") ?? false
        let nested = steps(from: items, section: isSection ? name ?? section : section)
        if isSection || nested.isEmpty == false && object["text"] == nil { return nested }
      }
      return (object["text"]?.string?.plainText ?? name)
        .map { [Step(section: section, text: $0)] } ?? []
    default:
      return []
    }
  }

  /// Reads ISO 8601 durations such as "PT1H30M", and plain text such as "1 hour 30 minutes".
  static func minutes(from duration: String) -> Int? {
    let pattern =
      #/P(?:[\d.]+Y)?(?:[\d.]+M)?(?:([\d.]+)W)?(?:([\d.]+)D)?(?:T(?:([\d.]+)H)?(?:([\d.]+)M)?(?:([\d.]+)S)?)?/#
      .ignoresCase()
    let text = duration.trimmingCharacters(in: .whitespacesAndNewlines)
    let total: Double
    if let match = text.wholeMatch(of: pattern) {
      func value(_ text: Substring?) -> Double { text.flatMap { Double($0) } ?? 0 }
      let hours = (value(match.1) * 7 + value(match.2)) * 24 + value(match.3)
      total = hours * 60 + value(match.4) + value(match.5) / 60
    } else {
      total = Double(text.detectTimes().first?.totalSeconds ?? 0) / 60
    }
    return total > 0 && total < 1_000_000 ? max(1, Int(total.rounded())) : nil
  }
}

extension Nutrition {
  fileprivate init?(schema json: JSONValue) {
    servingSize = json["servingSize"]?.string?.plainText
    for field in Self.fields {
      self[keyPath: field.keyPath] = json[field.name]?.string.flatMap(field.unit.value)
    }
    if isEmpty { return nil }
  }
}

// MARK: - Writing

extension SchemaRecipe: Encodable {
  private static let idPrefix = "urn:uuid:"
  private static let notesKey = "recipes:notes"
  private static let journalKey = "recipes:journal"
  private static let originalKey = "recipes:original"
  private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  private struct Key: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ value: String) { stringValue = value }
    init?(stringValue: String) { self.init(stringValue) }
    init?(intValue: Int) { nil }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: Key.self)
    func set(_ key: String, _ value: (some Encodable)?) throws {
      try container.encodeIfPresent(value, forKey: Key(key))
    }

    if notes == nil, journal.isEmpty, original == nil {
      try set("@context", "https://schema.org")
    } else {
      var context = container.nestedUnkeyedContainer(forKey: Key("@context"))
      try context.encode("https://schema.org")
      try context.encode(["recipes": "https://recipes.develiott.com/schema#"])
    }
    try set("@type", "Recipe")
    try set("@id", id.map { Self.idPrefix + $0.uuidString.lowercased() })
    try set("name", name)
    try set("description", description)
    try set("author", author.map { ["@type": "Person", "name": $0] })
    try set("url", url)
    try set("image", images.isEmpty ? nil : images)
    try set("recipeCategory", category)
    try set("recipeCuisine", cuisine)
    try set("keywords", keywords)
    try set("recipeYield", yield ?? servings.map(String.init))
    try set("prepTime", prepMinutes.map(Self.duration))
    try set("cookTime", cookMinutes.map(Self.duration))
    try set("totalTime", totalMinutes.map(Self.duration))
    try set("dateCreated", dateCreated?.formatted(Self.dateStyle))
    try set("recipeIngredient", ingredients)
    try set(Self.notesKey, notes)
    try set(Self.originalKey, original?.json)
    try set(
      Self.journalKey,
      journal.isEmpty
        ? nil
        : journal.map { entry in
          var object = ["date": entry.date.formatted(Self.dateStyle), "note": entry.note]
          if entry.rating > 0 { object["rating"] = String(entry.rating) }
          object["photo"] = entry.photo
          return object
        })

    if let nutrition {
      var facts = ["@type": "NutritionInformation"]
      facts["servingSize"] = nutrition.servingSize
      for field in Nutrition.fields {
        facts[field.name] = nutrition[keyPath: field.keyPath].map(field.unit.text)
      }
      try set("nutrition", facts)
    }

    var instructions = container.nestedUnkeyedContainer(forKey: Key("recipeInstructions"))
    for group in steps.chunkedBySection() {
      if let section = group.section {
        var object = instructions.nestedContainer(keyedBy: Key.self)
        try object.encode("HowToSection", forKey: Key("@type"))
        try object.encode(section, forKey: Key("name"))
        try object.encode(group.steps.map(Self.howToStep), forKey: Key("itemListElement"))
      } else {
        for step in group.steps { try instructions.encode(Self.howToStep(step)) }
      }
    }
  }

  private static func howToStep(_ step: Step) -> [String: String] {
    ["@type": "HowToStep", "text": step.text]
  }

  private static func duration(_ minutes: Int) -> String {
    let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
    return "PT" + (hours > 0 ? "\(hours)H" : "") + (rest > 0 || hours == 0 ? "\(rest)M" : "")
  }
}

extension [SchemaRecipe.Step] {
  fileprivate func chunkedBySection() -> [(section: String?, steps: [SchemaRecipe.Step])] {
    reduce(into: []) { groups, step in
      if let last = groups.indices.last, groups[last].section == step.section {
        groups[last].steps.append(step)
      } else {
        groups.append((step.section, [step]))
      }
    }
  }
}
