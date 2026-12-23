import AVFoundation
import SwiftUI
import os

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
  @ObservationIgnored private var stopping: Task<Void, Never>?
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
    isSuspended = false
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
    logger.info("Voice control is paused")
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
      logger.error("Voice control could not resume: \(error)")
      isListening = false
    }
  }

  func stop() async {
    readsSteps = false
    speaker.stop()
    await stopListening()
  }

  private func listen() async throws {
    // Turned off and on again quickly.
    await stopping?.value
    await speaker.releaseAudioSession()
    // Before starting, since a step can be read while the microphone is getting ready.
    speaker.sharesAudioSession = true
    listener = VoiceCommandListener()
    do {
      try await recognizer.start(for: .commands(hints: hints) { [weak self] transcript, isFinal in
        self?.heard(transcript, isFinal: isFinal)
      })
    } catch {
      speaker.sharesAudioSession = false
      throw error
    }
    logger.info("Voice control is listening")
    // Turned off, or in the background, while it was getting ready.
    if !isListening || isSuspended { await stopRecognizer() }
  }

  private func stopRecognizer() async {
    pause?.cancel()
    speaker.sharesAudioSession = false
    let stopping = Task { await recognizer.stop() }
    self.stopping = stopping
    await stopping.value
  }

  /// Waits for a short pause, since "how much" isn't the whole question yet. The words come in
  /// batches about a second apart, so a question is only over after a longer one.
  private func heard(_ transcript: String, isFinal: Bool) {
    pause?.cancel()
    if isFinal {
      handle(transcript, isFinal: true)
    } else {
      pause = Task {
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        handle(transcript, isFinal: false)
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        // Otherwise the last word can take seconds to be corrected.
        await recognizer.finalizeTranscript()
      }
    }
  }

  private func handle(_ transcript: String, isFinal: Bool) {
    guard let (command, phrase) = listener.command(in: transcript, isFinal: isFinal),
      !speaker.mayHaveSaid(phrase)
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

private let logger = Logger(subsystem: Constants.bundleID, category: "CookingVoice")
