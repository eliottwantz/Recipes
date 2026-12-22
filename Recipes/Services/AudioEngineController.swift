//
//  AudioEngineController.swift
//  Recipes
//
//  Created by Eliott on 2025-12-31.
//

import AVFoundation
import Speech

/// Feeds the microphone to a speech analyzer until stopped. Audio arrives on its own thread.
final class AudioEngineController {
  private let engine = AVAudioEngine()
  private let input: AsyncStream<AnalyzerInput>.Continuation

  /// - Parameter cancelsEcho: Whether to leave out what the device itself plays.
  init(
    format: AVAudioFormat, input: AsyncStream<AnalyzerInput>.Continuation, cancelsEcho: Bool = false
  ) throws {
    self.input = input
    let microphone = engine.inputNode
    if cancelsEcho {
      // Changes the microphone's format, so before reading it.
      try microphone.setVoiceProcessingEnabled(true)
      microphone.voiceProcessingOtherAudioDuckingConfiguration = .init(
        enableAdvancedDucking: true, duckingLevel: .min)
    }
    let microphoneFormat = microphone.outputFormat(forBus: 0)
    // The format is empty when there is no usable microphone.
    guard microphoneFormat.sampleRate > 0,
      let converter = AVAudioConverter(from: microphoneFormat, to: format)
    else { throw SpeechError.noMicrophone }

    try microphone.installAudioTap(onBus: 0, bufferSize: 4096, format: microphoneFormat) {
      buffer, _ in
      guard let converted = Self.convert(AVAudioPCMBuffer(copying: buffer), with: converter)
      else { return }
      input.yield(AnalyzerInput(buffer: converted))
    }
    engine.prepare()
    try engine.start()
  }

  func stop() {
    engine.inputNode.removeTap(onBus: 0)
    engine.stop()
    input.finish()
  }

  private static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter)
    -> AVAudioPCMBuffer?
  {
    let ratio = converter.outputFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
    guard
      let output = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity)
    else { return nil }

    // The converter asks again when it wants more, and giving it the same buffer repeats audio.
    nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
    let status = converter.convert(to: output, error: nil) { _, status in
      defer { pending = nil }
      status.pointee = pending == nil ? .noDataNow : .haveData
      return pending
    }
    return status == .error || output.frameLength == 0 ? nil : output
  }
}
