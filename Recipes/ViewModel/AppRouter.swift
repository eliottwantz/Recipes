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
    case library, techniques, cookWith
  }

  var tab = Tab.library
  /// The library's navigation. Links from notifications and timers open recipes there.
  var path: [Route] = []

  /// The navigation of the techniques tab.
  var techniquePath: [Route] = []

  /// Its own type, because a list treats links to the type of its selection as selecting a row.
  enum Route: Hashable {
    case recipe(Recipe.ID)
    case technique(Technique.ID)
    /// The meal being cooked, see `MealPlanner`.
    case meal
  }

  var destination: Destination?
  private var finishedRecipeId: Recipe.ID?
  /// Shown over everything else while it plays.
  var tutorial: Tutorial?
  /// Where to start it once Settings has closed.
  private var tutorialAfterSettings: Tutorial.Page?
  private var tutorialExit = Tutorial.Exit.library
  /// Asks for a link in the library.
  var showsLinkPrompt = false

  @CasePathable
  enum Destination: Equatable {
    case cooking(CookingSession)
    case mealCooking
    case editRecipe(RecipeDetails)
    case addRecipe(RecipeDetails)
    /// A technique to write or edit.
    case technique(TechniqueDetails)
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

    tutorial = nil
    tab = .library
    // Its steps are in the meal's.
    if cookingStep != nil, let plan = MealPlanner.shared.plan, plan.isCooking,
      plan.recipeIds.contains(recipeId)
    {
      return openMealCooking()
    }
    destination = nil
    path = [.recipe(recipeId)]

    if let step = cookingStep {
      openCookingScreen(for: recipeId, step: step)
    }
  }

  func navigateToTechnique(_ id: Technique.ID) {
    tutorial = nil
    destination = nil
    tab = .techniques
    techniquePath = [.technique(id)]
  }

  func openMeal() {
    guard let plan = MealPlanner.shared.plan else { return }
    tutorial = nil
    tab = .library
    if plan.isCooking { return openMealCooking() }
    destination = nil
    path = [.meal]
  }

  func openMealCooking() {
    destination = .mealCooking
  }

  func endMeal() {
    MealPlanner.shared.end()
    destination = nil
    path.removeAll { $0 == .meal }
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
    CookTogetherTip.noteCooked(recipeId)
  }

  /// The journal waits for the cooking screen to close, or it would stay dark like it.
  func cookingScreenDidClose() {
    guard let recipeId = finishedRecipeId else { return }
    finishedRecipeId = nil
    guard destination == nil else { return }
    destination = .journal(JournalEntry(id: UUID(), recipeId: recipeId))
  }

  // MARK: - Tutorial

  /// Welcomes new users. Whoever already has recipes knows the app.
  func startOnboardingIfNeeded(defaults: UserDefaults = .standard) {
    guard !defaults.bool(forKey: Tutorial.isDoneKey), tutorial == nil, destination == nil,
      path.isEmpty
    else { return }
    @Dependency(\.defaultDatabase) var database
    withErrorReporting {
      let hasRecipes = try database.read { try Tutorial.hasRecipes(in: $0) }
      guard !hasRecipes else { return defaults.set(true, forKey: Tutorial.isDoneKey) }
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { tutorial = Tutorial(startingAt: .welcome) }
    }
  }

  /// Without the welcome, for whoever wants to see it again.
  func playTutorial(startingAt page: Tutorial.Page = .library) {
    guard destination == nil else {
      // Only one screen can be presented at a time.
      tutorialAfterSettings = page
      destination = nil
      return
    }
    tutorial = Tutorial(startingAt: page)
  }

  func settingsDidClose() {
    guard let page = tutorialAfterSettings else { return }
    tutorialAfterSettings = nil
    playTutorial(startingAt: page)
  }

  func closeTutorial(to exit: Tutorial.Exit = .library) {
    tutorialExit = exit
    tutorial = nil
  }

  func tutorialDidClose() {
    UserDefaults.standard.set(true, forKey: Tutorial.isDoneKey)
    TimerManager.shared.cancelTimers(for: Tutorial.practiceRecipe.id)
    let exit = tutorialExit
    tutorialExit = .library
    guard exit != .library, destination == nil else { return }
    tab = .library
    path = []
    switch exit {
    case .library: break
    case .addFromLink: showsLinkPrompt = true
    case .writeRecipe: destination = .addRecipe(.empty)
    }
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
