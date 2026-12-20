import AlarmKit
import AppIntents

/// Stops a finished timer and opens the step it was for.
struct OpenTimerIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Open App"
  static let description = IntentDescription("Opens the app")
  static let supportedModes: IntentModes = [.foreground(.immediate)]
  static let isDiscoverable = false

  @Parameter(title: "alarmID")
  var alarmID: String

  @Parameter(title: "deepLink")
  var deepLink: String

  init() {}

  init(alarmID: UUID, deepLink: URL) {
    self.alarmID = alarmID.uuidString
    self.deepLink = deepLink.absoluteString
  }

  @MainActor
  func perform() async throws -> some IntentResult {
    if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
    if let url = URL(string: deepLink) { AppRouter.shared.handleDeepLink(url) }
    return .result()
  }
}
