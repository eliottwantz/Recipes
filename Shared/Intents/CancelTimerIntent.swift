import AlarmKit
import AppIntents

struct CancelTimerIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Cancel"
  static let description = IntentDescription("Cancel the timer")
  static let isDiscoverable = false

  @Parameter(title: "alarmID")
  var alarmID: String

  init() {}

  init(alarmID: UUID) {
    self.alarmID = alarmID.uuidString
  }

  func perform() throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { try AlarmManager.shared.cancel(id: id) }
    return .result()
  }
}
