//
//  AppRouter.swift
//  Recipes
//
//  Created by Eliott on 2025-11-05.
//

import SQLiteData
import SwiftUI
import SwiftUINavigation

@MainActor @Observable
final class AppRouter {
  static let shared = AppRouter()

  enum Tab: Hashable {
    case library, cookWith
  }

  var tab = Tab.library
  /// The library's navigation. Links from notifications and timers open recipes there.
  var path: [Route] = []

  /// Its own type, because a list treats links to the type of its selection as selecting a row.
  enum Route: Hashable {
    case recipe(Recipe.ID)
    /// The meal being cooked, see `MealPlanner`.
    case meal
  }

  var destination: Destination?
  private var finishedRecipeId: Recipe.ID?

  @CasePathable
  enum Destination: Equatable {
    case cooking(CookingSession)
    case editRecipe(RecipeDetails)
    case addRecipe(RecipeDetails)
    /// A journal entry, new or saved.
    case journal(JournalEntry)
    case settings
  }

  struct CookingSession: Identifiable, Equatable {
    let id: Recipe.ID
    var currentStep: Int
    /// The amounts chosen on the recipe page.
    var scaleFactor: Double

    init(recipeId: Recipe.ID, currentStep: Int = 0, scaleFactor: Double = 1) {
      self.id = recipeId
      self.currentStep = currentStep
      self.scaleFactor = scaleFactor
    }
  }

  private init() {}

  func popToRoot() {
    path = []
  }

  func navigateToRecipe(_ recipeId: Recipe.ID, cookingStep: Int? = nil) {
    @Dependency(\.defaultDatabase) var database
    let recipeExists = withErrorReporting {
      let recipeId = try database.read { db in
        try Recipe.where { $0.id.eq(recipeId) }.select(\.id).fetchOne(db)
      }
      return recipeId != nil
    }

    guard let recipeExists else { return }
    guard recipeExists else {
      TimerManager.shared.cancelTimers(for: recipeId)
      return
    }

    destination = nil
    tab = .library
    path = [.recipe(recipeId)]

    if let step = cookingStep {
      openCookingScreen(for: recipeId, step: step)
    }
  }

  func openMeal() {
    guard MealPlanner.shared.plan != nil else { return }
    destination = nil
    tab = .library
    path = [.meal]
  }

  func openCookingScreen(for recipeId: Recipe.ID, step: Int = 0, scaleFactor: Double = 1) {
    destination = .cooking(
      CookingSession(recipeId: recipeId, currentStep: step, scaleFactor: scaleFactor))
  }

  func closeCookingScreen() {
    destination = nil
  }

  /// Asks how it went once the last step is done, while it's still fresh.
  func finishCooking(_ recipeId: Recipe.ID) {
    finishedRecipeId = recipeId
    destination = nil
  }

  /// The journal waits for the cooking screen to close, or it would stay dark like it.
  func cookingScreenDidClose() {
    guard let recipeId = finishedRecipeId else { return }
    finishedRecipeId = nil
    guard destination == nil else { return }
    destination = .journal(JournalEntry(id: UUID(), recipeId: recipeId))
  }

  @discardableResult
  func handleDeepLink(_ url: URL) -> Bool {
    guard url.scheme == Constants.urlScheme else { return false }

    // Expected format: recipes://recipe/{recipeID}?step={instructionStep}
    guard url.host == "recipe" else { return false }

    let pathComponents = url.pathComponents.filter { $0 != "/" }
    guard let recipeIdString = pathComponents.first,
      let recipeId = UUID(uuidString: recipeIdString)
    else {
      return false
    }

    // Parse optional step parameter
    var cookingStep: Int?
    if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
      let stepString = components.queryItems?.first(where: { $0.name == "step" })?.value,
      let step = Int(stepString)
    {
      cookingStep = step
    }

    navigateToRecipe(recipeId, cookingStep: cookingStep)
    return true
  }
}
