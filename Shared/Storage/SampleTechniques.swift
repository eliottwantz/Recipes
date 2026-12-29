#if DEBUG
  import Foundation
  import SQLiteData

  /// Content for the simulator, previews and tests. It fills every column, so that running the
  /// development app on an iPhone adds them all to the Development iCloud schema.
  enum SampleTechniques {
    static let mushrooms = SchemaTechnique(
      topic: "brown-mushrooms",
      name: "Mushrooms that brown instead of steaming",
      description:
        "Mushrooms are mostly water. They only brown once it has evaporated, which takes heat and room.",
      steps: [
        "Heat the pan before adding any oil.",
        "Spread the mushrooms in a single layer and leave them alone until they release their water.",
        "Stir once the pan is dry, then add butter and salt.",
      ],
      mistakes: ["Crowding the pan", "Salting at the start, which draws the water out"],
      parameters: [
        .init(name: "Heat", value: "Medium-high"),
        .init(name: "Ready when", value: "The sizzling gets louder and the edges are brown"),
      ],
      appliesTo: ["mushrooms"],
      tools: ["Wide frying pan"],
      keywords: ["browning", "vegetables"],
      author: "Ada Example",
      url: "https://example.com/mushrooms")

    static func insertMissing(in db: Database) throws {
      let details = TechniqueDetails(mushrooms)
      guard try Technique.find(details.id).fetchCount(db) == 0 else { return }
      try details.add(to: db)
      if try Recipe.find(SampleRecipes.risotto.id).fetchCount(db) > 0 {
        try RecipeTechnique.link(SampleRecipes.risotto.id, details.id, in: db)
      }
    }
  }
#endif
