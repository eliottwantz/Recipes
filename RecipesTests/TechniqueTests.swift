import Foundation
import SQLiteData
import Testing

@testable import Recipes

struct TechniqueTests {
  private let database: any DatabaseWriter

  init() throws {
    database = try Storage.openDatabase()
  }

  /// As the server returns it, for https://www.youtube.com/watch?v=wui_K72jtp8.
  private static let salmon = """
    {
      "@context": "https://schema.org", "@type": "HowTo",
      "topic": "cuire-saumon-poele",
      "name": "Saumon à la peau croustillante",
      "description": "Une peau sèche devient croustillante.",
      "steps": [{"@type": "HowToStep", "text": "Séchez la peau."}, "Posez le filet côté peau."],
      "mistakes": ["Retourner le filet trop tôt."],
      "parameters": [{"@type": "PropertyValue", "name": "Température à cœur", "value": "50 °C"}],
      "appliesTo": ["saumon"],
      "tool": "Poêle, spatule",
      "author": {"name": "Chef"},
      "url": "https://www.youtube.com/watch?v=wui_K72jtp8"
    }
    """

  private func technique(_ json: String = salmon) throws -> SchemaTechnique {
    try JSONDecoder().decode(SchemaTechnique.self, from: Data(json.utf8))
  }

  @discardableResult
  private func add(_ technique: SchemaTechnique) throws -> Bool {
    try database.write { try TechniqueDetails(technique).add(to: $0) }
  }

  private func fetchOnly() throws -> TechniqueDetails {
    try database.read { db in
      let id = try #require(try Technique.select(\.id).fetchAll(db).only)
      return try #require(try TechniqueDetails.Request(id: id).fetch(db))
    }
  }

  private func texts(_ kind: TechniqueItem.Kind, _ details: TechniqueDetails) -> [String] {
    details.items(kind).map(\.text)
  }

  // MARK: - Importing

  @Test func savesATechnique() throws {
    #expect(try add(technique()))
    let saved = try fetchOnly()
    #expect(saved.technique.topic == "cuire-saumon-poele")
    #expect(saved.technique.name == "Saumon à la peau croustillante")
    #expect(saved.technique.tools == "Poêle, spatule")
    #expect(texts(.step, saved) == ["Séchez la peau.", "Posez le filet côté peau."])
    #expect(texts(.mistake, saved) == ["Retourner le filet trop tôt."])
    #expect(saved.items(.parameter).map(\.label) == ["Température à cœur"])
    #expect(texts(.parameter, saved) == ["50 °C"])
    #expect(saved.sources.map(\.author) == ["Chef"])
    // It isn't a recipe.
    #expect(try database.read { try Recipe.fetchCount($0) } == 0)
  }

  @Test func readsBothKindsOfInboxItems() throws {
    let json = """
      {"items": [
        {"id": "\(UUID())", "recipe": {"@type": "Recipe", "name": "Soupe"}},
        {"id": "\(UUID())", "technique": \(Self.salmon)}
      ]}
      """
    let items = try JSONDecoder()
      .decode([String: [RecipesAPI.InboxItem]].self, from: Data(json.utf8))["items"] ?? []
    guard items.count == 2, case .recipe(let recipe) = items[0].content,
      case .technique(let technique) = items[1].content
    else { return #expect(Bool(false), "\(items)") }
    #expect(recipe.name == "Soupe")
    #expect(technique.topic == "cuire-saumon-poele")
  }

  // MARK: - Merging

  @Test func mergesVideosOnTheSameTopic() throws {
    try add(technique())
    var other = try technique()
    other.name = "Cuisson du saumon"
    other.steps = ["Démarrez à froid."]
    other.mistakes = ["retourner le filet trop tôt", "Saler après la cuisson"]
    other.parameters = [
      .init(name: "température à coeur", value: "50 °C"),
      .init(name: "Température à cœur", value: "52 °C"),
    ]
    other.appliesTo = ["Saumon", "truite"]
    other.url = "https://example.com/saumon"
    #expect(try add(other))

    let merged = try fetchOnly()
    #expect(merged.technique.name == "Saumon à la peau croustillante")
    #expect(texts(.step, merged) == ["Séchez la peau.", "Posez le filet côté peau."])
    #expect(
      texts(.mistake, merged) == ["Retourner le filet trop tôt.", "Saler après la cuisson"])
    #expect(merged.technique.appliesTo == "saumon, truite")
    #expect(merged.sources.count == 2)
    // The other method is kept with its video.
    let source = try #require(merged.sources.first { $0.url == other.url })
    #expect(SchemaTechnique(json: source.content)?.steps == ["Démarrez à froid."])
    #expect(texts(.parameter, merged).contains("52 °C"))
  }

  @Test func addsASourceOnlyOnce() throws {
    try add(technique())
    let before = try fetchOnly()
    #expect(try add(technique()) == false)
    #expect(try fetchOnly() == before)
  }

  @Test func mergesPhotosWithoutALinkOrAnAuthor() throws {
    var photo = try technique()
    photo.url = nil
    photo.author = nil
    try add(photo)
    #expect(try add(photo) == false)
    var other = photo
    other.steps = ["Démarrez à froid."]
    #expect(try add(other))

    let merged = try fetchOnly()
    #expect(merged.sources.count == 2)
    #expect(merged.sources.allSatisfy { $0.url == nil && $0.author == nil })
    #expect(texts(.step, merged) == ["Séchez la peau.", "Posez le filet côté peau."])
  }

  /// The technique's steps are those of its first source, so that one has to stay first.
  @Test(arguments: [0, -1000, 0.0004])
  func keepsTheFirstSourceFirst(delay: TimeInterval) throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000.123)
    let first = try technique()
    let others = (0..<4).map { index in
      var other = first
      other.url = "https://example.com/\(index)"
      return other
    }
    try database.write { db in
      try TechniqueDetails(first, now: now).add(to: db)
      for other in others { try TechniqueDetails(other, now: now + delay).add(to: db) }
    }
    let saved = try fetchOnly()
    #expect(saved.sources.map(\.url) == [first.url] + others.map(\.url))

    // Exporting and restoring keeps the order too.
    let copy = TechniqueDetails(SchemaTechnique(saved))
    #expect(copy.sources.sorted { $0.createdAt < $1.createdAt }.map(\.url) == saved.sources.map(\.url))
  }

  // MARK: - Editing

  @discardableResult
  private func write(_ name: String, _ edit: (inout TechniqueDetails) -> Void = { _ in }) throws
    -> [Technique]
  {
    var new = TechniqueDetails.empty
    new.technique.name = name
    edit(&new)
    return try database.write { db in
      try new.saveEdits(from: .empty, in: db)
      return try Technique.order(by: \.topic).fetchAll(db)
    }
  }

  @Test func writesATechnique() throws {
    try write("  Monter les blancs ") { new in
      func item(_ kind: TechniqueItem.Kind, _ label: String?, _ text: String) -> TechniqueItem {
        TechniqueItem(
          id: UUID(), techniqueId: new.id, kind: kind.rawValue, label: label, text: text)
      }
      new.technique.appliesTo = " œufs,, meringue "
      new.technique.summary = " "
      new[.step] = [item(.step, nil, " Fouettez. "), item(.step, nil, " ")]
      new[.parameter] = [item(.parameter, "Bec d'oiseau", ""), item(.parameter, "Durée", "5 min")]
      new.sources = [TechniqueSource(id: UUID(), techniqueId: new.id)]
    }

    let saved = try fetchOnly()
    #expect(saved.technique.name == "Monter les blancs")
    #expect(saved.technique.topic == "monter-les-blancs")
    #expect(saved.id == Technique.id(forTopic: "monter-les-blancs"))
    #expect(saved.technique.appliesTo == "œufs, meringue")
    #expect(saved.technique.summary == nil)
    #expect(texts(.step, saved) == ["Fouettez."])
    #expect(saved.items(.parameter).map(\.label) == [nil, "Durée"])
    #expect(texts(.parameter, saved) == ["Bec d'oiseau", "5 min"])
    #expect(saved.sources.isEmpty)
    // Exported and restored, it's the same one, still without a source.
    let copy = TechniqueDetails(SchemaTechnique(saved))
    #expect(copy.id == saved.id)
    #expect(copy.sources.isEmpty)
  }

  @Test func writingNeverMergesIntoAnotherTechnique() throws {
    try write("Pâte")
    #expect(try write("pate").map(\.topic) == ["pate", "pate-2"])
    // Names without a letter for a slug.
    try write("天ぷら")
    #expect(try write("天ぷら").count == 4)
  }

  @Test func mergesAVideoIntoAWrittenTechnique() throws {
    try write("Cuire saumon poêle") { new in
      new[.step] = [
        TechniqueItem(id: UUID(), techniqueId: new.id, kind: "step", text: "À ma façon.")
      ]
    }
    try add(technique())
    let merged = try fetchOnly()
    #expect(merged.technique.name == "Cuire saumon poêle")
    #expect(texts(.step, merged) == ["À ma façon."])
    #expect(texts(.mistake, merged) == ["Retourner le filet trop tôt."])
    #expect(merged.sources.count == 1)
  }

  @Test func editsATechnique() throws {
    try add(technique())
    let original = try fetchOnly()
    var edited = original
    edited.technique.name = "Mon saumon"
    edited[.step].swapAt(0, 1)
    edited[.mistake] = []
    edited.sources[0].author = "Moi"
    try database.write { try edited.saveEdits(from: original, in: $0) }

    let saved = try fetchOnly()
    #expect(saved.technique.name == "Mon saumon")
    #expect(saved.technique.topic == "cuire-saumon-poele")
    #expect(texts(.step, saved) == ["Posez le filet côté peau.", "Séchez la peau."])
    #expect(texts(.mistake, saved).isEmpty)
    #expect(texts(.parameter, saved) == ["50 °C"])
    #expect(saved.sources.map(\.author) == ["Moi"])
    #expect(saved.sources.map(\.content) == original.sources.map(\.content))
    // The same video doesn't bring back what was removed.
    #expect(try add(technique()) == false)
  }

  @Test func savingWithoutAChangeWritesNothing() throws {
    try add(technique())
    let original = try fetchOnly()
    try database.write { try original.saveEdits(from: original, in: $0) }
    #expect(try fetchOnly() == original)
  }

  /// Muse can send another video while the form is open.
  @Test func editingKeepsWhatWasAddedMeanwhile() throws {
    try add(technique())
    let original = try fetchOnly()
    var other = try technique()
    other.url = "https://example.com/saumon"
    other.mistakes = ["Saler après la cuisson"]
    try add(other)

    var edited = original
    edited[.mistake] = []
    try database.write { try edited.saveEdits(from: original, in: $0) }
    let saved = try fetchOnly()
    #expect(texts(.mistake, saved) == ["Saler après la cuisson"])
    #expect(saved.sources.count == 2)
  }

  @Test func savesEditsOfATechniqueDeletedMeanwhile() throws {
    try add(technique())
    let original = try fetchOnly()
    try database.write { try Technique.all.delete().execute($0) }
    try database.write { try original.saveEdits(from: original, in: $0) }
    #expect(try fetchOnly().items.map(\.text) == original.items.map(\.text))
  }

  @Test func keepsWhatTheUserChanged() throws {
    try add(technique())
    try database.write { db in
      try Technique.update { $0.name = "Mon saumon" }.execute(db)
      try TechniqueItem.where { $0.kind.eq("mistake") }.update { $0.text = "Jamais trop tôt" }
        .execute(db)
    }
    var other = try technique()
    other.url = "https://example.com/saumon"
    try add(other)
    let merged = try fetchOnly()
    #expect(merged.technique.name == "Mon saumon")
    #expect(texts(.mistake, merged) == ["Jamais trop tôt"])
  }

  /// Two devices can import the same item at once, before iCloud syncs them.
  @Test func givesTheSameRowsOnEveryDevice() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    #expect(try TechniqueDetails(technique(), now: now) == TechniqueDetails(technique(), now: now))
    var other = try technique()
    other.url = "https://example.com/saumon"
    #expect(try TechniqueDetails(other).id == TechniqueDetails(technique()).id)
  }

  @Test(arguments: [
    ("Cuire le saumon à la poêle", "cuire-le-saumon-a-la-poele"),
    ("Monter des blancs d’œufs", "monter-des-blancs-d-oeufs"),
    ("cuire-saumon-poele", "cuire-saumon-poele"),
  ])
  func makesSlugs(text: String, slug: String) {
    #expect(text.slug == slug)
  }

  // MARK: - Links

  private func recipe(_ name: String, website: String? = nil, _ ingredients: String...) throws
    -> Recipe.ID
  {
    let details = RecipeDetails(SchemaRecipe(name: name, url: website, ingredients: ingredients))
    try database.write { try details.save(in: $0) }
    return details.id
  }

  private func techniques(for id: Recipe.ID) throws -> RecipeTechniques {
    try database.read { try RecipeTechniques.Request(recipeId: id).fetch($0) }
  }

  @Test func linksARecipeAndATechniqueFromTheSameVideo() throws {
    let source = try technique()
    let hybrid = try recipe("Riz au four", website: source.url)
    _ = try recipe("Autre", website: "https://example.com")
    try add(source)
    try database.write { db in
      try RecipeTechnique.linkAll(from: source.url, in: db)
      try RecipeTechnique.linkAll(from: source.url, in: db)
      try RecipeTechnique.linkAll(from: nil, in: db)
    }
    let links = try database.read { try RecipeTechnique.fetchAll($0) }
    #expect(links.map(\.recipeId) == [hybrid])
    #expect(try techniques(for: hybrid).entries.map(\.isLinked) == [true])

    try database.write { try RecipeTechnique.unlink(hybrid, links[0].techniqueId, in: $0) }
    #expect(try techniques(for: hybrid).entries.isEmpty)
  }

  @Test(arguments: [
    ("Dîner", "2 filets de saumon", true),
    ("Dîner", "400 g de Saumons frais", true),
    ("Saumon grillé", "1 citron", true),
    ("Dîner", "500 ml de fumet de saumon", false),
    ("Dîner", "1 poulet", false),
  ])
  func suggestsTechniquesForIngredients(name: String, ingredient: String, isSuggested: Bool) throws {
    try add(technique())
    let found = try techniques(for: recipe(name, ingredient))
    #expect(found.entries.map(\.tag) == (isSuggested ? ["saumon"] : []))
    #expect(found.entries.allSatisfy { !$0.isLinked })
    #expect(found.byIngredient.count == (isSuggested && ingredient != "1 citron" ? 1 : 0))
  }

  // MARK: - Finding and deleting

  @Test(arguments: [
    ("croustillante", 1), ("POELE", 1), ("retourner filet", 1), ("saumon spatule", 1),
    ("poulet", 0),
  ])
  func searches(text: String, count: Int) throws {
    try add(technique())
    #expect(try database.read { try Technique.matching(text).fetchCount($0) } == count)
    // The recipe list doesn't find them.
    #expect(try database.read { try Recipe.matching(text).fetchCount($0) } == 0)
  }

  @Test func deletingATechniqueKeepsItsRecipes() throws {
    let id = try recipe("Saumon", "Saumon")
    try add(technique())
    try database.write { db in
      let technique = try #require(try Technique.fetchOne(db))
      try RecipeTechnique.link(id, technique.id, in: db)
      try Technique.find(technique.id).delete().execute(db)
    }
    let counts = try database.read { db in
      [
        try TechniqueItem.fetchCount(db), try TechniqueSource.fetchCount(db),
        try RecipeTechnique.fetchCount(db), try Recipe.fetchCount(db),
      ]
    }
    #expect(counts == [0, 0, 0, 1])
  }

  /// iCloud can deliver rows without some of their fields.
  @Test func readsRowsMadeOfDefaults() throws {
    let recipeId = try recipe("Soupe")
    let id = UUID()
    let key = id.uuidString.lowercased()
    try database.write { db in
      try db.execute(sql: "INSERT INTO techniques (id) VALUES (?)", arguments: [key])
      for table in ["technique_items", "technique_sources"] {
        try db.execute(sql: "INSERT INTO \(table) (techniqueId) VALUES (?)", arguments: [key])
      }
      try db.execute(
        sql: "INSERT INTO recipe_techniques (recipeId, techniqueId) VALUES (?, ?)",
        arguments: [recipeId.uuidString.lowercased(), key])
    }
    let details = try fetchOnly()
    #expect(details.id == id)
    #expect(details.items.count == 1 && details.sources.count == 1)
    #expect(try techniques(for: recipeId).entries.count == 1)
  }
}

extension Array {
  fileprivate var only: Element? { count == 1 ? first : nil }
}
