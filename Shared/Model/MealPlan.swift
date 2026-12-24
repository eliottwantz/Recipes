import Foundation

/// Several recipes to have ready at the same time.
struct MealPlan: Codable, Equatable, Sendable {
  /// A step of a recipe, or getting its ingredients ready.
  struct TaskID: Codable, Hashable, Sendable {
    let recipeId: Recipe.ID
    /// Nil for the preparation.
    let stepId: RecipeInstruction.ID?

    var text: String { "\(recipeId)/\(stepId?.uuidString ?? "prep")" }
  }

  /// While a dish cooks by itself.
  struct Wait: Codable, Equatable, Sendable {
    /// The step it's for.
    let step: Int
    let start: Date
    let until: Date
    /// Otherwise the user went on without one.
    let hasTimer: Bool
  }

  var recipeIds: [Recipe.ID]
  /// When the user wants to eat. Only counts when they chose it, see `isFlexible`.
  var readyAt: Date
  /// Ready as soon as possible, rather than at a time the user chose.
  var isFlexible = true
  /// Whether to say when it's time to start.
  var hasReminder = false

  /// Nil until the cooking starts.
  var startedAt: Date?
  /// What's done, in that order.
  var done: [TaskID] = []
  /// What the user is doing. Nil during a break.
  var current: TaskID?
  var currentSince: Date?
  var waits: [Recipe.ID: Wait] = [:]

  var isCooking: Bool { startedAt != nil }

  init(recipeIds: [Recipe.ID], readyAt: Date) {
    self.recipeIds = recipeIds
    self.readyAt = readyAt
  }
}

/// Something to start at a certain time.
struct MealTask: Equatable, Identifiable, Sendable {
  let id: MealPlan.TaskID
  let recipeName: String
  /// The index of the step, or nil for the preparation.
  let step: Int?
  let text: String
  let start: Date
  let minutes: Int
  /// How long it needs the cook, from its start. The rest cooks by itself.
  let handsOn: Int
  /// The step's time, when it has exactly one.
  let timerSeconds: Int?

  /// Whether the cook has to stay with it until the end.
  var needsAttention: Bool { handsOn >= minutes }

  var end: Date { start.addingTimeInterval(TimeInterval(minutes * 60)) }
}

/// The dishes of a meal, with how long their steps take.
struct MealDishes: Sendable {
  let recipes: [RecipeDetails]
  private let work: [[Work]]

  init(_ recipes: [RecipeDetails]) {
    self.recipes = recipes
    work = recipes.map(Work.all)
  }

  subscript(id: Recipe.ID) -> RecipeDetails? { recipes.first { $0.id == id } }

  /// When to start each step, so that every recipe is done by the time chosen and the cook only
  /// has their hands on one thing at a time.
  ///
  /// It works backward from the end. A step that would need the cook while they're busy moves
  /// earlier, and its dish then waits a little.
  /// - Parameter done: Left out.
  func timeline(readyAt: Date, without done: Set<MealPlan.TaskID> = []) -> [MealTask] {
    // Minutes before everything is ready.
    struct Remaining {
      let recipe: RecipeDetails
      var work: [Work]
      var end = 0
    }
    var remaining = zip(recipes, work).map { recipe, work in
      Remaining(recipe: recipe, work: work.filter { !done.contains($0.id(in: recipe)) })
    }
    var busy: [Range<Int>] = []
    var tasks: [MealTask] = []

    while let index = remaining.indices.filter({ !remaining[$0].work.isEmpty })
      .min(by: { remaining[$0].end < remaining[$1].end })
    {
      let work = remaining[index].work.removeLast()
      var start = remaining[index].end + work.minutes
      // The hands-on part comes first: put it in the oven, then wait.
      while let conflict = busy.first(where: { $0.overlaps((start - work.handsOn)..<start) }) {
        start = conflict.upperBound + work.handsOn
      }
      busy.append((start - work.handsOn)..<start)
      remaining[index].end = start

      let recipe = remaining[index].recipe
      tasks.append(
        MealTask(
          id: work.id(in: recipe), recipeName: recipe.recipe.name, step: work.step,
          text: work.step.map { recipe.instructions[$0].text } ?? "",
          start: readyAt.addingTimeInterval(TimeInterval(-start * 60)), minutes: work.minutes,
          handsOn: work.handsOn, timerSeconds: work.timerSeconds))
    }
    // Tasks are placed from the end, so among those that start together the last one comes first.
    return tasks.reversed().enumerated()
      .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
      .map(\.element)
  }
}

extension MealPlan {
  static func timeline(of recipes: [RecipeDetails], readyAt: Date) -> [MealTask] {
    MealDishes(recipes).timeline(readyAt: readyAt)
  }

  /// When it's ready if it starts now. To the next five minutes, which reads better than 19:03.
  static func readyDate(adding minutes: Int, to now: Date = .now) -> Date {
    let end = now.addingTimeInterval(TimeInterval(minutes * 60)).timeIntervalSinceReferenceDate
    return Date(timeIntervalSinceReferenceDate: (end / 300).rounded(.up) * 300)
  }

  /// How long everything takes, from the first step.
  static func minutes(for recipes: [RecipeDetails]) -> Int {
    let end = Date(timeIntervalSinceReferenceDate: 0)
    let start = timeline(of: recipes, readyAt: end).first?.start ?? end
    return Int((end.timeIntervalSince(start) / 60).rounded())
  }
}

/// How long a step takes, and how much of that needs the cook.
private struct Work: Sendable {
  /// Nil for the preparation.
  let step: Int?
  let minutes: Int
  let handsOn: Int
  var timerSeconds: Int?

  func id(in recipe: RecipeDetails) -> MealPlan.TaskID {
    .init(recipeId: recipe.id, stepId: step.map { recipe.instructions[$0].id })
  }

  /// The recipe's steps in order. Those that don't say how long they take share what's left of
  /// the recipe's own times.
  static func all(for recipe: RecipeDetails) -> [Work] {
    let texts = recipe.instructions.map(\.text)
    let timed = texts.map { text -> Int? in
      // Better a dish that waits than one that's late.
      let seconds = text.detectTimes().map(\.longestSeconds).reduce(0, +)
      return seconds > 0 ? max(1, Int((Double(seconds) / 60).rounded(.up))) : nil
    }
    let untimedCount = timed.count { $0 == nil }
    let total = recipe.recipe.totalTimeMinutes
    var preparation = 0
    var untimed = 3
    if total > 0 {
      let left = max(0, total - timed.compactMap(\.self).reduce(0, +))
      preparation = max(0, min(recipe.recipe.prepTimeMinutes, left - untimedCount * 2))
      if untimedCount > 0 { untimed = max(2, (left - preparation) / untimedCount) }
    }

    var work: [Work] = []
    if preparation > 0 || texts.isEmpty {
      let minutes = preparation > 0 ? preparation : max(total, 10)
      work.append(Work(step: nil, minutes: minutes, handsOn: minutes))
    }
    for (index, text) in texts.enumerated() {
      if let minutes = timed[index] {
        let handsOn = text.contains(needsAttention) ? minutes : min(minutes, 2)
        let times = text.detectTimes()
        work.append(
          Work(
            step: index, minutes: minutes, handsOn: handsOn,
            timerSeconds: times.count == 1 ? times[0].totalSeconds : nil))
      } else {
        // A long step without a time is mostly waiting, such as chilling.
        work.append(Work(step: index, minutes: untimed, handsOn: min(untimed, 10)))
      }
    }
    return work
  }

  /// Things that can't be left alone.
  private static var needsAttention: Regex<Substring> {
    /\b(?:stir(?:ring)?|saut[eé](?:ing)?|fry(?:ing)?|whisk(?:ing)?|knead(?:ing)?|beat(?:ing)?|toss(?:ing)?|sear(?:ing)?|constantly|remue[rz]?|remuant|fouette[rz]?|p[eé]tri[rst]*|saisi[rs]*|revenir|dorer|m[eé]lange[rz]?|battre)\b/
      .ignoresCase()
  }
}
