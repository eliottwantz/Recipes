import Foundation
import Testing

@testable import Recipes

@MainActor struct TutorialTests {
  @Test func followsTheWholeLesson() {
    let tutorial = Tutorial(startingAt: .recipe)
    tutorial.scaled(to: 1.5)
    #expect(tutorial.lesson == .servings)
    tutorial.scaled(to: 2)
    #expect(tutorial.lesson == .startCooking)
    tutorial.startCooking()
    #expect(tutorial.lesson == .timer)
    #expect(tutorial.page == .cooking)
    tutorial.timersChanged(isRunning: true)
    #expect(tutorial.lesson == .timerRuns)
    tutorial.stepChanged(to: 1, isTimerRunning: true)
    #expect(tutorial.lesson == .timerRings)
    tutorial.timersChanged(isRunning: false)
    #expect(tutorial.lesson == .handsFree)
    tutorial.voiceStarted()
    #expect(tutorial.lesson == .sayNext)
    tutorial.stepChanged(to: 2, isTimerRunning: false)
    #expect(tutorial.lesson == .lastStep)
  }

  /// Nothing the user refuses or skips may leave them stuck.
  @Test func goesOnWithoutPermissions() {
    let tutorial = Tutorial(startingAt: .recipe)
    tutorial.startCooking()
    tutorial.timerFailed()
    #expect(tutorial.lesson == .timerRefused)
    tutorial.stepChanged(to: 1, isTimerRunning: false)
    #expect(tutorial.lesson == .handsFree)
    tutorial.voiceFailed()
    #expect(tutorial.lesson == .voiceRefused)
    tutorial.stepChanged(to: 2, isTimerRunning: false)
    #expect(tutorial.lesson == .lastStep)
  }

  @Test func skipsLessons() {
    let tutorial = Tutorial(startingAt: .recipe)
    tutorial.startCooking()
    tutorial.skipLesson()
    #expect(tutorial.lesson == .nextStep)
    tutorial.stepChanged(to: 1, isTimerRunning: false)
    tutorial.skipLesson()
    #expect(tutorial.lesson == .nextStep)
    // Going back and forth doesn't start over.
    tutorial.stepChanged(to: 0, isTimerRunning: false)
    #expect(tutorial.lesson == .nextStep)
  }

  /// The lessons rely on what the app finds in the practice recipe, in both languages.
  @Test(arguments: ["en", "fr"])
  func practiceRecipeWorks(language: String) throws {
    let path = try #require(Bundle.main.path(forResource: language, ofType: "lproj"))
    let bundle = try #require(Bundle(path: path))
    func text(_ key: String) -> String { bundle.localizedString(forKey: key, value: nil, table: nil) }
    let steps = [
      "Mix the butter and the garlic for 10 seconds.",
      "Spread it on the bread, all the way to the edges.", "Bake at 200°C until golden, and enjoy.",
    ].map(text)
    #expect(steps[0].detectTimes().map(\.totalSeconds) == [10])
    #expect(steps[1].detectTimes().isEmpty)
    #expect(steps[2].showingBothTemperatures(fahrenheitFirst: false).contains("°F"))
    let butter = text("2 tbsp butter").metricAmount(scaledBy: 1)
    #expect(butter?.text.hasPrefix("28") == true)
    #expect(RecipeEmoji.emoji(for: { var r = Recipe(id: UUID()); r.name = text("Garlic Toast"); return r }()) == "🥪")
  }
}
