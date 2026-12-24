import Foundation

/// What a meal asks of the cook right now.
enum MealMoment: Equatable, Sendable {
  case task(MealTask)
  /// Nothing to do for a while. Without a next step, everything is ready after it.
  case rest(until: Date, next: MealTask?)
  case finished
}

/// How the rest of a meal goes, from now.
struct MealForecast: Equatable, Sendable {
  /// What's left after the current step.
  let tasks: [MealTask]
  let readyAt: Date
}

/// Following a meal as it's cooked. The estimates are never exactly right, so what comes next is
/// worked out again each time a step is done.
extension MealPlan {
  /// Short enough to start the next step rather than announce a break.
  private static let shortestBreak: TimeInterval = 60
  /// A timer that was just started may not be in the database yet.
  private static let timerDelay: TimeInterval = 5

  // MARK: - What the cook did

  /// As soon as possible when there isn't time for more.
  mutating func setReady(
    at date: Date, _ dishes: MealDishes, timers: [CookingTimer] = [], now: Date = .now
  ) {
    readyAt = date
    isFlexible = false
    isFlexible = forecast(dishes, timers: timers, at: now).readyAt > date
  }

  /// - Parameter isEarly: Whether it's well before it had to start, so it's ready earlier too.
  mutating func start(_ dishes: MealDishes, isEarly: Bool, at now: Date = .now) {
    if isEarly { isFlexible = true }
    startedAt = now
    hasReminder = false
    done = []
    waits = [:]
    current = dishes.timeline(readyAt: readyAt).first?.id
    currentSince = now
  }

  /// Done with the current step, which may go on cooking by itself.
  mutating func finish(
    _ dishes: MealDishes, waiting seconds: Int? = nil, hasTimer: Bool = false,
    timers: [CookingTimer], at now: Date = .now
  ) {
    guard let task = currentTask(in: dishes) else { return }
    let recipeId = task.id.recipeId
    done.append(task.id)
    current = nil
    if let step = task.step {
      if let seconds {
        waits[recipeId] = Wait(
          step: step, start: now, until: now.addingTimeInterval(TimeInterval(seconds)),
          hasTimer: hasTimer)
      } else if !task.needsAttention,
        let end = Self.end(of: timers, for: recipeId, step: step, at: now), end > now
      {
        // Started from the text of the step.
        waits[recipeId] = Wait(step: step, start: now, until: end, hasTimer: true)
      }
    }
    settle(dishes, timers: timers, at: now)
  }

  /// Moves on once a break is over.
  mutating func settle(_ dishes: MealDishes, timers: [CookingTimer], at now: Date = .now) {
    guard isCooking, currentTask(in: dishes) == nil,
      case .task(let task) = moment(dishes, timers: timers, at: now)
    else { return }
    begin(task.id, at: now)
  }

  /// Without waiting for its time, or for its dish.
  mutating func begin(_ id: TaskID, at now: Date = .now) {
    current = id
    currentSince = now
    waits[id.recipeId] = nil
  }

  mutating func goBack(at now: Date = .now) {
    guard let last = done.popLast() else { return }
    begin(last, at: now)
  }

  // MARK: - What's next

  func currentTask(in dishes: MealDishes) -> MealTask? {
    guard let current, !done.contains(current) else { return nil }
    return dishes.timeline(readyAt: readyAt).first { $0.id == current }
  }

  func moment(_ dishes: MealDishes, timers: [CookingTimer], at now: Date = .now) -> MealMoment {
    if let task = currentTask(in: dishes) { return .task(task) }
    let tasks = forecast(dishes, timers: timers, at: now).tasks
    let ends = dishes.recipes.compactMap { recipe in
      waitEnd(of: recipe.id, timers: timers, at: now).map { (id: recipe.id, end: $0) }
    }
    .sorted { $0.end < $1.end }

    guard let first = tasks.first else {
      guard let end = ends.last?.end, end > now else { return .finished }
      return .rest(until: end, next: nil)
    }
    // A dish that's done cooking goes first, or it burns.
    let waiting = ends.compactMap { wait in
      tasks.first { $0.id.recipeId == wait.id }.map { (task: $0, end: wait.end) }
    }
    if let ready = waiting.first, ready.end <= now { return .task(ready.task) }
    let isWaiting = waiting.contains { $0.task.id == first.id }
    if !isWaiting, first.start.timeIntervalSince(now) <= Self.shortestBreak { return .task(first) }
    if let ready = waiting.first, ready.end < first.start {
      return .rest(until: ready.end, next: ready.task)
    }
    return .rest(until: first.start, next: first)
  }

  /// What's left, as late as it can be for everything to be ready together. When the cook is
  /// late, all of it moves.
  func forecast(_ dishes: MealDishes, timers: [CookingTimer], at now: Date = .now) -> MealForecast {
    let current = currentTask(in: dishes)
    let left = dishes.timeline(
      readyAt: readyAt, without: Set(done + [current?.id].compactMap(\.self)))
    let since = currentSince ?? now
    // When the cook has their hands free.
    let freeAt = max(now, since.addingTimeInterval(TimeInterval((current?.handsOn ?? 0) * 60)))

    // By how much the timeline has to move for each dish.
    let delays = dishes.recipes.compactMap { recipe -> TimeInterval? in
      var end = waitEnd(of: recipe.id, timers: timers, at: now)
      if let current, current.id.recipeId == recipe.id {
        let stepEnd = current.step.flatMap {
          Self.end(of: timers, for: recipe.id, step: $0, at: now)
        }
        end = max(freeAt, stepEnd ?? since.addingTimeInterval(TimeInterval(current.minutes * 60)))
      }
      if let first = left.first(where: { $0.id.recipeId == recipe.id }) {
        return max(end ?? freeAt, freeAt).timeIntervalSince(first.start)
      }
      return end?.timeIntervalSince(readyAt)
    }
    let needed = delays.max() ?? 0
    let delay = isFlexible ? needed : max(0, needed)
    return MealForecast(
      tasks: left.map { $0.moved(by: delay) }, readyAt: readyAt.addingTimeInterval(delay))
  }

  /// When a dish is done cooking by itself, or nil when it isn't. Follows its timer, which can be
  /// paused, made longer or stopped.
  func waitEnd(of recipeId: Recipe.ID, timers: [CookingTimer], at now: Date = .now) -> Date? {
    guard let wait = waits[recipeId] else { return nil }
    if let end = Self.end(of: timers, for: recipeId, step: wait.step, at: now) { return end }
    let wasStopped = wait.hasTimer && now.timeIntervalSince(wait.start) > Self.timerDelay
    return wasStopped ? min(wait.until, now) : wait.until
  }

  /// When the last of a step's timers ends.
  private static func end(
    of timers: [CookingTimer], for recipeId: Recipe.ID, step: Int, at now: Date
  ) -> Date? {
    timers.filter { $0.recipeId == recipeId && $0.instructionStep == step }
      .map { $0.isPaused ? now.addingTimeInterval($0.remainingSeconds(at: now)) : $0.endDate }
      .max()
  }
}

extension MealTask {
  fileprivate func moved(by delay: TimeInterval) -> MealTask {
    MealTask(
      id: id, recipeName: recipeName, step: step, text: text,
      start: start.addingTimeInterval(delay), minutes: minutes, handsOn: handsOn,
      timerSeconds: timerSeconds)
  }
}
