import SwiftUI

/// The timers, and the ways to start one: the times the step mentions, presets that add up, and
/// hours and minutes to drag.
struct TimersSheet: View {
  let recipeDetails: RecipeDetails
  let step: Int
  let onGoToStep: (Int) -> Void
  /// After a timer started.
  let onStart: () -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var minutes = 0
  @State private var errorMessage: String?

  private let timerManager = TimerManager.shared
  private static let presets = [1, 5, 10, 30]

  private var instruction: RecipeInstruction? {
    recipeDetails.instructions.indices.contains(step) ? recipeDetails.instructions[step] : nil
  }

  /// The step's times, once each.
  private var suggestions: [Suggestion] {
    guard let text = instruction?.text else { return [] }
    var seen = Set<Int>()
    return text.detectTimes().enumerated().compactMap { index, time in
      guard time.totalSeconds > 0, seen.insert(time.totalSeconds).inserted else { return nil }
      // A couple of words before the time say what it's for: "simmer for 10 minutes".
      let before = text[..<time.range.lowerBound].split(separator: " ").suffix(2)
        .joined(separator: " ")
      let quote = [before, String(text[time.range])].filter { !$0.isEmpty }
        .joined(separator: " ")
      return Suggestion(seconds: time.totalSeconds, quote: quote, stepTime: index)
    }
  }

  var body: some View {
    NavigationStack {
      List {
        if !timerManager.timers.isEmpty {
          Section("Running") {
            ForEach(timerManager.timers) { timer in
              TimerRow(timer: timer, recipeDetails: recipeDetails, onGoToStep: onGoToStep)
            }
          }
        }

        let suggestions = suggestions
        if !suggestions.isEmpty {
          Section("From this step") {
            ForEach(suggestions) { suggestion in
              suggestionButton(suggestion)
            }
          }
        }

        Section {
          VStack(spacing: 18) {
            DurationDial(minutes: $minutes)
            presets
            startButton
          }
          .padding(.vertical, 8)
          .listRowBackground(Color.clear)
          .listRowInsets(EdgeInsets())
        } header: {
          Text(suggestions.isEmpty ? "Choose a duration" : "Or choose")
        } footer: {
          Text("Drag the hours and minutes up or down, or tap to add minutes.")
        }
      }
      .navigationTitle(timerManager.timers.isEmpty ? "New timer" : "Timers")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
    }
    .errorAlert("The timer could not be started", message: $errorMessage)
    .toastPresenter()
  }

  private func suggestionButton(_ suggestion: Suggestion) -> some View {
    Button {
      start(seconds: suggestion.seconds, stepTime: suggestion.stepTime)
    } label: {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(Self.format(seconds: suggestion.seconds))
            .font(.title2.weight(.semibold))
            .foregroundStyle(.tint)
          Text(verbatim: "“\(suggestion.quote)”")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer()
        Image(systemName: "play.fill")
          .font(.headline)
          .foregroundStyle(Color.accentForeground)
          .frame(width: 40, height: 40)
          .background(.tint, in: .circle)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Start a \(Self.format(seconds: suggestion.seconds)) timer")
  }

  /// One row when it fits, else two rows of two, so larger text sizes never wrap a label.
  private var presets: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 6) { presetButtons(Self.presets) }
      Grid(horizontalSpacing: 8, verticalSpacing: 8) {
        GridRow { presetButtons(Self.presets.prefix(2)) }
        GridRow { presetButtons(Self.presets.suffix(2)) }
      }
    }
    .sensoryFeedback(.increase, trigger: minutes) { $1 > $0 }
  }

  private func presetButtons(_ presets: some RandomAccessCollection<Int>) -> some View {
    ForEach(Array(presets), id: \.self) { preset in
      Button {
        withAnimation(.snappy) { minutes = min(minutes + preset, DurationDial.maximum) }
      } label: {
        Text("+\(preset)")
          .font(.subheadline.weight(.semibold))
          .monospacedDigit()
          .lineLimit(1)
          .fixedSize()
          .frame(maxWidth: .infinity, minHeight: 40)
      }
      .buttonStyle(.glass)
      .buttonBorderShape(.capsule)
      .accessibilityLabel("Add \(preset) minutes")
    }
  }

  private var startButton: some View {
    Button {
      start(seconds: minutes * 60)
    } label: {
      Group {
        if minutes == 0 {
          Text("Start timer")
        } else {
          Text("Start \(Self.format(seconds: minutes * 60)) timer")
        }
      }
      .font(.headline)
      .foregroundStyle(minutes == 0 ? Color.secondary : Color.accentForeground)
      .frame(maxWidth: .infinity, minHeight: 34)
    }
    .buttonStyle(.glassProminent)
    .controlSize(.large)
    .disabled(minutes == 0)
  }

  private func start(seconds: Int, stepTime: Int? = nil) {
    Task {
      do {
        try await timerManager.start(seconds: seconds, for: recipeDetails, step: step, stepTime: stepTime)
        onStart()
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }

  static func format(seconds: Int) -> String {
    Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
  }

  private struct Suggestion: Identifiable {
    let seconds: Int
    let quote: String
    /// Which of the times in the step it is.
    let stepTime: Int
    var id: Int { seconds }
  }
}

/// A running timer: its menu, and a button to stop it.
private struct TimerRow: View {
  let timer: CookingTimer
  let recipeDetails: RecipeDetails
  let onGoToStep: (Int) -> Void

  private var isFromThisRecipe: Bool { timer.recipeId == recipeDetails.id }

  /// The start of the step, to recognize it by.
  private var stepText: String? {
    guard isFromThisRecipe, let step = timer.instructionStep,
      recipeDetails.instructions.indices.contains(step)
    else { return nil }
    return recipeDetails.instructions[step].text
  }

  var body: some View {
    HStack(spacing: 12) {
      Menu {
        TimerActions(timer: timer, recipeId: recipeDetails.id, onGoToStep: onGoToStep)
      } label: {
        TimelineView(.periodic(from: .now, by: 1)) { context in
          let hasEnded = timer.hasEnded(at: context.date)
          HStack(spacing: 12) {
            Group {
              if hasEnded {
                Image(systemName: "bell.fill")
                  .font(.title3)
                  .foregroundStyle(.red)
                  .symbolEffect(.wiggle, options: .repeat(.continuous))
              } else {
                TimerRing(fraction: timer.fractionRemaining(at: context.date), lineWidth: 4)
                  .overlay {
                    if timer.isPaused {
                      Image(systemName: "pause.fill").font(.system(size: 10, weight: .black))
                    }
                  }
              }
            }
            .frame(width: 30, height: 30)

            Group {
              if hasEnded {
                Text("Done").foregroundStyle(.red)
              } else {
                TimerTime(timer: timer)
                  .foregroundStyle(timer.isPaused ? Color.secondary : Color.accentColor)
              }
            }
            .font(.title2.weight(.semibold))
            .monospacedDigit()
            .frame(minWidth: 84, alignment: .leading)

            VStack(alignment: .leading, spacing: 1) {
              TimerSubtitle(timer: timer, showsRecipe: !isFromThisRecipe)
                .font(.subheadline.weight(.semibold))
              if let stepText {
                Text(stepText)
              } else if !isFromThisRecipe, let step = timer.instructionStep {
                Text("Step \(step + 1)")
              }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          .contentShape(.rect)
        }
      }
      .buttonStyle(.plain)
      .accessibilityHint("Shows what you can do with the timer")

      Button("Stop the timer", systemImage: "xmark") {
        TimerManager.shared.cancel(timer.id)
      }
      .labelStyle(.iconOnly)
      .font(.footnote.weight(.semibold))
      .foregroundStyle(.secondary)
      .frame(width: 28, height: 28)
      .background(.quaternary, in: .circle)
      .buttonStyle(.borderless)
    }
    .listRowBackground(EndedBackground(endDate: timer.isPaused ? nil : timer.endDate))
    .swipeActions {
      Button("Stop", systemImage: "xmark", role: .destructive) {
        TimerManager.shared.cancel(timer.id)
      }
    }
  }
}

/// Red once the timer ended. Its own view, so that it changes then.
private struct EndedBackground: View {
  let endDate: Date?

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      if let endDate, endDate <= context.date {
        Color.red.opacity(0.2)
      } else {
        Color(.secondarySystemGroupedBackground)
      }
    }
  }
}

/// Hours and minutes in large type, each dragged up or down to change it, as a wheel would be.
struct DurationDial: View {
  @Binding var minutes: Int

  static let maximum = 23 * 60 + 59

  var body: some View {
    HStack(spacing: 18) {
      field(value: minutes / 60, unit: "h", label: "Hours", step: 60, digits: 1)
      field(value: minutes % 60, unit: "min", label: "Minutes", step: 1, digits: 2)
      if minutes > 0 {
        Button("Reset", systemImage: "arrow.counterclockwise") {
          withAnimation(.snappy) { minutes = 0 }
        }
        .labelStyle(.iconOnly)
        .font(.headline)
        .foregroundStyle(.secondary)
        .buttonStyle(.borderless)
        .transition(.opacity.combined(with: .scale))
      }
    }
    .frame(maxWidth: .infinity)
    .sensoryFeedback(.selection, trigger: minutes)
  }

  private func field(
    value: Int, unit: LocalizedStringKey, label: LocalizedStringKey, step: Int, digits: Int
  ) -> some View {
    DialField(
      value: value, digits: digits, unit: unit,
      onChange: { steps in minutes = min(max(minutes + steps * step, 0), Self.maximum) }
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
    .accessibilityValue(Text("\(value)"))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: minutes = min(minutes + step, Self.maximum)
      case .decrement: minutes = max(minutes - step, 0)
      @unknown default: break
      }
    }
  }
}

/// One number of the dial. Dragging reports whole steps, up being more.
private struct DialField: View {
  let value: Int
  let digits: Int
  let unit: LocalizedStringKey
  let onChange: (Int) -> Void

  @State private var appliedSteps = 0
  @State private var isDragging = false

  /// How far a finger moves for each step.
  private static let stepHeight: CGFloat = 14

  var body: some View {
    VStack(spacing: 2) {
      Image(systemName: "chevron.compact.up")
      HStack(alignment: .firstTextBaseline, spacing: 4) {
        Text(value, format: .number.precision(.integerLength(digits...)))
          .font(.system(size: 60, weight: .light))
          .monospacedDigit()
          .contentTransition(.numericText(value: Double(value)))
        Text(unit)
          .font(.title3.weight(.semibold))
          .foregroundStyle(.secondary)
      }
      Image(systemName: "chevron.compact.down")
    }
    .font(.title3)
    .foregroundStyle(isDragging ? Color.accentColor : Color.primary)
    .imageScale(.large)
    .symbolRenderingMode(.hierarchical)
    .padding(.horizontal, 10)
    .background(.white.opacity(isDragging ? 0.08 : 0), in: .rect(cornerRadius: 18))
    .contentShape(.rect)
    .gesture(
      DragGesture(minimumDistance: 2)
        .onChanged { drag in
          isDragging = true
          let steps = Int((-drag.translation.height / Self.stepHeight).rounded(.towardZero))
          guard steps != appliedSteps else { return }
          withAnimation(.snappy(duration: 0.15)) { onChange(steps - appliedSteps) }
          appliedSteps = steps
        }
        .onEnded { _ in
          isDragging = false
          appliedSteps = 0
        }
    )
  }
}
