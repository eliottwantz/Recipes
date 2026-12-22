import Foundation
import Testing

@testable import Recipes

struct MealPlanTests {
  private let end = Date(timeIntervalSinceReferenceDate: 800_000_000)

  private func recipe(_ name: String, prep: Int = 0, cook: Int = 0, _ steps: String...) -> RecipeDetails {
    var details = RecipeDetails.empty
    details.recipe.name = name
    details.recipe.prepTimeMinutes = prep
    details.recipe.cookTimeMinutes = cook
    details.instructions = steps.enumerated().map {
      RecipeInstruction(id: UUID(), recipeId: details.id, position: $0, text: $1)
    }
    return details
  }

  /// "name step: minutes before the end".
  private func timeline(_ recipes: RecipeDetails...) -> [String] {
    MealPlan.timeline(of: recipes, readyAt: end).map {
      "\($0.recipeName) \($0.step.map(String.init) ?? "prep"): \(Int(end.timeIntervalSince($0.start) / 60))"
    }
  }

  @Test func endsWhenTheMealIsReady() {
    let roast = recipe("Roast", "Season it.", "Roast for 1 hour.")
    #expect(timeline(roast) == ["Roast 0: 63", "Roast 1: 60"])
  }

  @Test func cooksOtherDishesWhileOneIsInTheOven() {
    let roast = recipe("Roast", "Roast for 1 hour.")
    let rice = recipe("Rice", "Simmer for 12 minutes.")
    #expect(timeline(roast, rice) == ["Roast 0: 60", "Rice 0: 12"])
  }

  @Test func keepsTheCookOnOneThingAtATime() {
    let eggs = recipe("Eggs", "Whisk for 5 minutes.")
    let sauce = recipe("Sauce", "Stir constantly for 5 minutes.")
    #expect(timeline(eggs, sauce) == ["Sauce 0: 10", "Eggs 0: 5"])
  }

  @Test func sharesTheRecipesTimesBetweenItsSteps() {
    let stew = recipe("Stew", prep: 10, cook: 40, "Brown the meat.", "Simmer for 30 minutes.")
    // 10 minutes of preparation, and the 10 that are left for the other step.
    #expect(timeline(stew) == ["Stew prep: 50", "Stew 0: 40", "Stew 1: 30"])
  }

  @Test(arguments: [2, 3, 4])
  func neverOverlapsHandsOnWork(count: Int) {
    let recipes = Array(SampleRecipes.all.prefix(count))
    let tasks = MealPlan.timeline(of: recipes, readyAt: end)
    #expect(tasks.count >= recipes.map(\.instructions.count).reduce(0, +))
    #expect(tasks.allSatisfy { $0.end <= end })
    #expect(tasks.map(\.start) == tasks.map(\.start).sorted())
    // At least two minutes of work each, so no two start together.
    #expect(Set(tasks.map(\.start)).count == tasks.count)
    for recipe in recipes {
      let own = tasks.filter { $0.id.recipeId == recipe.id }
      #expect(own.compactMap(\.step) == Array(recipe.instructions.indices))
      for (task, next) in zip(own, own.dropFirst()) { #expect(task.end <= next.start) }
    }
  }

  @Test(arguments: ["Bake for 8 to 10 minutes.", "Cuire 8 à 10 min.", "Bake 8–10 minutes."])
  func countsTheEndOfARange(step: String) {
    #expect(timeline(recipe("Pie", step)) == ["Pie 0: 10"])
  }

  @Test func handlesRecipesWithoutSteps() {
    #expect(timeline(recipe("Salad", prep: 15)) == ["Salad prep: 15"])
    #expect(timeline() == [])
    #expect(MealPlan.minutes(for: []) == 0)
  }

  @Test func roundsTheTimeItsReady() {
    let now = Date(timeIntervalSinceReferenceDate: 300 * 1000 + 60)
    #expect(MealPlan.readyDate(adding: 10, to: now).timeIntervalSinceReferenceDate == 300 * 1003)
  }
}
