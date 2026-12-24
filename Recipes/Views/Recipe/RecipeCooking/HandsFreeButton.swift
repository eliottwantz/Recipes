import SwiftUI
import TipKit

/// The ways to cook without touching the screen. On its own in the toolbar, and green while one
/// is on.
struct HandsFreeButton: View {
  /// Passed on, because a toolbar limits the text size.
  let isLargeText: Bool
  let voice: CookingVoice
  let faceTracking: FaceTrackingManager
  /// Whether any of them was turned on.
  @Binding var wasUsed: Bool
  /// Words to expect, such as the ingredients.
  let hints: [String]
  /// Reads the current step.
  let onRead: () -> Void
  let onCommand: (VoiceCommand) -> Void
  let onGesture: (FaceTrackingManager.Gesture) -> Void

  @Environment(Tutorial.self) private var tutorial: Tutorial?
  @State private var showsOptions = false
  /// Why voice control didn't start.
  @State private var voiceError: String?

  var body: some View {
    let isOn = faceTracking.isTracking || voice.isListening || voice.readsSteps
    let isTaught = tutorial?.lesson == .handsFree
    Button {
      showsOptions = true
    } label: {
      Label("Hands-free", systemImage: isOn ? "hand.raised.fill" : "hand.raised")
        .symbolEffect(.pulse, isActive: faceTracking.isTracking || voice.isListening)
        .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 1.5)), isActive: isTaught)
        .foregroundStyle(isOn ? Color.green : .primary)
    }
    .tint(isOn ? .green : isTaught ? .tutorial : nil)
    .tutorialProminent(isTaught)
    .disabled(!tutorial.allows(.handsFree))
    .popoverTip(
      tutorial == nil && FaceTrackingManager.isSupported ? FaceGesturesTip() : nil,
      arrowEdge: .top)
    .onChange(of: isOn) {
      guard isOn else { return }
      wasUsed = true
      if faceTracking.isTracking { FaceGesturesTip().invalidate(reason: .actionPerformed) }
    }
    // Not a menu: it would close as soon as the button's icon changes, after a single option.
    .popover(isPresented: $showsOptions) {
      VStack(alignment: .leading, spacing: 20) {
        toggle("Read Steps Aloud", systemImage: "speaker.wave.2", isOn: readsSteps)
          .disabledInTutorial()
        toggle(
          "Voice Control", systemImage: "mic", isOn: usesVoiceControl, note: voiceNote,
          isError: voiceError != nil)
          .disabled(!tutorial.allows(.handsFree))
        if FaceTrackingManager.isSupported {
          toggle(
            "Face Gestures", systemImage: "face.smiling", isOn: usesGestures,
            note: faceTracking.isTracking
              ? Text("Wink to change step, raise your eyebrows for its timer") : nil)
            .disabledInTutorial()
        }
      }
      .tint(.green)
      .padding(24)
      // Fixed, because the popover measures its height before the words wrap.
      .frame(width: isLargeText ? 340 : 300)
      .presentationCompactAdaptation(.popover)
      .preferredColorScheme(.dark)
    }
    .accessibilityLabel("Hands-free")
    .accessibilityValue(isOn ? Text("On") : Text("Off"))
    .sensoryFeedback(.selection, trigger: isOn)
  }

  private func toggle(
    _ title: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>, note: Text? = nil,
    isError: Bool = false
  ) -> some View {
    Toggle(isOn: isOn) {
      HStack(spacing: 12) {
        // The words need the room at large text sizes.
        if !isLargeText {
          Image(systemName: systemImage)
            .frame(width: 28)
            .accessibilityHidden(true)
        }
        VStack(alignment: .leading, spacing: 4) {
          Text(title)
          note?
            .font(.footnote)
            .foregroundStyle(isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        }
        .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private var readsSteps: Binding<Bool> {
    Binding {
      voice.readsSteps
    } set: {
      voice.readsSteps = $0
      if $0 { onRead() } else { voice.stopSpeaking() }
    }
  }

  private var usesVoiceControl: Binding<Bool> {
    Binding {
      voice.isListening
    } set: { isOn in
      Task {
        guard isOn else { return await voice.stopListening() }
        voiceError = nil
        do {
          try await voice.startListening(hints: hints, onCommand: onCommand)
          if let tutorial, voice.isListening {
            tutorial.voiceStarted()
            // It would hide the step that is about to change.
            showsOptions = false
          }
        } catch {
          voiceError = error.localizedDescription
          tutorial?.voiceFailed()
        }
      }
    }
  }

  /// What to say once it listens, or what went wrong.
  private var voiceNote: Text? {
    if let voiceError { return Text(verbatim: voiceError) }
    guard voice.isListening else { return nil }
    return Text("Say “next”, “back”, “repeat”, “start the timer” or “how much butter?”")
  }

  /// Winking to change steps, opening the mouth to show the ingredients, and raising the eyebrows
  /// to start the step's timer.
  private var usesGestures: Binding<Bool> {
    Binding {
      faceTracking.isTracking
    } set: { isOn in
      withAnimation(.snappy) {
        guard isOn else { return faceTracking.stop() }
        faceTracking.start(onGesture: onGesture)
      }
    }
  }
}
