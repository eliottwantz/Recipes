import SwiftUI
import UniformTypeIdentifiers

/// The recipe photo shown with a timer, passed to the Live Activity through the app group.
enum TimerImages {
  static func save(_ data: Data, for timerID: UUID) {
    // Live Activities don't show images much larger than their frame, which is 62 points.
    guard let url = url(for: timerID),
      let image = ImageProcessing.jpeg(from: data, maxPixelSize: 248)
    else { return }
    try? image.write(to: url, options: .atomic)
  }

  static func data(for timerID: UUID) -> Data? {
    url(for: timerID).flatMap { try? Data(contentsOf: $0) }
  }

  static func load(for timerID: UUID) -> Image? {
    url(for: timerID)
      .flatMap { UIImage(contentsOfFile: $0.path) }
      .map { Image(uiImage: $0) }
  }

  static func delete(for timerID: UUID) {
    guard let url = url(for: timerID) else { return }
    try? FileManager.default.removeItem(at: url)
  }

  private static func url(for timerID: UUID) -> URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: Constants.appGroupID)?
      .appendingPathComponent(timerID.uuidString, conformingTo: .jpeg)
  }
}

extension ClosedRange<Date> {
  /// An interval to count down, which is empty rather than invalid once the date has passed.
  static func countdown(to date: Date) -> Self {
    let now = Date.now
    return now...Swift.max(now, date)
  }
}
