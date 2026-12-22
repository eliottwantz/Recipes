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

  var recipeIds: [Recipe.ID]
  var readyAt: Date
  var done: Set<TaskID> = []
  var hasReminders = false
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

  var end: Date { start.addingTimeInterval(TimeInterval(minutes * 60)) }
}

extension MealPlan {
  /// When to start each step, so that every recipe is done by the time chosen and the cook only
  /// has their hands on one thing at a time.
  ///
  /// It works backward from the end. A step that would need the cook while they're busy moves
  /// earlier, and its dish then waits a little.
  static func timeline(of recipes: [RecipeDetails], readyAt: Date) -> [MealTask] {
    // Minutes before everything is ready.
    struct Remaining {
      let recipe: RecipeDetails
      var work: [Work]
      var end = 0
    }
    var remaining = recipes.map { Remaining(recipe: $0, work: Work.all(for: $0)) }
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
      let step = work.step.map { recipe.instructions[$0] }
      tasks.append(
        MealTask(
          id: TaskID(recipeId: recipe.id, stepId: step?.id), recipeName: recipe.recipe.name,
          step: work.step, text: step?.text ?? "",
          start: readyAt.addingTimeInterval(TimeInterval(-start * 60)), minutes: work.minutes))
    }
    // Tasks are placed from the end, so among those that start together the last one comes first.
    return tasks.reversed().enumerated()
      .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
      .map(\.element)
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
private struct Work {
  /// Nil for the preparation.
  let step: Int?
  let minutes: Int
  let handsOn: Int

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
        work.append(Work(step: index, minutes: minutes, handsOn: handsOn))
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
