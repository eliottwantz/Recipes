//
//  SpeechRecognizer.swift
//  Recipes
//
//  Created by Eliott on 2025-12-31.
//

import AVFoundation
import Speech

/// Transcribes speech on the device, in the user's language.
@MainActor @Observable
final class SpeechRecognizer {
  enum State {
    case idle, preparing, listening, finishing
    /// The first use of a language downloads its model.
    case downloading(Progress)
  }

  private(set) var state = State.idle
  /// What was said since the last start, including words that may still change.
  var transcript: String { finalText + provisionalText }

  private var finalText = ""
  private var provisionalText = ""
  @ObservationIgnored private var microphone: AudioEngineController?
  @ObservationIgnored private var analyzer: SpeechAnalyzer?
  @ObservationIgnored private var results: Task<Void, any Error>?

  func start() async throws {
    guard case .idle = state else { return }
    state = .preparing
    finalText = ""
    provisionalText = ""
    do {
      try await prepareAndListen()
      state = .listening
    } catch {
      await tearDown()
      throw error
    }
  }

  func stop() async {
    guard case .listening = state else { return }
    state = .finishing
    microphone?.stop()
    // Ends the results, once the last words are final.
    try? await analyzer?.finalizeAndFinishThroughEndOfInput()
    _ = try? await results?.value
    await tearDown()
  }

  private func prepareAndListen() async throws {
    guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: .current) else {
      throw SpeechError.unsupportedLanguage
    }
    guard await AVAudioApplication.requestRecordPermission() else {
      throw SpeechError.microphoneDenied
    }

    let transcriber = SpeechTranscriber(
      locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults],
      attributeOptions: [])
    if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
      state = .downloading(request.progress)
      try await request.downloadAndInstall()
      state = .preparing
    }
    guard
      let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
    else { throw SpeechError.unsupportedLanguage }

    let analyzer = SpeechAnalyzer(modules: [transcriber])
    self.analyzer = analyzer
    results = Task {
      for try await result in transcriber.results {
        let text = String(result.text.characters)
        if result.isFinal {
          finalText += text
          provisionalText = ""
        } else {
          provisionalText = text
        }
      }
    }

    let (stream, input) = AsyncStream<AnalyzerInput>.makeStream()
    try await analyzer.start(inputSequence: stream)

    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.record, mode: .measurement)
    _ = try await session.activate()
    microphone = try AudioEngineController(format: format, input: input)
  }

  private func tearDown() async {
    microphone?.stop()
    microphone = nil
    results?.cancel()
    results = nil
    await analyzer?.cancelAndFinishNow()
    analyzer = nil
    // Lets music that was playing continue.
    _ = try? await AVAudioSession.sharedInstance().deactivate(options: .notifyOthersOnDeactivation)
    state = .idle
  }
}

enum SpeechError: LocalizedError {
  case unsupportedLanguage, microphoneDenied, noMicrophone

  var errorDescription: String? {
    switch self {
    case .unsupportedLanguage:
      String(localized: "Voice input isn't available on this device or in your language. Type your ingredients.")
    case .microphoneDenied:
      String(localized: "Allow the microphone for this app in the Settings app to use voice input.")
    case .noMicrophone:
      String(localized: "No microphone is available.")
    }
  }
}
