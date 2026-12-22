import AVFoundation
import SwiftUI

/// Reads steps aloud and listens for commands while cooking.
@MainActor @Observable
final class CookingVoice {
  /// Whether steps are read as they're shown.
  var readsSteps = false
  /// Whether voice control is on, even while it's still getting ready.
  private(set) var isListening = false

  @ObservationIgnored private let speaker = StepSpeaker()
  @ObservationIgnored private let recognizer = SpeechRecognizer()
  @ObservationIgnored private var listener = VoiceCommandListener()
  @ObservationIgnored private var pause: Task<Void, Never>?
  @ObservationIgnored private var interruptions: Task<Void, Never>?
  /// Turned on, but without the microphone for now.
  @ObservationIgnored private var isSuspended = false
  @ObservationIgnored private var hints: [String] = []
  @ObservationIgnored private var onCommand: (VoiceCommand) -> Void = { _ in }

  // MARK: - Speaking

  func speak(_ text: String, in language: String) {
    speaker.speak(text.spoken(in: language), in: language)
  }

  /// Answers in the app's language.
  func answer(_ text: String) {
    speak(text, in: Bundle.main.preferredLocalizations.first ?? "en")
  }

  func stopSpeaking() {
    speaker.stop()
  }

  // MARK: - Listening

  /// - Parameter hints: Words to expect, such as the ingredients.
  func startListening(hints: [String], onCommand: @escaping (VoiceCommand) -> Void) async throws {
    guard !isListening else { return }
    self.hints = hints
    self.onCommand = onCommand
    isListening = true
    do {
      try await listen()
    } catch {
      isListening = false
      throw error
    }
    observeInterruptions()
  }

  func stopListening() async {
    isListening = false
    interruptions?.cancel()
    interruptions = nil
    await stopRecognizer()
  }

  /// The microphone can't stay on in the background.
  func suspend() async {
    isSuspended = true
    speaker.stop()
    await stopRecognizer()
  }

  func resume() async {
    guard isSuspended else { return }
    isSuspended = false
    guard isListening else { return }
    do {
      try await listen()
    } catch {
      isListening = false
    }
  }

  func stop() async {
    readsSteps = false
    speaker.stop()
    await stopListening()
  }

  private func listen() async throws {
    speaker.stop()
    listener = VoiceCommandListener()
    try await recognizer.start(for: .commands(hints: hints) { [weak self] transcript, isFinal in
      self?.heard(transcript, isFinal: isFinal)
    })
    speaker.sharesAudioSession = true
    // Turned off while it was getting ready.
    if !isListening { await stopRecognizer() }
  }

  private func stopRecognizer() async {
    pause?.cancel()
    speaker.sharesAudioSession = false
    await recognizer.stop()
  }

  /// Waits for a short pause, since "how much" isn't the whole question yet.
  private func heard(_ transcript: String, isFinal: Bool) {
    pause?.cancel()
    if isFinal {
      phraseEnded(transcript, isFinal: true)
    } else {
      pause = Task {
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        phraseEnded(transcript, isFinal: false)
      }
    }
  }

  private func phraseEnded(_ transcript: String, isFinal: Bool) {
    guard let phrase = listener.phraseEnded(transcript, isFinal: isFinal),
      let command = VoiceCommand(phrase), !speaker.mayHaveSaid(phrase)
    else { return }
    onCommand(command)
  }

  /// A call or a ringing timer takes the microphone away, and gives it back afterwards.
  private func observeInterruptions() {
    interruptions?.cancel()
    let center = NotificationCenter.default
    interruptions = Task { [weak self] in
      await withDiscardingTaskGroup { group in
        group.addTask {
          let endings = center.notifications(named: AVAudioSession.didBecomeInactiveNotification)
            .map { _ in }
          for await _ in endings { await self?.audioSessionEnded() }
        }
        group.addTask {
          let recommendations = center.notifications(
            named: AVAudioSession.resumptionRecommendationNotification
          ).map { _ in }
          for await _ in recommendations { await self?.resume() }
        }
      }
    }
  }

  private func audioSessionEnded() async {
    // Otherwise the app ended it, or is about to.
    guard speaker.sharesAudioSession else { return }
    await suspend()
  }
}
