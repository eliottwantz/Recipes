import Foundation
import SQLiteData
import SwiftUI

/// The welcome and the tutorial: a practice recipe, cooked on the app's real screens.
///
/// The recipe is never saved. The screens that show it find this in their environment, and report
/// what the user does. Each lesson waits for the user to do the thing, or to skip it.
@MainActor @Observable
final class Tutorial: Identifiable {
  enum Page {
    case welcome, units, invitation
    case recipe, cooking
    case finished, addRecipe
  }

  enum Lesson: Equatable {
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
  private(set) var lesson = Lesson.servings
  let recipe = Tutorial.practiceRecipe
  var scaleFactor = 1.0
  var currentStep = 0

  /// - Parameter page: `.welcome` the first time, and `.recipe` to play the tutorial again.
  init(startingAt page: Page) {
    self.page = page
  }

  func show(_ page: Page) {
    withAnimation(.smooth) { self.page = page }
  }

  // MARK: - What the user did

  func scaled(to scaleFactor: Double) {
    if lesson == .servings, scaleFactor >= 2 { teach(.startCooking) }
  }

  /// Even before changing the servings.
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
    case .timer, .handsFree, .sayNext: teach(.nextStep)
    case .timerRings: teach(.handsFree)
    default: break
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
        servings: 2,
        totalMinutes: 10,
        ingredients: [
          String(localized: "4 slices of bread"),
          String(localized: "2 tbsp butter"),
          String(localized: "2 cloves of garlic, grated"),
        ],
        steps: [
          .init(text: String(localized: "Mix the butter and the garlic for 10 seconds.")),
          .init(text: String(localized: "Spread it on the bread, all the way to the edges.")),
          .init(text: String(localized: "Bake at 200°C until golden, and enjoy.")),
        ]))
  }
}

// MARK: - Bubbles

extension Tutorial.Lesson {
  var title: LocalizedStringResource {
    switch self {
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

  var canBeSkipped: Bool {
    [.timer, .timerRings, .handsFree, .sayNext].contains(self)
  }
}
