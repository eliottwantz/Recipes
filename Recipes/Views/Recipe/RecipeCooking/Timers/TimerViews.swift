import SwiftUI

/// A ring that empties as the timer runs down.
struct TimerRing: View {
  let fraction: Double
  var lineWidth: CGFloat = 3

  var body: some View {
    ZStack {
      Circle().stroke(.white.opacity(0.18), lineWidth: lineWidth)
      Circle()
        .trim(from: 0, to: fraction)
        .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
        .rotationEffect(.degrees(-90))
        .animation(.linear(duration: 1), value: fraction)
    }
    .accessibilityHidden(true)
  }
}

/// The time left: counting down, or still while paused.
struct TimerTime: View {
  let timer: CookingTimer

  var body: some View {
    if let remaining = timer.pausedRemainingSeconds {
      Text(Duration.seconds(remaining).formatted(.time(pattern: remaining >= 3600 ? .hourMinuteSecond : .minuteSecond)))
    } else {
      Text(timerInterval: .countdown(to: timer.endDate), countsDown: true)
    }
  }
}

/// What can be done with a timer, for the pills and the rows of the timers sheet.
struct TimerActions: View {
  let timer: CookingTimer
  /// The recipe being cooked, whose steps the timer can go back to.
  let recipeId: Recipe.ID
  /// Nil when its step is already shown.
  let onGoToStep: ((Int) -> Void)?

  private let timerManager = TimerManager.shared
  /// Its lesson is about stopping the timer.
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  var body: some View {
    let hasEnded = timer.hasEnded(at: .now)
    if tutorial == nil { changes(hasEnded: hasEnded) }
    Button(
      hasEnded ? "Stop the alarm" : "Stop the timer", systemImage: "xmark", role: .destructive
    ) {
      timerManager.cancel(timer.id)
    }
  }

  @ViewBuilder private func changes(hasEnded: Bool) -> some View {
    if !timer.isPaused {
      Button("+1 min", systemImage: "plus.circle") {
        perform { try await timerManager.add(seconds: 60, to: timer) }
      }
    }
    if !hasEnded {
      if timer.isPaused {
        Button("Resume", systemImage: "play.fill") {
          perform { try await timerManager.resume(timer) }
        }
      } else {
        Button("Pause", systemImage: "pause.fill") {
          perform { try await timerManager.pause(timer) }
        }
      }
    }
    if let step = timer.instructionStep {
      if timer.recipeId == recipeId {
        if let onGoToStep {
          Button("Go to step \(step + 1)", systemImage: "arrow.uturn.backward") {
            onGoToStep(step)
          }
        }
      } else {
        Button("Open \(timer.recipeName)", systemImage: "arrow.up.forward") {
          AppRouter.shared.navigateToRecipe(timer.recipeId, cookingStep: step)
        }
      }
    }
  }

  private func perform(_ action: @escaping () async throws -> Void) {
    Task {
      do {
        try await action()
      } catch {
        ToastManager.shared.show(
          error, title: String(localized: "The timer could not be changed"))
      }
    }
  }
}

/// The timers as pills under the step progress, each opening a menu of what to do with it.
struct TimerPills: View {
  let recipeId: Recipe.ID
  let onGoToStep: (Int) -> Void

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 6) {
        ForEach(TimerManager.shared.timers) { timer in
          Menu {
            TimerActions(timer: timer, recipeId: recipeId, onGoToStep: onGoToStep)
          } label: {
            TimerPill(timer: timer, showsRecipe: timer.recipeId != recipeId)
          }
          .buttonStyle(.plain)
          .tutorialTarget(.timerRings, cornerRadius: 17)
        }
      }
      .padding(.horizontal, 20)
    }
    .scrollIndicators(.hidden)
    .scrollClipDisabled()
  }
}

private struct TimerPill: View {
  let timer: CookingTimer
  let showsRecipe: Bool

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let hasEnded = timer.hasEnded(at: context.date)
      HStack(spacing: 6) {
        if hasEnded {
          Image(systemName: "bell.fill")
            .symbolEffect(.wiggle, options: .repeat(.continuous))
          Text("Done")
        } else {
          TimerRing(fraction: timer.fractionRemaining(at: context.date))
            .overlay {
              if timer.isPaused {
                Image(systemName: "pause.fill").font(.system(size: 7, weight: .black))
              }
            }
            .frame(width: 18, height: 18)
          TimerTime(timer: timer)
            .foregroundStyle(timer.isPaused ? Color.secondary : Color.accentColor)
        }
        TimerSubtitle(timer: timer, showsRecipe: showsRecipe)
          .foregroundStyle(hasEnded ? Color.white.opacity(0.85) : .secondary)
          .fontWeight(.medium)
      }
      .font(.subheadline.weight(.semibold))
      .monospacedDigit()
      .lineLimit(1)
      .padding(.leading, 7)
      .padding(.trailing, 12)
      .frame(height: 34)
      .glassEffect(
        hasEnded ? .regular.tint(.red.opacity(0.6)).interactive() : .regular.interactive(),
        in: .capsule)
      .accessibilityElement(children: .combine)
      .accessibilityHint("Shows what you can do with the timer")
    }
  }
}

/// The step, or the recipe when it's for another one.
struct TimerSubtitle: View {
  let timer: CookingTimer
  let showsRecipe: Bool

  var body: some View {
    if showsRecipe {
      Text(timer.recipeName)
    } else if let step = timer.instructionStep {
      Text("Step \(step + 1)")
    }
  }
}
