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
    Text(attributedText(times))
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

  private func attributedText(_ times: [DetectedTime]) -> AttributedString {
    var result = AttributedString(text)
    for amount in text.amountRanges() {
      guard let range = Range(amount, in: result) else { continue }
      result[range].foregroundColor = .accent
      result[range].inlinePresentationIntent = .stronglyEmphasized
    }
    // From the end, since the padding moves what follows.
    for (index, time) in times.enumerated().reversed() {
      guard let range = Range(time.range, in: result) else { continue }
      var duration = AttributedString("\u{202F}") + result[range] + AttributedString("\u{202F}")
      duration.foregroundColor = .accentForeground
      duration.backgroundColor = .accent
      duration.link = URL(string: "\(Self.scheme):/\(index)")
      result.replaceSubrange(range, with: duration)
    }
    return result
  }
}

#Preview {
  StepText(
    text: "Sauté the garlic (2 cloves) in 30 ml oil for 5 minutes, then bake for 1 hour at 350°F"
  ) { _ in }
  .font(.title3)
  .padding()
}
