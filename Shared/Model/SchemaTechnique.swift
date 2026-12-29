import Foundation

/// A technique as a schema.org HowTo, which is how Muse sends them and the app exports them.
/// Schema.org has no property for the topic, mistakes, parameters and what it applies to.
struct SchemaTechnique: Equatable, Sendable {
  struct Parameter: Equatable, Sendable {
    var name: String
    var value: String
  }

  var topic: String?
  var name: String?
  var description: String?
  var steps: [String] = []
  var mistakes: [String] = []
  var parameters: [Parameter] = []
  var appliesTo: [String] = []
  var tools: [String] = []
  var keywords: [String] = []
  var author: String?
  var url: String?

  // Only in the app's own exports.
  var dateCreated: Date?
  var sources: [Source] = []
  /// The recipes it's linked to.
  var recipeIDs: [UUID] = []

  struct Source: Equatable, Sendable {
    var url: String?
    var author: String?
    var date: Date
    /// See `TechniqueSource.content`.
    var content: String
  }
}

// MARK: - Reading

extension SchemaTechnique: Decodable {
  init(from decoder: any Decoder) throws {
    self.init(try JSONValue(from: decoder))
  }

  /// Whether some JSON is a technique rather than a recipe.
  static func isTechnique(_ json: JSONValue) -> Bool {
    json["@type"]?.elements.contains { $0.string == "HowTo" } ?? false
  }

  init(_ json: JSONValue) {
    func text(_ key: String) -> String? { json[key]?.elements.first?.string?.plainText }
    func texts(_ key: String) -> [String] {
      (json[key]?.elements ?? [])
        .compactMap { ($0.string ?? $0["text"]?.string ?? $0["name"]?.string)?.plainText }
        .filter { !$0.isEmpty }
    }
    func list(_ key: String) -> [String] { texts(key).flatMap(\.commaSeparated) }

    topic = text("topic")
    name = text("name")
    description = text("description")
    steps = texts("steps").isEmpty ? texts("step") : texts("steps")
    mistakes = texts("mistakes")
    parameters = (json["parameters"]?.elements ?? []).compactMap { parameter in
      guard let name = parameter["name"]?.string?.plainText,
        let value = parameter["value"]?.string?.plainText
      else { return nil }
      return Parameter(name: name, value: value)
    }
    appliesTo = list("appliesTo")
    tools = list("tool")
    keywords = list("keywords")
    let authors = (json["author"]?.elements ?? [])
      .compactMap { ($0.string ?? $0["name"]?.string)?.plainText }
    author = authors.isEmpty ? nil : authors.joined(separator: ", ")
    url = json["url"]?.string

    dateCreated = json["dateCreated"]?.string.flatMap { try? Date($0, strategy: Self.dateStyle) }
    sources = (json[Self.sourcesKey]?.elements ?? []).map { source in
      Source(
        url: source["url"]?.string, author: source["author"]?.string,
        date: source["date"]?.string.flatMap { try? Date($0, strategy: Self.dateStyle) } ?? .now,
        content: source["content"]?.string ?? "")
    }
    recipeIDs = (json[Self.recipesKey]?.elements ?? [])
      .compactMap { $0.string.flatMap(UUID.init(uuidString:)) }
  }

  /// Reads what was stored for a source.
  init?(json: String) {
    guard let value = try? JSONDecoder().decode(Self.self, from: Data(json.utf8)), value.name != nil
    else { return nil }
    self = value
  }
}

// MARK: - Writing

extension SchemaTechnique: Encodable {
  private static let sourcesKey = "recipes:sources"
  private static let recipesKey = "recipes:recipes"
  private static let dateStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

  private enum Key: String, CodingKey {
    case context = "@context"
    case type = "@type"
    case topic, name, description, steps, mistakes, parameters, appliesTo, tool, keywords, author
    case url, dateCreated
    case sources = "recipes:sources"
    case recipes = "recipes:recipes"
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.container(keyedBy: Key.self)
    func set(_ key: Key, _ values: [some Encodable]) throws {
      if !values.isEmpty { try container.encode(values, forKey: key) }
    }

    var context = container.nestedUnkeyedContainer(forKey: .context)
    try context.encode("https://schema.org")
    try context.encode(["recipes": "https://recipes.develiott.com/schema#"])
    try container.encode("HowTo", forKey: .type)
    try container.encodeIfPresent(topic, forKey: .topic)
    try container.encodeIfPresent(name, forKey: .name)
    try container.encodeIfPresent(description, forKey: .description)
    try set(.steps, steps.map { ["@type": "HowToStep", "text": $0] })
    try set(.mistakes, mistakes)
    try set(
      .parameters,
      parameters.map { ["@type": "PropertyValue", "name": $0.name, "value": $0.value] })
    try set(.appliesTo, appliesTo)
    try set(.tool, tools)
    try set(.keywords, keywords)
    try container.encodeIfPresent(author.map { ["@type": "Person", "name": $0] }, forKey: .author)
    try container.encodeIfPresent(url, forKey: .url)
    try container.encodeIfPresent(dateCreated?.formatted(Self.dateStyle), forKey: .dateCreated)
    try set(
      .sources,
      sources.map { source in
        var object = ["date": source.date.formatted(Self.dateStyle), "content": source.content]
        object["url"] = source.url
        object["author"] = source.author
        return object
      })
    try set(.recipes, recipeIDs.map { $0.uuidString.lowercased() })
  }

  var json: String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
  }
}

extension String {
  /// The parts of a list such as "salmon, trout".
  var commaSeparated: [String] {
    split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
  }

  /// "Cuire le saumon à la poêle" as "cuire-le-saumon-a-la-poele".
  var slug: String {
    folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
      .replacing("œ", with: "oe").replacing("æ", with: "ae")
      .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
      .joined(separator: "-")
  }
}
