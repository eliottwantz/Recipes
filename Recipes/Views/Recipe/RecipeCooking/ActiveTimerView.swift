//
//  ActiveTimerView.swift
//  Recipes
//
//  Created by Eliott on 19-12-2025.
//

import SwiftUI

struct ActiveTimerView: View {
  let timer: CookingTimer
  let onCancel: () -> Void

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        if let image = TimerImages.load(for: timer.id) {
          image
            .resizable()
            .scaledToFill()
            .frame(width: 56, height: 56)
            .clipShape(.rect(cornerRadius: 8))
            .accessibilityLabel("The recipe image")
        }

        Text(timerInterval: .countdown(to: timer.endDate), countsDown: true)
          .font(.system(.largeTitle, design: .rounded, weight: .semibold))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.6)
          .foregroundStyle(.accent)
          .frame(maxWidth: .infinity, alignment: .leading)

        Button(action: onCancel) {
          Label("Cancel the timer", systemImage: "xmark")
            .labelStyle(.iconOnly)
            .font(.footnote)
            .padding(8)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive().tint(.gray.opacity(0.3)), in: .circle)
      }

      HStack {
        Text(timer.recipeName)
          .font(.headline)
          .lineLimit(1)
        Spacer()
        if let step = timer.instructionStep {
          Text("Step \(step + 1)")
            .font(.callout.weight(.semibold))
            .foregroundStyle(.secondary)
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .background(.ultraThinMaterial, in: .rect(corners: .concentric(minimum: 12)))
  }
}
