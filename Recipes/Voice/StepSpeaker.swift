import AVFoundation

/// Reads texts aloud, one at a time.
@MainActor
final class StepSpeaker: NSObject {
  private let synthesizer = AVSpeechSynthesizer()
  private var spoken: (words: Set<String>, endedAt: Date?) = ([], .distantPast)
  /// Whether voice control has the audio session, or is about to. It then also plays the speech,
  /// and changing the session here would turn the microphone off.
  var sharesAudioSession = false
  private var release: Task<Void, Never>?

  override init() {
    super.init()
    synthesizer.delegate = self
  }

  func speak(_ text: String, in language: String) {
    synthesizer.stopSpeaking(at: .immediate)
    spoken = (Set(VoiceCommand.words(in: text)), nil)
    if !sharesAudioSession {
      // Heard with the silent switch on, since the user asked for it.
      try? AVAudioSession.sharedInstance().setCategory(
        .playback, mode: .spokenAudio, options: .duckOthers)
    }
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = Self.voice(for: language)
    synthesizer.speak(utterance)
  }

  func stop() {
    guard synthesizer.isSpeaking else { return }
    synthesizer.stopSpeaking(at: .immediate)
    ended()
  }

  /// Waits until the audio session isn't about to be deactivated anymore.
  func releaseAudioSession() async {
    stop()
    await release?.value
  }

  /// Whether the microphone may only have heard the app itself, which takes a moment to transcribe.
  func mayHaveSaid(_ phrase: String) -> Bool {
    if let endedAt = spoken.endedAt, endedAt.timeIntervalSinceNow < -2 { return false }
    return spoken.words.isSuperset(of: VoiceCommand.words(in: phrase))
  }

  private func ended() {
    spoken.endedAt = .now
    guard !sharesAudioSession else { return }
    // Brings music back to its volume.
    release = Task {
      // Something may have started since.
      guard !sharesAudioSession, !synthesizer.isSpeaking else { return }
      _ = try? await AVAudioSession.sharedInstance().deactivate(
        options: .notifyOthersOnDeactivation)
    }
  }

  /// The best voice installed for the language, in the user's region if it has one.
  private static func voice(for language: String) -> AVSpeechSynthesisVoice? {
    let current = AVSpeechSynthesisVoice.currentLanguageCode()
    return AVSpeechSynthesisVoice.speechVoices()
      .filter { $0.language.hasPrefix(language) && !$0.voiceTraits.contains(.isNoveltyVoice) }
      .max {
        ($0.language == current ? 1 : 0, $0.quality.rawValue)
          < ($1.language == current ? 1 : 0, $1.quality.rawValue)
      }
  }
}

extension StepSpeaker: AVSpeechSynthesizerDelegate {
  nonisolated func speechSynthesizer(
    _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
  ) {
    Task { @MainActor in
      // Unless the next text already started.
      if !self.synthesizer.isSpeaking { ended() }
    }
  }
}
