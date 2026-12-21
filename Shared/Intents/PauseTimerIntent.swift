import AlarmKit
import AppIntents

/// Pauses a timer from its Live Activity. The app notices it, and how much time was left.
struct PauseTimerIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Pause"
  static let description = IntentDescription("Pause the timer")
  static let isDiscoverable = false

  @Parameter(title: "alarmID")
  var alarmID: String

  init() {}

  init(alarmID: UUID) {
    self.alarmID = alarmID.uuidString
  }

  func perform() throws -> some IntentResult {
    guard let id = UUID(uuidString: alarmID) else { return .result() }
    try AlarmManager.shared.pause(id: id)
    return .result()
  }
}

/// Resumes a paused timer from its Live Activity.
struct ResumeTimerIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Resume"
  static let description = IntentDescription("Resume the timer")
  static let isDiscoverable = false

  @Parameter(title: "alarmID")
  var alarmID: String

  init() {}

  init(alarmID: UUID) {
    self.alarmID = alarmID.uuidString
  }

  func perform() throws -> some IntentResult {
    guard let id = UUID(uuidString: alarmID) else { return .result() }
    try AlarmManager.shared.resume(id: id)
    return .result()
  }
}
