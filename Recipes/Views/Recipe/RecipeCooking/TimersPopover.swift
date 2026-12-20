import SwiftUI

/// The running timers, and a picker to start another one.
struct TimersPopover: View {
  let recipeDetails: RecipeDetails
  let step: Int
  @Binding var duration: TimerDuration

  @Environment(\.dismiss) private var dismiss
  @State private var showsConfirmation = false
  @State private var errorMessage: String?

  private let timerManager = TimerManager.shared

  var body: some View {
    VStack(spacing: 0) {
      if !timerManager.timers.isEmpty {
        ScrollView {
          LazyVStack(spacing: 10) {
            ForEach(timerManager.timers) { timer in
              ActiveTimerView(timer: timer) { timerManager.cancel(timer.id) }
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
          }
          .animation(.spring(response: 0.35, dampingFraction: 0.55), value: timerManager.timers)
        }
        .frame(maxHeight: 300)
      }

      CountdownTimerPickerView(duration: $duration, onStart: start) { dismiss() }
        .frame(height: 300)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
    .overlay {
      if showsConfirmation {
        TimerConfirmationOverlay { dismiss() }
      }
    }
    .errorAlert("The timer could not be started", message: $errorMessage)
    .onDisappear { duration = TimerDuration() }
  }

  private func start() {
    let seconds = duration.totalSeconds
    Task {
      do {
        try await timerManager.start(seconds: seconds, for: recipeDetails, step: step)
        withAnimation { showsConfirmation = true }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

/// A timer icon that spins into a checkmark.
private struct TimerConfirmationOverlay: View {
  let onEnd: () -> Void
  @State private var isDone = false
  @State private var rotation = 0.0
  @State private var scale = 1.0

  var body: some View {
    Rectangle()
      .fill(.ultraThinMaterial)
      .overlay {
        Image(systemName: isDone ? "checkmark.circle.fill" : "timer")
          .resizable()
          .scaledToFit()
          .frame(width: 150, height: 150)
          .foregroundStyle(.accent)
          .contentTransition(.symbolEffect(.replace))
          .rotationEffect(.degrees(rotation))
          .scaleEffect(scale)
          .accessibilityLabel("Timer started")
      }
      .transition(.opacity)
      .task {
        do {
          try await Task.sleep(for: .seconds(0.2))
          withAnimation(.spring(response: 0.6)) { rotation = 360 }
          try await Task.sleep(for: .seconds(0.35))
          isDone = true
          withAnimation(.easeIn) { scale = 1.5 }
          try await Task.sleep(for: .seconds(0.85))
          withAnimation(.spring(response: 0.3, dampingFraction: 0.3)) { scale = 1 }
          try await Task.sleep(for: .seconds(0.6))
          onEnd()
        } catch {
          // Closed before the animation ended.
        }
      }
  }
}
