//
//  HighlightedTimeText.swift
//  Recipes
//
//  Created by Eliott on 20-12-2025.
//

import SwiftUI

/// Text whose durations are links that start a timer.
struct HighlightedTimeText: View {
  let text: String
  let font: Font
  let onTimeTap: (DetectedTime) -> Void

  private static let scheme = "timer"

  var body: some View {
    let times = text.detectTimes()
    Text(attributedText(times))
      .environment(
        \.openURL,
        OpenURLAction { url in
          guard let index = Int(url.lastPathComponent), times.indices.contains(index) else {
            return .discarded
          }
          onTimeTap(times[index])
          return .handled
        })
  }

  private func attributedText(_ times: [DetectedTime]) -> AttributedString {
    var result = AttributedString(text)
    result.font = font
    for (index, time) in times.enumerated() {
      guard let range = Range(time.range, in: result) else { continue }
      result[range].foregroundColor = .accent
      result[range].underlineStyle = .single
      result[range].link = URL(string: "\(Self.scheme):/\(index)")
    }
    return result
  }
}

#Preview {
  HighlightedTimeText(
    text: "Sauté for 5 minutes, then bake for 1 hour and 30 minutes at 350°F", font: .title3
  ) { _ in }
  .padding()
}
