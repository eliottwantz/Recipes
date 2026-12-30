import Foundation
import SQLiteData

/// A technique with everything that belongs to it.
struct TechniqueDetails: Equatable, Identifiable, Sendable {
  var technique: Technique
  var items: [TechniqueItem] = []
  /// Oldest first: the technique's own steps are those of the first one, until they're edited. One
  /// written in the app can have none.
  var sources: [TechniqueSource] = []

  var id: Technique.ID { technique.id }

  func items(_ kind: TechniqueItem.Kind) -> [TechniqueItem] {
    items.filter { $0.kind == kind.rawValue }
  }

  /// The value is nil when the technique doesn't exist.
  struct Request: FetchKeyRequest {
    let id: Technique.ID

    func fetch(_ db: Database) throws -> TechniqueDetails? {
      guard let technique = try Technique.find(id).fetchOne(db) else { return nil }
      return TechniqueDetails(
        technique: technique,
        items: try TechniqueItem.where { $0.techniqueId.eq(id) }
          .order { ($0.position, $0.id) }.fetchAll(db),
        sources: try TechniqueSource.where { $0.techniqueId.eq(id) }
          .order { ($0.createdAt, $0.id) }.fetchAll(db)
      )
    }
  }
}

// MARK: - Importing

extension Technique {
  /// The same for a topic on every device, so that two that import different videos on it at once
  /// end up with one technique.
  static func id(forTopic topic: String) -> ID {
    UUID(uuidString: "7EC4A19E-0000-4000-8000-000000000000")!.derived("topic/\(topic)", 0)
  }
}

extension TechniqueDetails {
  /// IDs derive from the technique's and the texts, for the same reason as in `RecipeDetails`.
  init(_ source: SchemaTechnique, now: Date = .now) {
    let topic = [source.topic, source.name].compactMap { $0?.slug }.first { !$0.isEmpty } ?? ""
    let id = Technique.id(forTopic: topic)
    let createdAt = source.dateCreated ?? now
    technique = Technique(
      id: id, topic: topic, name: source.name ?? "", summary: source.description,
      appliesTo: source.appliesTo.listText, tools: source.tools.listText,
      keywords: source.keywords.listText, createdAt: createdAt, updatedAt: createdAt)

    var items: [TechniqueItem] = []
    func add(_ kind: TechniqueItem.Kind, _ label: String?, _ text: String, _ occurrence: Int = 0) {
      let row = TechniqueItem(
        id: id.derived("\(kind.rawValue)/\(TechniqueItem.key(label, text))", occurrence),
        techniqueId: id, position: items.count, kind: kind.rawValue, label: label, text: text)
      if !items.contains(where: { $0.id == row.id }) { items.append(row) }
    }
    // The same step can come twice.
    for (index, step) in source.steps.enumerated() { add(.step, nil, step, index) }
    for mistake in source.mistakes { add(.mistake, nil, mistake) }
    for parameter in source.parameters { add(.parameter, parameter.name, parameter.value) }
    self.items = items

    if source.sources.isEmpty, source.dateCreated != nil {
      // Exported by the app: it was written there, or its sources were removed.
      sources = []
    } else if source.sources.isEmpty {
      var content = source
      content.recipeIDs = []
      sources = [
        TechniqueSource(
          id: Self.sourceID(id, source.url, content.json), techniqueId: id, url: source.url,
          author: source.author, createdAt: createdAt, content: content.json)
      ]
    } else {
      sources = source.sources.map {
        TechniqueSource(
          id: Self.sourceID(id, $0.url, $0.content), techniqueId: id, url: $0.url,
          author: $0.author, createdAt: $0.date, content: $0.content)
      }
      .keepingOrder()
    }
  }

  private static func sourceID(_ id: Technique.ID, _ url: String?, _ content: String) -> UUID {
    id.derived("source/\(url ?? content)", 0)
  }

  /// Adds a technique, or merges it into the one on the same topic: its source, and the mistakes,
  /// parameters and tags that aren't there yet. What's already there never changes.
  /// - Returns: Whether anything was added. A source only counts once.
  @discardableResult
  func add(to db: Database) throws -> Bool {
    guard let old = try Request(id: id).fetch(db) else {
      try Technique.insert { technique }.execute(db)
      for item in items { try TechniqueItem.insert { item }.execute(db) }
      for source in sources { try TechniqueSource.insert { source }.execute(db) }
      return true
    }
    let newSources = sources.filter { new in !old.sources.contains { $0.id == new.id } }
    guard !newSources.isEmpty else { return false }
    for source in newSources.keepingOrder(after: old.sources.last) {
      try TechniqueSource.insert { source }.execute(db)
    }

    // Two methods mixed together would be neither: the other steps stay with their source.
    let hasSteps = !old.items(.step).isEmpty
    let known = Set(old.items.map { "\($0.kind)/\(TechniqueItem.key($0.label, $0.text))" })
    let ids = Set(old.items.map(\.id))
    var position = (old.items.map(\.position).max() ?? -1) + 1
    for var item in items where !ids.contains(item.id) {
      let isStep = item.kind == TechniqueItem.Kind.step.rawValue
      if isStep ? hasSteps : known.contains("\(item.kind)/\(TechniqueItem.key(item.label, item.text))") {
        continue
      }
      item.position = position
      position += 1
      try TechniqueItem.insert { item }.execute(db)
    }

    var merged = old.technique
    merged.summary = merged.summary ?? technique.summary
    for list in [\Technique.appliesTo, \.tools, \.keywords] {
      merged[keyPath: list] = merged[keyPath: list].merging(technique[keyPath: list])
    }
    merged.updatedAt = .now
    try Technique.upsert { merged }.execute(db)
    return true
  }
}

// MARK: - Editing

extension TechniqueDetails {
  /// One to write. It gets its topic, and the ID that goes with it, when it's saved.
  static var empty: Self { Self(technique: Technique(id: UUID())) }

  var isNew: Bool { technique.topic.isEmpty }

  subscript(kind: TechniqueItem.Kind) -> [TechniqueItem] {
    get { items(kind) }
    set { items = items.filter { $0.kind != kind.rawValue } + newValue }
  }

  /// Saves what was written or edited. The topic stays the same whatever the new name, so that
  /// other videos on it are still merged.
  /// - Parameter original: What was there when editing started. Only what differs from it is
  ///   written or deleted, because Muse or another device can add to the technique meanwhile.
  func saveEdits(from original: Self, in db: Database) throws {
    var new = normalized()
    var old: Self?
    if isNew {
      new = new.moved(toTopic: try Technique.freeTopic(for: new.technique.name, in: db))
    } else if try Technique.find(id).fetchCount(db) > 0 {
      old = original
    }
    if new == old { return }

    if old != nil { new.technique.updatedAt = .now }
    try Technique.upsert { new.technique }.execute(db)
    for row in new.items where old?.items.contains(row) != true {
      try TechniqueItem.upsert { row }.execute(db)
    }
    for row in new.sources where old?.sources.contains(row) != true {
      try TechniqueSource.upsert { row }.execute(db)
    }

    guard let old else { return }
    let keptIDs = Set(new.items.map(\.id) + new.sources.map(\.id))
    for row in old.items where !keptIDs.contains(row.id) {
      try TechniqueItem.delete(row).execute(db)
    }
    for row in old.sources where !keptIDs.contains(row.id) {
      try TechniqueSource.delete(row).execute(db)
    }
  }

  /// Trims texts, drops empty rows and numbers the rest in order.
  func normalized() -> Self {
    var copy = self
    copy.technique.name = technique.name.trimmingCharacters(in: .whitespacesAndNewlines)
    copy.technique.summary = technique.summary?.trimmedOrNil
    for list in [\Technique.appliesTo, \.tools, \.keywords] {
      copy.technique[keyPath: list] = technique[keyPath: list]?.commaSeparated.listText
    }
    copy.items = items.compactMap { row in
      var row = row
      row.label = row.label?.trimmedOrNil
      // Only one of a parameter's two texts was filled in.
      guard let text = row.text.trimmedOrNil ?? row.label else { return nil }
      if row.text.trimmedOrNil == nil { row.label = nil }
      row.text = text
      return row
    }
    for index in copy.items.indices { copy.items[index].position = index }
    copy.sources = sources.compactMap { row in
      var row = row
      row.url = row.url?.trimmedOrNil
      row.author = row.author?.trimmedOrNil
      // A photo has neither, but has content.
      return row.url == nil && row.author == nil && row.content.isEmpty ? nil : row
    }
    .keepingOrder()
    return copy
  }

  private func moved(toTopic topic: String) -> Self {
    let id = Technique.id(forTopic: topic)
    var copy = self
    copy.technique = Technique(
      id: id, topic: topic, name: technique.name, summary: technique.summary,
      appliesTo: technique.appliesTo, tools: technique.tools, keywords: technique.keywords,
      createdAt: technique.createdAt, updatedAt: technique.updatedAt)
    for index in copy.items.indices { copy.items[index].techniqueId = id }
    for index in copy.sources.indices { copy.sources[index].techniqueId = id }
    return copy
  }
}

extension Technique {
  /// A topic from a name that no technique has yet: writing one must not merge it into another.
  fileprivate static func freeTopic(for name: String, in db: Database) throws -> String {
    let slug = name.slug
    // Such as a name in Japanese.
    guard !slug.isEmpty else { return UUID().uuidString.lowercased() }
    var topic = slug
    var number = 2
    while try Technique.find(id(forTopic: topic)).fetchCount(db) > 0 {
      topic = "\(slug)-\(number)"
      number += 1
    }
    return topic
  }
}

extension [TechniqueSource] {
  /// Sources are sorted by date, and the first is the one the technique's steps come from. Dates
  /// that are the same, or lose their precision once saved, would change which one that is.
  fileprivate func keepingOrder(after last: TechniqueSource? = nil) -> Self {
    var earliest = last.map { $0.createdAt + 0.01 } ?? .distantPast
    return map {
      var source = $0
      source.createdAt = Swift.max(source.createdAt, earliest)
      earliest = source.createdAt + 0.01
      return source
    }
  }
}

extension TechniqueItem {
  /// Tells whether two sources say the same thing, whatever their case, accents and punctuation.
  fileprivate static func key(_ label: String?, _ text: String) -> String {
    // Signs and decimals are what tells "0,5 cm" from "5 cm", and "50 °C" from "50 g".
    func key(_ text: String) -> String {
      text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!;")))
        .replacing("’", with: "'")
        .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    return [label.map(key), key(text)].compactMap(\.self).joined(separator: ": ")
  }
}

extension [String] {
  fileprivate var listText: String? { isEmpty ? nil : joined(separator: ", ") }
}

extension String? {
  /// Adds what another list has and this one doesn't.
  fileprivate func merging(_ other: String?) -> String? {
    var list = self?.commaSeparated ?? []
    for value in other?.commaSeparated ?? [] where !list.contains(where: { $0.slug == value.slug }) {
      list.append(value)
    }
    return list.listText
  }
}

// MARK: - Links

extension RecipeTechnique {
  static func link(_ recipeId: Recipe.ID, _ techniqueId: Technique.ID, in db: Database) throws {
    let id = techniqueId.derived("recipe/\(recipeId.uuidString)", 0)
    guard try RecipeTechnique.find(id).fetchCount(db) == 0 else { return }
    try RecipeTechnique.insert {
      RecipeTechnique(id: id, recipeId: recipeId, techniqueId: techniqueId)
    }.execute(db)
  }

  static func unlink(_ recipeId: Recipe.ID, _ techniqueId: Technique.ID, in db: Database) throws {
    try RecipeTechnique
      .where { $0.recipeId.eq(recipeId) && $0.techniqueId.eq(techniqueId) }.delete().execute(db)
  }

  /// A video with a recipe that also teaches a technique is saved as both, from the same link.
  /// Whichever arrives last links them.
  static func linkAll(from url: String?, in db: Database) throws {
    guard let url else { return }
    let recipes = try Recipe.where { $0.website.eq(url) }.select(\.id).fetchAll(db)
    let techniques = try TechniqueSource.where { $0.url.eq(url) }.select(\.techniqueId).fetchAll(db)
    for recipe in recipes {
      for technique in techniques { try link(recipe, technique, in: db) }
    }
  }
}

// MARK: - Finding

extension Technique {
  /// Techniques that contain every word of the search, in any text they're known by.
  static func matching(_ search: String) -> Where<Technique> {
    search.split(whereSeparator: \.isWhitespace).map(String.init)
      .reduce(Technique.all) { query, word in
        query.where { technique in
          let inItems =
            TechniqueItem
            .where { $0.techniqueId.eq(technique.id) && $textContains($0.text, word) }
            .exists()
          let texts = #sql(
            """
            concat_ws(char(10), \(technique.name), \(technique.summary), \(technique.appliesTo), \
            \(technique.tools), \(technique.keywords))
            """,
            as: String.self
          )
          $textContains(texts, word) || inItems
        }
      }
  }

  /// The first of its tags that an ingredient, or the name of a dish, is about.
  func tag(matching text: String) -> String? {
    let words = IngredientMatch.Request.words(in: text)
    return appliesTo?.commaSeparated.first { tag in
      let tagWords = IngredientMatch.Request.words(in: tag)
      return !tagWords.isEmpty && tagWords.isSubset(of: words)
        && Self.otherFoods.intersection(words).isSubset(of: tagWords)
    }
  }

  /// Words that make an ingredient something else: chicken stock isn't chicken, and "pommes de
  /// terre" aren't "pommes".
  private static let otherFoods: Set<String> = [
    "stock", "broth", "bouillon", "fumet", "fond", "terre", "sauce", "vinegar", "vinaigre",
  ]
}

/// The techniques that help with a recipe.
struct RecipeTechniques: Equatable, Sendable {
  struct Entry: Equatable, Identifiable, Sendable {
    let technique: Technique
    /// Chosen by the user, or from the same video. The others are only suggested.
    let isLinked: Bool
    /// What it's suggested for, such as "salmon".
    let tag: String?

    var id: Technique.ID { technique.id }
  }

  /// Linked ones first.
  var entries: [Entry] = []
  /// By ingredient.
  var byIngredient: [RecipeIngredient.ID: Technique] = [:]

  struct Request: FetchKeyRequest {
    let recipeId: Recipe.ID

    func fetch(_ db: Database) throws -> RecipeTechniques {
      guard let recipe = try Recipe.find(recipeId).fetchOne(db) else { return RecipeTechniques() }
      let linked = Set(
        try RecipeTechnique.where { $0.recipeId.eq(recipeId) }.select(\.techniqueId).fetchAll(db))
      let ingredients = try RecipeIngredient.where { $0.recipeId.eq(recipeId) }
        .order { ($0.position, $0.id) }.fetchAll(db)

      var result = RecipeTechniques()
      let techniques = try Technique.order { ($0.name, $0.id) }.fetchAll(db)
      for technique in techniques.filter({ linked.contains($0.id) })
        + techniques.filter({ !linked.contains($0.id) })
      {
        var tag = technique.tag(matching: recipe.name)
        for ingredient in ingredients {
          guard let match = technique.tag(matching: ingredient.text) else { continue }
          tag = tag ?? match
          if result.byIngredient[ingredient.id] == nil {
            result.byIngredient[ingredient.id] = technique
          }
        }
        let isLinked = linked.contains(technique.id)
        if isLinked || tag != nil {
          result.entries.append(Entry(technique: technique, isLinked: isLinked, tag: tag))
        }
      }
      return result
    }
  }
}

// MARK: - Exporting

extension SchemaTechnique {
  init(_ details: TechniqueDetails, recipeIDs: [Recipe.ID] = []) {
    let technique = details.technique
    self.init(
      topic: technique.topic, name: technique.name, description: technique.summary,
      steps: details.items(.step).map(\.text), mistakes: details.items(.mistake).map(\.text),
      parameters: details.items(.parameter).map { Parameter(name: $0.label ?? "", value: $0.text) },
      appliesTo: technique.appliesTo?.commaSeparated ?? [],
      tools: technique.tools?.commaSeparated ?? [],
      keywords: technique.keywords?.commaSeparated ?? [],
      author: details.sources.first?.author, url: details.sources.first?.url,
      dateCreated: technique.createdAt,
      sources: details.sources.map {
        Source(url: $0.url, author: $0.author, date: $0.createdAt, content: $0.content)
      },
      recipeIDs: recipeIDs)
  }
}
