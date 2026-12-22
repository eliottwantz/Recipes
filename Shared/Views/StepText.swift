//
//  StepText.swift
//  Recipes
//
//  Created by Eliott on 20-12-2025.
//

import SwiftUI

/// A step with its amounts colored as in the ingredients. Where a timer can be started, its
/// durations are filled, and start one when tapped.
struct StepText: View {
  let text: String
  var onTimeTap: ((DetectedTime) -> Void)?

  private static let scheme = "timer"

  var body: some View {
    let times = onTimeTap == nil ? [] : text.detectTimes()
    styledText(times)
      .textRenderer(FilledTimeRenderer())
      .environment(
        \.openURL,
        OpenURLAction { url in
          guard let index = Int(url.lastPathComponent), times.indices.contains(index) else {
            return .discarded
          }
          onTimeTap?(times[index])
          return .handled
        })
  }

  /// In parts, since only a whole `Text` can be marked for the renderer.
  private func styledText(_ times: [DetectedTime]) -> Text {
    let styled = textWithAmounts
    // Made by hand, because a literal would end up in the string catalog.
    var parts = LocalizedStringKey.StringInterpolation(
      literalCapacity: 0, interpolationCount: times.count * 2 + 1)
    var position = styled.startIndex
    for (index, time) in times.enumerated() {
      guard let range = Range(time.range, in: styled) else { continue }
      parts.appendInterpolation(Text(AttributedString(styled[position..<range.lowerBound])))
      // The spaces are the padding.
      var duration = AttributedString("\u{202F}") + styled[range] + AttributedString("\u{202F}")
      duration.foregroundColor = .accentForeground
      duration.link = URL(string: "\(Self.scheme):/\(index)")
      parts.appendInterpolation(Text(duration).customAttribute(FilledTime(index: index)))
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

/// Marks a time for the renderer. The index keeps two times next to each other apart.
private struct FilledTime: TextAttribute {
  let index: Int
}

/// Fills the times with rounded corners, on each line they're on.
private struct FilledTimeRenderer: TextRenderer {
  private static let sidePadding: CGFloat = 3

  var displayPadding: EdgeInsets {
    EdgeInsets(top: 0, leading: Self.sidePadding, bottom: 0, trailing: Self.sidePadding)
  }

  func draw(layout: Text.Layout, in context: inout GraphicsContext) {
    for line in layout {
      var fills: [Int: CGRect] = [:]
      for run in line {
        guard let time = run[FilledTime.self] else { continue }
        let bounds = run.typographicBounds.rect
        fills[time.index] = fills[time.index]?.union(bounds) ?? bounds
      }
      for fill in fills.values {
        // A gap between the two lines of a time that wraps, whose ends have no space for padding.
        let rect = fill.insetBy(dx: -Self.sidePadding, dy: fill.height * 0.03)
        context.fill(
          Path(roundedRect: rect, cornerRadius: fill.height * 0.25, style: .continuous),
          with: .color(.accent))
      }
    }
    for line in layout { context.draw(line) }
  }
}

#Preview {
  StepText(
    text: "Sauté the garlic (2 cloves) in 30 ml oil for 5 minutes, then bake for 1 hour at 350°F"
  ) { _ in }
  .font(.title3)
  .padding()
}
