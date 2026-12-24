import Foundation
import SQLiteData
import SwiftUI

/// The welcome and the tutorial: a practice recipe, added and cooked on the app's real screens.
///
/// The recipe is never saved. The screens that show it find this in their environment, and report
/// what the user does. Each lesson waits for the user to do the thing, or to skip it. Only the
/// control it's about works meanwhile, see `tutorialTarget` and `disabledInTutorial`.
@MainActor @Observable
final class Tutorial: Identifiable {
  enum Page {
    case welcome, units, invitation
    case library, recipe, cooking
    case finished, addRecipe
  }

  enum Lesson: Equatable {
    case addRecipe, fillIn, saveRecipe, openRecipe
    case servings, startCooking
    case timer, timerRefused, timerRuns, timerRings
    case handsFree, sayNext, voiceRefused
    /// What's left to do in a step after something was skipped.
    case nextStep
    case lastStep
  }

  /// What the user wants to do once it's closed.
  enum Exit {
    case library, addFromLink, writeRecipe
  }

  private(set) var page: Page
  private(set) var lesson = Lesson.addRecipe
  let recipe = Tutorial.practiceRecipe
  /// What's in the form, which starts out empty.
  var draft = RecipeDetails(recipe: Recipe(id: Tutorial.practiceRecipe.id))
  var showsForm = false
  private(set) var isFillingIn = false
  /// The part of the form being filled in.
  private(set) var filledPart: RecipeEditFormView.Part?
  /// Whether the practice recipe is in the library.
  private(set) var hasAddedRecipe = false
  var scaleFactor = 1.0
  var currentStep = 0

  /// - Parameter page: `.welcome` the first time, and `.library` to play the tutorial again.
  init(startingAt page: Page) {
    self.page = page
  }

  func show(_ page: Page) {
    withAnimation(.smooth) { self.page = page }
  }

  // MARK: - What the user did

  func writeRecipe() {
    showsForm = true
    teach(.fillIn)
  }

  /// Fills in the form from top to bottom, slowly enough to follow.
  func fillIn(pace: Duration = .milliseconds(350)) async {
    guard lesson == .fillIn, !isFillingIn else { return }
    isFillingIn = true
    defer { isFillingIn = false }
    func pause() async { try? await Task.sleep(for: pace) }

    withAnimation { draft.recipe = recipe.recipe }
    await pause()
    await pause()
    filledPart = .ingredients
    for ingredient in recipe.ingredients {
      withAnimation { draft.ingredients.append(ingredient) }
      await pause()
    }
    filledPart = .instructions
    for instruction in recipe.instructions {
      withAnimation { draft.instructions.append(instruction) }
      await pause()
    }
    // Unless it was skipped meanwhile.
    if lesson == .fillIn { teach(.saveRecipe) }
  }

  /// The recipe appears once the form is out of the way.
  func saveRecipe() {
    if showsForm { showsForm = false } else { formDidClose() }
  }

  func formDidClose() {
    // Together: a card that appears between two animations would miss the change of lesson.
    withAnimation(.smooth) {
      lesson = .openRecipe
      hasAddedRecipe = true
    }
  }

  func openRecipe() {
    teach(.servings)
    show(.recipe)
  }

  func scaled(to scaleFactor: Double) {
    if lesson == .servings, scaleFactor >= 2 { teach(.startCooking) }
  }

  func startCooking() {
    teach(.timer)
    show(.cooking)
  }

  func timersChanged(isRunning: Bool) {
    switch lesson {
    case .timer, .timerRefused:
      if isRunning { teach(.timerRuns) }
    // Stopped before moving on.
    case .timerRuns:
      if !isRunning { teach(.nextStep) }
    case .timerRings:
      if !isRunning { teach(.handsFree) }
    default: break
    }
  }

  func timerFailed() {
    if lesson == .timer { teach(.timerRefused) }
  }

  func stepChanged(to step: Int, isTimerRunning: Bool) {
    guard step > 0 else { return }
    if step >= recipe.instructions.count - 1 {
      teach(.lastStep)
    } else if [.timer, .timerRefused, .timerRuns, .nextStep].contains(lesson) {
      teach(isTimerRunning ? .timerRings : .handsFree)
    }
  }

  func voiceStarted() {
    if lesson == .handsFree { teach(.sayNext) }
  }

  func voiceFailed() {
    if lesson == .handsFree { teach(.voiceRefused) }
  }

  func skipLesson() {
    switch lesson {
    case .addRecipe, .fillIn, .saveRecipe: saveRecipe()
    case .openRecipe: openRecipe()
    // The next lesson says that it's for 4.
    case .servings: withAnimation(.snappy) { scaleFactor = 2 }
    case .startCooking: startCooking()
    case .timer, .handsFree, .sayNext: teach(.nextStep)
    case .timerRings:
      TimerManager.shared.cancelTimers(for: recipe.id)
      teach(.handsFree)
    case .timerRefused, .timerRuns, .voiceRefused, .nextStep:
      withAnimation { currentStep += 1 }
    case .lastStep: show(.finished)
    }
  }

  private func teach(_ lesson: Lesson) {
    withAnimation(.snappy) { self.lesson = lesson }
  }

  // MARK: - The first time

  static let isDoneKey = "isOnboardingDone"

  static func hasRecipes(in db: Database) throws -> Bool {
    #if DEBUG
      // They're added to every new library.
      let samples = SampleRecipes.all.map(\.id)
      return try Recipe.where { !$0.id.in(samples) }.fetchCount(db) > 0
    #else
      return try Recipe.fetchCount(db) > 0
    #endif
  }

  /// Garlic toast, in the app's language.
  static var practiceRecipe: RecipeDetails {
    RecipeDetails(
      SchemaRecipe(
        // Always the same, so that its timers can be found again.
        id: UUID(uuidString: "00000000-0000-4000-8000-0000000000FF"),
        name: String(localized: "Garlic Toast"),
        description: String(localized: "Crisp, buttery, and ready in 10 minutes."),
        category: String(localized: "Snack"),
        servings: 2,
        prepMinutes: 5,
        cookMinutes: 5,
        ingredients: [
          String(localized: "4 slices of bread"),
          String(localized: "2 tbsp butter"),
          String(localized: "2 cloves of garlic, grated"),
        ],
        steps: [
          .init(text: String(localized: "Mix the butter and the garlic for 10 seconds.")),
          .init(text: String(localized: "Spread it on the bread, all the way to the edges.")),
          .init(text: String(localized: "Bake at 200°C until golden, and enjoy.")),
        ],
        notes: String(localized: "Day-old bread gets even crisper.")))
  }
}

// MARK: - Bubbles

extension Tutorial.Lesson {
  var title: LocalizedStringResource {
    switch self {
    case .addRecipe: "Add your first recipe"
    case .fillIn: "Write it your way"
    case .saveRecipe: "All filled in"
    case .openRecipe: "It’s in your library"
    case .servings: "Cooking for 4?"
    case .startCooking: "That’s it!"
    case .timer: "Tap the time"
    case .timerRefused: "No timer, no problem"
    case .timerRuns: "Your timer follows you"
    case .timerRings: "Listen for the alarm"
    case .handsFree: "Messy hands?"
    case .sayNext: "Say “next”"
    case .voiceRefused: "No voice, no problem"
    case .nextStep: "Ready to move on?"
    case .lastStep: "Last step"
    }
  }

  var message: LocalizedStringResource {
    switch self {
    case .addRecipe: "Tap + at the top, then “Write a recipe”."
    case .fillIn: "Usually you type here. This time, let the app do it."
    case .saveRecipe: "Scroll to look around, then tap “Add” at the top."
    case .openRecipe: "Tap your recipe to open it."
    case .servings: "Tap + until it says 4 servings, and watch the amounts."
    case .startCooking: "The amounts are for 4 now. Tap “Start cooking”."
    case .timer: "Its timer rings even when your iPhone is locked."
    case .timerRefused: "You can allow alarms later in the Settings app. Go to the next step."
    case .timerRuns: "It stays at the top. Go to the next step: tap or swipe."
    case .timerRings: "Stop it when it rings, or tap it at the top."
    case .handsFree: "Tap the hand at the top, then turn on Voice Control."
    case .sayNext: "Your iPhone is listening. No need to touch it."
    case .voiceRefused: "You can turn it on later. Go to the next step."
    case .nextStep: "Tap the button, or swipe."
    case .lastStep: "Tap “Done” when your dish is ready."
    }
  }

  /// Whether it's time to go to the next step, by tapping, swiping or saying so.
  var allowsNextStep: Bool {
    [.timerRefused, .timerRuns, .sayNext, .voiceRefused, .nextStep].contains(self)
  }
}

extension Tutorial? {
  /// Always true outside of the tutorial.
  @MainActor func allows(_ lessons: Tutorial.Lesson...) -> Bool {
    map { lessons.contains($0.lesson) } ?? true
  }
}
