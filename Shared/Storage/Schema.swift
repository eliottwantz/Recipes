import Foundation
import SQLiteData

// MARK: - Synced with iCloud

@Table("recipes")
struct Recipe: Identifiable, Hashable, Sendable {
  let id: UUID
  var name = ""
  var summary: String?
  var author: String?
  var category: String?
  var cuisine: String?
  /// Separated by commas, like in schema.org.
  var keywords: String?
  var website: String?
  /// What the recipe makes when that isn't simply servings, such as "24 cookies".
  var yield: String?
  /// 0 when unknown, like both times.
  var servings = 0
  var prepTimeMinutes = 0
  var cookTimeMinutes = 0
  @Column(as: Nutrition?.JSONRepresentation.self)
  var nutrition: Nutrition?
  /// Written by the user. Imports never fill them in.
  var notes: String?
  var createdAt: Date = .now
  var updatedAt: Date = .now
}

@Table("recipe_ingredients")
struct RecipeIngredient: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var position = 0
  var text = ""
}

@Table("recipe_instructions")
struct RecipeInstruction: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var position = 0
  /// The part of the recipe this step belongs to, such as "For the sauce".
  var section: String?
  var text = ""
}

@Table("recipe_photos")
struct RecipePhoto: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var position = 0
  /// Enough for the recipe list, which would be slow if it loaded full-size photos.
  var thumbnailData = Data()
  var photoData = Data()
}

/// One time the recipe was cooked, and what the user thought of it.
@Table("recipe_journal_entries")
struct JournalEntry: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var cookedAt: Date = .now
  /// From 1 to 5, or 0 without one.
  var rating = 0
  var note = ""
  /// Empty without a photo, like the thumbnail.
  var thumbnailData = Data()
  var photoData = Data()
}

/// A recipe as it was before the user first changed it.
@Table("recipe_originals")
struct RecipeOriginal: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var createdAt: Date = .now
  /// A `RecipeVersion` as JSON. A text, so that one that can't be read doesn't fail the query.
  var content = ""
}

/// How to do something well, whatever the recipe. Has no ingredients or servings.
@Table("techniques")
struct Technique: Identifiable, Hashable, Sendable {
  /// Derives from the topic: see `Technique.id(forTopic:)`.
  let id: UUID
  /// A slug such as "cuire-saumon-poele". Everything on the same topic is merged.
  var topic = ""
  /// The outcome, such as "Crisp-skinned salmon".
  var name = ""
  /// The principle behind it.
  var summary: String?
  /// The ingredients and dishes it's for. Separated by commas, like the tools and keywords.
  var appliesTo: String?
  var tools: String?
  var keywords: String?
  var createdAt: Date = .now
  var updatedAt: Date = .now
}

/// A step, a mistake to avoid or a parameter of a technique.
@Table("technique_items")
struct TechniqueItem: Identifiable, Hashable, Sendable {
  enum Kind: String {
    case step, mistake, parameter
  }

  let id: UUID
  var techniqueId: Technique.ID
  var position = 0
  /// A `Kind`. A text, so that one from a newer version doesn't fail the query.
  var kind = ""
  /// What a parameter is about, such as "Core temperature".
  var label: String?
  var text = ""
}

/// A video or page that teaches a technique.
@Table("technique_sources")
struct TechniqueSource: Identifiable, Hashable, Sendable {
  let id: UUID
  var techniqueId: Technique.ID
  var url: String?
  var author: String?
  var createdAt: Date = .now
  /// All that this source said, as a schema.org HowTo in JSON, since merging only keeps the steps
  /// of the first one.
  var content = ""
}

/// Links a recipe and a technique it uses.
@Table("recipe_techniques")
struct RecipeTechnique: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var techniqueId: Technique.ID
}

// MARK: - Only on this device

/// A running timer. Alarms belong to one device, so these are never synced.
@Table("cooking_timers")
struct CookingTimer: Identifiable, Hashable, Sendable {
  let id: UUID
  var recipeId: Recipe.ID
  var recipeName = ""
  var instructionStep: Int?
  var endDate: Date = .now
  /// The length it was started with, or 0 for timers from before it was stored.
  var durationSeconds = 0
  /// What was left when it was paused, or nil while it runs.
  var pausedRemainingSeconds: Int?
  /// Which of the times in the step it's for, from 0, or nil when the user chose another duration.
  var stepTime: Int?
}

extension CookingTimer {
  var isPaused: Bool { pausedRemainingSeconds != nil }

  func hasEnded(at date: Date) -> Bool { !isPaused && endDate <= date }

  func remainingSeconds(at date: Date) -> Double {
    pausedRemainingSeconds.map(Double.init) ?? Swift.max(endDate.timeIntervalSince(date), 0)
  }

  /// The timers for times in a step, by which of its times they're for. Ended ones are left out.
  static func countingDown(
    _ timers: [CookingTimer], in recipeId: Recipe.ID, step: Int, at date: Date
  ) -> [Int: CookingTimer] {
    var result: [Int: CookingTimer] = [:]
    for timer in timers
    where timer.recipeId == recipeId && timer.instructionStep == step && !timer.hasEnded(at: date) {
      // The next one to end, when there are several for the same time.
      if let time = timer.stepTime, result[time] == nil { result[time] = timer }
    }
    return result
  }

  /// Remembers what was left when its alarm was paused: `remaining`, or else what's left now.
  static func notePaused(_ id: ID, remaining: Int? = nil, in db: Database) throws {
    guard let timer = try find(id).fetchOne(db), !timer.isPaused else { return }
    let remaining = remaining ?? Int(timer.remainingSeconds(at: .now).rounded())
    try find(id).update { $0.pausedRemainingSeconds = #bind(remaining) }.execute(db)
  }

  static func noteResumed(_ id: ID, in db: Database) throws {
    guard let remaining = try find(id).fetchOne(db)?.pausedRemainingSeconds else { return }
    let endDate = Date.now.addingTimeInterval(TimeInterval(remaining))
    try find(id).update {
      $0.pausedRemainingSeconds = #bind(nil)
      $0.endDate = #bind(endDate)
    }
    .execute(db)
  }

  /// How much is left, from 1 when it starts to 0 when it ends.
  func fractionRemaining(at date: Date) -> Double {
    guard durationSeconds > 0 else { return hasEnded(at: date) ? 0 : 1 }
    return Swift.min(remainingSeconds(at: date) / Double(durationSeconds), 1)
  }
}

extension JournalEntry {
  /// What the user wrote, without the spaces around it.
  var trimmedNote: String { note.trimmingCharacters(in: .whitespacesAndNewlines) }

  static func newestFirst(for recipeId: Recipe.ID) -> SelectOf<JournalEntry> {
    Self.where { $0.recipeId.eq(recipeId) }.order { ($0.cookedAt.desc(), $0.id) }
  }
}

extension Recipe {
  var websiteURL: URL? { website.flatMap(URL.init(webPage:)) }

  var totalTimeMinutes: Int { prepTimeMinutes + cookTimeMinutes }
}

extension TechniqueSource {
  var websiteURL: URL? { url.flatMap(URL.init(webPage:)) }
}

extension Recipe {
  /// Recipes that contain every word of the search, in any text a recipe is known by.
  static func matching(_ search: String) -> Where<Recipe> {
    search.split(whereSeparator: \.isWhitespace).map(String.init)
      .reduce(Recipe.all) { query, word in
        query.where { recipe in
          let inIngredients =
            RecipeIngredient
            .where { $0.recipeId.eq(recipe.id) && $textContains($0.text, word) }
            .exists()
          let texts = #sql(
            """
            concat_ws(char(10), \(recipe.name), \(recipe.author), \(recipe.category), \
            \(recipe.cuisine), \(recipe.keywords))
            """,
            as: String.self
          )
          $textContains(texts, word) || inIngredients
        }
      }
  }
}
