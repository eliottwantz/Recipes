import Foundation
import Testing

@testable import Recipes

struct MealProgressTests {
  private let now = Date(timeIntervalSinceReferenceDate: 800_000_000)
  private let curry: RecipeDetails
  private let salad: RecipeDetails
  private let dishes: MealDishes

  init() {
    curry = Self.recipe("Curry", "Add the chicken and simmer for 10 minutes.", "Serve the curry.")
    salad = Self.recipe("Salad", "Slice the tomatoes.", "Add the dressing.")
    dishes = MealDishes([curry, salad])
  }

  private static func recipe(_ name: String, _ steps: String...) -> RecipeDetails {
    var details = RecipeDetails.empty
    details.recipe.name = name
    details.instructions = steps.enumerated().map {
      RecipeInstruction(id: UUID(), recipeId: details.id, position: $0, text: $1)
    }
    return details
  }

  private func at(_ minutes: Double) -> Date { now.addingTimeInterval(minutes * 60) }

  private func started() -> MealPlan {
    var plan = MealPlan(recipeIds: [curry.id, salad.id], readyAt: now)
    plan.start(dishes, isEarly: false, at: now)
    return plan
  }

  private func timer(_ recipe: RecipeDetails, step: Int = 0, endsAt minutes: Double) -> CookingTimer {
    CookingTimer(
      id: UUID(), recipeId: recipe.id, instructionStep: step, endDate: at(minutes),
      durationSeconds: 600)
  }

  private func shown(_ plan: MealPlan, _ timers: [CookingTimer] = [], at minutes: Double) -> String {
    switch plan.moment(dishes, timers: timers, at: at(minutes)) {
    case .task(let task): "\(task.recipeName) \(task.step ?? -1)"
    case .rest(let until, let next):
      "rest until \(Int((until.timeIntervalSince(now) / 60).rounded())), then \(next.map { "\($0.recipeName) \($0.step ?? -1)" } ?? "ready")"
    case .finished: "finished"
    }
  }

  @Test func goesFromDishToDish() {
    var plan = started()
    #expect(shown(plan, at: 0) == "Curry 0")
    let simmer = timer(curry, endsAt: 12)
    plan.finish(dishes, waiting: 600, hasTimer: true, timers: [], at: at(2))
    // The salad is only made at the end, while the curry simmers.
    #expect(shown(plan, [simmer], at: 2) == "rest until 6, then Salad 0")
    plan.settle(dishes, timers: [simmer], at: at(4))
    #expect(plan.current == nil)
    plan.settle(dishes, timers: [simmer], at: at(6))
    #expect(shown(plan, [simmer], at: 6) == "Salad 0")
  }

  @Test func finishesTheStepBeforeADishWhoseTimerEnded() {
    var plan = started()
    plan.finish(dishes, waiting: 600, hasTimer: true, timers: [], at: now)
    let simmer = timer(curry, endsAt: 10)
    plan.begin(.init(recipeId: salad.id, stepId: salad.instructions[0].id), at: at(7))
    // It rings, and the salad stays.
    plan.settle(dishes, timers: [simmer], at: at(11))
    #expect(shown(plan, [simmer], at: 11) == "Salad 0")
    plan.finish(dishes, timers: [simmer], at: at(12))
    #expect(shown(plan, [simmer], at: 12) == "Curry 1")
    #expect(plan.waits.isEmpty)
  }

  @Test func followsItsTimer() {
    var plan = started()
    plan.finish(dishes, waiting: 600, hasTimer: true, timers: [], at: now)
    // Not in the database yet.
    #expect(plan.waitEnd(of: curry.id, timers: [], at: now) == at(10))
    // Made longer.
    #expect(plan.waitEnd(of: curry.id, timers: [timer(curry, endsAt: 15)], at: at(1)) == at(15))
    // Stopped, because it's done.
    #expect(shown(plan, at: 4) == "Curry 1")
  }

  @Test func worksWithoutATimer() {
    var plan = started()
    plan.finish(dishes, waiting: 600, timers: [], at: now)
    #expect(plan.waitEnd(of: curry.id, timers: [], at: at(4)) == at(10))
    #expect(shown(plan, at: 10) == "Curry 1")
  }

  @Test func movesWhenTheCookIsLateOrEarly() {
    var plan = started()
    let ready = plan.forecast(dishes, timers: [], at: now).readyAt
    #expect(ready > at(12))
    // Still at the first step long after.
    #expect(plan.forecast(dishes, timers: [], at: at(30)).readyAt > at(30))
    // Without a chosen time, it's ready sooner.
    plan.finish(dishes, waiting: 300, timers: [], at: now)
    #expect(plan.forecast(dishes, timers: [], at: now).readyAt < ready)
    // A chosen time stays, unless it's too late for it.
    plan.isFlexible = false
    plan.readyAt = at(60)
    #expect(plan.forecast(dishes, timers: [], at: now).readyAt == at(60))
    #expect(plan.forecast(dishes, timers: [], at: at(80)).readyAt > at(80))
  }

  @Test func goesBack() {
    var plan = started()
    let first = plan.current
    plan.finish(dishes, waiting: 600, timers: [], at: now)
    plan.goBack(at: at(1))
    #expect(plan.current == first)
    #expect(plan.done.isEmpty)
    #expect(plan.waits.isEmpty)
    plan.goBack(at: at(1))
    #expect(plan.current == first)
  }

  @Test func waitsForTheLastDish() {
    let roast = Self.recipe("Roast", "Roast for 1 hour.")
    let dishes = MealDishes([roast])
    var plan = MealPlan(recipeIds: [roast.id], readyAt: now)
    plan.start(dishes, isEarly: false, at: now)
    plan.finish(dishes, waiting: 3600, timers: [], at: now)
    #expect(plan.moment(dishes, timers: [], at: at(5)) == .rest(until: at(60), next: nil))
    #expect(plan.moment(dishes, timers: [], at: at(60)) == .finished)
  }

  /// Whatever the recipes, each step comes once, and in the order of its recipe.
  @Test(arguments: [1, 2, 3, 4])
  func leadsThroughEveryStep(count: Int) {
    let recipes = Array(SampleRecipes.all.prefix(count))
    let dishes = MealDishes(recipes)
    var plan = MealPlan(recipeIds: recipes.map(\.id), readyAt: now)
    plan.start(dishes, isEarly: false, at: now)
    var time = now
    for _ in 0..<500 {
      switch plan.moment(dishes, timers: [], at: time) {
      case .task(let task):
        time += TimeInterval(task.handsOn * 60)
        let wait = task.needsAttention ? nil : task.timerSeconds
        plan.finish(dishes, waiting: wait, timers: [], at: time)
      case .rest(let until, _):
        #expect(until > time)
        time = until
        plan.settle(dishes, timers: [], at: time)
      case .finished: break
      }
    }
    #expect(plan.moment(dishes, timers: [], at: time) == .finished)
    #expect(Set(plan.done).count == plan.done.count)
    for recipe in recipes {
      let steps = plan.done.filter { $0.recipeId == recipe.id }.compactMap(\.stepId)
      #expect(steps == recipe.instructions.map(\.id))
    }
    // About as long as planned. A dish that's done cooking goes first, which can delay another.
    let minutes = Int(time.timeIntervalSince(now) / 60)
    #expect(abs(minutes - MealPlan.minutes(for: recipes)) <= 8)
  }

  @Test func survivesARestart() throws {
    var plan = started()
    plan.finish(dishes, waiting: 600, timers: [], at: now)
    let data = try JSONEncoder().encode(plan)
    #expect(try JSONDecoder().decode(MealPlan.self, from: data) == plan)
  }
}
