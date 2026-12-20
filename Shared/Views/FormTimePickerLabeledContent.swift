//
//  FormTimePickerLabeledContent.swift
//  Recipes
//
//  Created by Eliott on 2025-11-09.
//

import SwiftUI

struct FormTimePickerLabeledContent: View {
  let labelText: LocalizedStringKey
  @Binding var totalMinutes: Int
  @State private var isPresented = false

  init(_ labelText: LocalizedStringKey, totalMinutes: Binding<Int>) {
    self.labelText = labelText
    self._totalMinutes = totalMinutes
  }

  var body: some View {
    LabeledContent(labelText) {
      Button {
        isPresented.toggle()
      } label: {
        Text(totalMinutes.formattedAsMinutes)
      }
    }
    .popover(isPresented: $isPresented, attachmentAnchor: .point(.bottom)) {
      TimePicker(totalMinutes: $totalMinutes)
        .presentationCompactAdaptation(.none)
    }
  }
}

private struct TimePicker: View {
  @Binding var totalMinutes: Int
  @State private var hour: Int
  @State private var minute: Int
  private let hours = Array(0...100)
  private let minutes = Array(0...59)

  init(totalMinutes: Binding<Int>) {
    self._totalMinutes = totalMinutes
    _hour = State(initialValue: totalMinutes.wrappedValue / 60)
    _minute = State(initialValue: totalMinutes.wrappedValue % 60)
  }

  private var localTotalMinutes: Int {
    hour * 60 + minute
  }

  var body: some View {
    HStack(spacing: 0) {
      Picker("Hour", selection: $hour) {
        ForEach(hours, id: \.self) { h in
          Text(
            Measurement(value: Double(h), unit: UnitDuration.hours),
            format: .measurement(width: .wide)
          )
          .tag(h)
        }
      }
      .pickerStyle(.wheel)
      .frame(maxWidth: .infinity)
      .clipped()

      Picker("Minute", selection: $minute) {
        ForEach(minutes, id: \.self) { m in
          Text(
            Measurement(value: Double(m), unit: UnitDuration.minutes),
            format: .measurement(width: .wide)
          )
          .tag(m)
        }
      }
      .pickerStyle(.wheel)
      .frame(maxWidth: .infinity)
      .clipped()
    }
    .onChange(of: localTotalMinutes) { _, newValue in
      totalMinutes = newValue
    }
  }
}

extension Int {
  /// A duration in minutes such as "1h 5min", or "–" when unknown.
  var formattedAsMinutes: String {
    guard self > 0 else { return "–" }
    return Duration.seconds(self * 60)
      .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
  }
}

#Preview {
  @Previewable @State var minutes = 72
  TimePicker(totalMinutes: $minutes)
}

#Preview {
  @Previewable @State var minutes = 125
  Form {
    FormTimePickerLabeledContent("Prep time", totalMinutes: $minutes)
  }
}
