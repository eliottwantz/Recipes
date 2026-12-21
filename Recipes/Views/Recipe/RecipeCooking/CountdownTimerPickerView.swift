//
//  CountdownTimerPickerView.swift
//  Recipes
//
//  Created by Eliott on 14-12-2025.
//

import SwiftUI

struct TimerDuration: Equatable {
  static let maximumSeconds = 24 * 3600 - 1

  var hours = 0
  var minutes = 0
  var seconds = 0

  var totalSeconds: Int {
    get { hours * 3600 + minutes * 60 + seconds }
    set {
      let value = min(max(newValue, 0), Self.maximumSeconds)
      hours = value / 3600
      minutes = value % 3600 / 60
      seconds = value % 60
    }
  }

  init(totalSeconds: Int = 0) {
    self.totalSeconds = totalSeconds
  }
}

struct CountdownTimerPickerView: View {
  @Binding var duration: TimerDuration
  let onStart: () -> Void
  let onCancel: () -> Void

  var body: some View {
    VStack(spacing: 16) {
      HStack(spacing: 0) {
        picker("Hours", unit: "h", range: 0..<24, selection: $duration.hours)
        picker("Minutes", unit: "min", range: 0..<60, selection: $duration.minutes)
        picker("Seconds", unit: "s", range: 0..<60, selection: $duration.seconds)
      }
      .frame(height: 200)

      HStack(spacing: 12) {
        ForEach([1, 5, 10], id: \.self) { minutes in
          Button {
            withAnimation { duration.totalSeconds += minutes * 60 }
          } label: {
            Text("+\(minutes) min")
              .padding(.vertical, 4)
          }
          .buttonStyle(.glass)
          .buttonSizing(.flexible)
        }
      }

      HStack(spacing: 12) {
        Button("Cancel", action: onCancel)
          .buttonStyle(.glass)
          .foregroundStyle(.secondary)

        Button("Start", action: onStart)
          .buttonStyle(.glassProminent)
          .foregroundStyle(duration.totalSeconds == 0 ? .secondary : Color.accentForeground)
          .disabled(duration.totalSeconds == 0)
      }
      .controlSize(.large)
      .buttonSizing(.flexible)
    }
  }

  private func picker(
    _ title: LocalizedStringKey, unit: LocalizedStringKey, range: Range<Int>,
    selection: Binding<Int>
  ) -> some View {
    Picker(title, selection: selection) {
      ForEach(range, id: \.self) { Text("\($0)") }
    }
    .pickerStyle(.wheel)
    // A wheel asks for more width than a third of the popover, which would push the whole popover
    // past its margins.
    .frame(minWidth: 0, maxWidth: .infinity)
    .clipped()
    .overlay {
      Text(unit)
        .fontWeight(.semibold)
        .frame(width: 36, alignment: .leading)
        .offset(x: 31)
        .accessibilityHidden(true)
    }
    .sensoryFeedback(trigger: selection.wrappedValue) { $1 > $0 ? .increase : .decrease }
  }
}

#Preview {
  @Previewable @State var duration = TimerDuration(totalSeconds: 330)
  CountdownTimerPickerView(duration: $duration, onStart: {}, onCancel: {})
}
