//
//  StepText.swift
//  Recipes
//
//  Created by Eliott on 20-12-2025.
//

import SwiftUI

/// A step with its amounts colored as in the ingredients. Where a timer can be started, its
/// durations are filled, and start one when tapped. They count down while their timer runs.
struct StepText: View {
  let text: String
  /// The timers that are counting down, by the index of their time in the text.
  var timers: [Int: CookingTimer] = [:]
  /// With the index of the time in the text.
  var onTimeTap: ((Int, DetectedTime) -> Void)?

  private static let scheme = "timer"

  var body: some View {
    let times = onTimeTap == nil ? [] : text.detectTimes()
    let running = timers.values.filter { !$0.isPaused }
    TimelineView(CountdownSchedule(endDate: running.map(\.endDate).min())) { context in
      styledText(times, at: context.date)
        .textRenderer(FilledTimeRenderer())
    }
      .environment(
        \.openURL,
        OpenURLAction { url in
          guard let index = Int(url.lastPathComponent), times.indices.contains(index) else {
            return .discarded
          }
          onTimeTap?(index, times[index])
          return .handled
        })
  }

  /// In parts, since only a whole `Text` can be marked for the renderer.
  private func styledText(_ times: [DetectedTime], at date: Date) -> Text {
    let styled = textWithAmounts
    // Made by hand, because a literal would end up in the string catalog.
    var parts = LocalizedStringKey.StringInterpolation(
      literalCapacity: 0, interpolationCount: times.count * 2 + 1)
    var position = styled.startIndex
    for (index, time) in times.enumerated() {
      guard let range = Range(time.range, in: styled) else { continue }
      parts.appendInterpolation(Text(AttributedString(styled[position..<range.lowerBound])))
      // The spaces are the padding.
      let timer = timers[index].flatMap { $0.hasEnded(at: date) ? nil : $0 }
      let shown = timer.map { AttributedString($0.timeLeft(at: date)) } ?? AttributedString(styled[range])
      var duration = AttributedString("\u{202F}") + shown + AttributedString("\u{202F}")
      duration.foregroundColor = timer == nil ? .accentForeground : .black
      duration.link = URL(string: "\(Self.scheme):/\(index)")
      parts.appendInterpolation(
        Text(duration).monospacedDigit()
          .customAttribute(
            FilledTime(
              index: index, color: timer.map { $0.isPaused ? .gray : .green } ?? .accent)))
      position = range.upperBound
    }
    parts.appendInterpolation(Text(AttributedString(styled[position...])))
    return Text(LocalizedStringKey(stringInterpolation: parts))
  }

  private var textWithAmounts: AttributedString {
    var result = AttributedString(text)
    for amount in text.amountRanges() {
      guard let range = Range(amount, in: result) else { continue }
      result[range].foregroundColor = .accent
      result[range].inlinePresentationIntent = .stronglyEmphasized
    }
    return result
  }
}

extension CookingTimer {
  /// "7:58", or "1:07:58" from an hour on.
  func timeLeft(at date: Date) -> String {
    let seconds = Int(remainingSeconds(at: date).rounded(.up))
    return Duration.seconds(seconds)
      .formatted(.time(pattern: seconds >= 3600 ? .hourMinuteSecond : .minuteSecond))
  }
}

/// Updates each time a second of the timer has passed, along with the other places that show it.
private struct CountdownSchedule: TimelineSchedule {
  /// Nil when nothing counts down.
  let endDate: Date?

  func entries(from startDate: Date, mode: Mode) -> AnySequence<Date> {
    guard let endDate else { return AnySequence([startDate]) }
    // Just after the second, so that rounding up doesn't show the one before.
    let left = endDate.timeIntervalSince(startDate).rounded(.up)
    let first = endDate.addingTimeInterval(0.01 - left)
    return AnySequence(
      sequence(first: startDate) { last in
        last < first ? first : last == startDate ? first.addingTimeInterval(1) : last.addingTimeInterval(1)
      })
  }
}

/// Marks a time for the renderer. The index keeps two times next to each other apart.
private struct FilledTime: TextAttribute {
  let index: Int
  let color: Color
}

/// Fills the times with rounded corners, on each line they're on.
private struct FilledTimeRenderer: TextRenderer {
  private static let sidePadding: CGFloat = 3

  var displayPadding: EdgeInsets {
    EdgeInsets(top: 0, leading: Self.sidePadding, bottom: 0, trailing: Self.sidePadding)
  }

  func draw(layout: Text.Layout, in context: inout GraphicsContext) {
    for line in layout {
      var fills: [Int: (rect: CGRect, color: Color)] = [:]
      for run in line {
        guard let time = run[FilledTime.self] else { continue }
        let bounds = run.typographicBounds.rect
        fills[time.index] = (fills[time.index]?.rect.union(bounds) ?? bounds, time.color)
      }
      for fill in fills.values {
        // A gap between the two lines of a time that wraps, whose ends have no space for padding.
        let rect = fill.rect.insetBy(dx: -Self.sidePadding, dy: fill.rect.height * 0.03)
        context.fill(
          Path(roundedRect: rect, cornerRadius: fill.rect.height * 0.25, style: .continuous),
          with: .color(fill.color))
      }
    }
    for line in layout { context.draw(line) }
  }
}

#Preview {
  StepText(
    text: "Sauté the garlic (2 cloves) in 30 ml oil for 5 minutes, then bake for 1 hour at 350°F"
  ) { _, _ in }
  .font(.title3)
  .padding()
}
