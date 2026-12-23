import Foundation
import SQLiteData
import Testing

@testable import Recipes

struct CookingTimerTests {
  private let database: any DatabaseWriter

  init() throws {
    database = try Storage.openDatabase()
  }

  private func timer(endingIn seconds: TimeInterval, duration: Int = 600) -> CookingTimer {
    CookingTimer(
      id: UUID(), recipeId: SampleRecipes.curry.id, recipeName: "Curry", instructionStep: 1,
      endDate: .now.addingTimeInterval(seconds), durationSeconds: duration)
  }

  private func fetch(_ id: CookingTimer.ID) throws -> CookingTimer? {
    try database.read { try CookingTimer.find(id).fetchOne($0) }
  }

  @Test func showsWhatIsLeft() {
    let running = timer(endingIn: 300)
    #expect(abs(running.fractionRemaining(at: .now) - 0.5) < 0.01)
    #expect(!running.hasEnded(at: .now))

    let ended = timer(endingIn: -5)
    #expect(ended.hasEnded(at: .now))
    #expect(ended.remainingSeconds(at: .now) == 0)
    #expect(ended.fractionRemaining(at: .now) == 0)
  }

  @Test func countsDownInItsStep() {
    var second = timer(endingIn: 478)
    second.stepTime = 1
    var ended = timer(endingIn: -5)
    ended.stepTime = 0
    let chosen = timer(endingIn: 60)
    var elsewhere = timer(endingIn: 60)
    elsewhere.stepTime = 0
    elsewhere.instructionStep = 2
    let shown = CookingTimer.countingDown(
      [ended, chosen, elsewhere, second], in: SampleRecipes.curry.id, step: 1, at: .now)
    #expect(shown == [1: second])
  }

  @Test func formatsTheTimeLeft() {
    let end = Date(timeIntervalSinceReferenceDate: 10_000)
    var timer = timer(endingIn: 0)
    timer.endDate = end
    #expect(timer.timeLeft(at: end.addingTimeInterval(-478)) == "7:58")
    #expect(timer.timeLeft(at: end.addingTimeInterval(-477.4)) == "7:58")
    #expect(timer.timeLeft(at: end.addingTimeInterval(-4078)) == "1:07:58")
    timer.pausedRemainingSeconds = 90
    #expect(timer.timeLeft(at: end) == "1:30")
  }

  @Test func keepsTheTimeLeftWhilePaused() throws {
    let running = timer(endingIn: 120)
    try database.write { try CookingTimer.insert { running }.execute($0) }

    try database.write { try CookingTimer.notePaused(running.id, in: $0) }
    let paused = try #require(try fetch(running.id))
    #expect(paused.pausedRemainingSeconds == 120)
    #expect(!paused.hasEnded(at: .now.addingTimeInterval(600)))
    #expect(paused.remainingSeconds(at: .now.addingTimeInterval(600)) == 120)

    // Pausing again keeps what was left the first time.
    try database.write { try CookingTimer.notePaused(running.id, remaining: 10, in: $0) }
    #expect(try fetch(running.id)?.pausedRemainingSeconds == 120)

    try database.write { try CookingTimer.noteResumed(running.id, in: $0) }
    let resumed = try #require(try fetch(running.id))
    #expect(!resumed.isPaused)
    #expect(abs(resumed.endDate.timeIntervalSinceNow - 120) < 2)
  }

  @Test func timersFromBeforeTheirLengthWasStoredShowFull() {
    #expect(timer(endingIn: 60, duration: 0).fractionRemaining(at: .now) == 1)
  }
}
