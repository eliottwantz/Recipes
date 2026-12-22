//
//  RecipeCookingScreen.swift
//  Recipes
//
//  Created by Eliott on 12-12-2025.
//

import SwiftUI

/// One step at a time, in large type with big buttons, readable from across the counter.
struct RecipeCookingScreen: View {
  let recipeDetails: RecipeDetails
  let scaleFactor: Double
  @Binding var currentStep: Int

  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @State private var showsHandsFreeOptions = false
  /// Why voice control didn't start.
  @State private var voiceError: String?
  @State private var checkedIngredients: Set<RecipeIngredient.ID> = []
  @State private var showsIngredients = false
  @State private var showsTimers = false
  @State private var faceTracking = FaceTrackingManager()
  @State private var voice = CookingVoice()

  private var instructions: [RecipeInstruction] { recipeDetails.instructions }

  /// Links can name any step, and another device can shorten the recipe while it is open.
  private var step: Binding<Int> {
    Binding {
      max(0, min(currentStep, instructions.count - 1))
    } set: {
      currentStep = $0
    }
  }

  var body: some View {
    GeometryReader { geometry in
      NavigationStack {
        VStack(spacing: 0) {
          if instructions.isEmpty {
            ContentUnavailableView("This recipe has no steps", systemImage: "list.number")
          } else {
            StepProgress(step: step.wrappedValue, count: instructions.count)
              .padding(.horizontal, 20)
              .padding(.top, 6)
            if !TimerManager.shared.timers.isEmpty {
              TimerPills(recipeId: recipeDetails.id, onGoToStep: goToStep)
                .padding(.top, 12)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            pages
            StepButtons(step: step, count: instructions.count) {
              AppRouter.shared.finishCooking(recipeDetails.id)
            }
          }
        }
        .padding(.bottom, showsIngredients ? geometry.size.height * 0.45 : 0)
        .animation(.easeOut(duration: 0.25), value: showsIngredients)
        .animation(.snappy, value: TimerManager.shared.timers.isEmpty)
        .background(.black)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { AppRouter.shared.closeCookingScreen() }
          }
          ToolbarItem(placement: .primaryAction) { handsFreeMenu }
          ToolbarSpacer(.fixed, placement: .primaryAction)
          ToolbarItemGroup(placement: .primaryAction) {
            timersButton
            Button("Ingredients", systemImage: "list.bullet") {
              showsTimers = false
              showsIngredients.toggle()
            }
          }
        }
      }
      .sheet(isPresented: $showsIngredients) {
        CookingIngredientsView(
          ingredients: recipeDetails.ingredients, scaleFactor: scaleFactor,
          checkedIDs: $checkedIngredients
        )
        .presentationDetents([.fraction(0.45), .large])
        .presentationDragIndicator(.hidden)
        .presentationContentInteraction(.scrolls)
        .presentationBackgroundInteraction(.enabled)
      }
    }
    // Not on the same view as the ingredients sheet, which may still be closing.
    .sheet(isPresented: $showsTimers) {
      TimersSheet(recipeDetails: recipeDetails, step: step.wrappedValue) { index in
        showsTimers = false
        goToStep(index)
      } onStart: { seconds in
        showsTimers = false
        showStartedToast(seconds: seconds)
      }
      .presentationDetents(
        TimerManager.shared.timers.isEmpty ? [.fraction(0.65), .large] : [.large])
      .preferredColorScheme(.dark)
    }
    .preferredColorScheme(.dark)
    .toastPresenter()
    .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
      faceTracking.stop()
      Task { await voice.stop() }
    }
    .onChange(of: step.wrappedValue) { if voice.readsSteps { readStep() } }
    .onChange(of: scenePhase) { _, phase in
      switch phase {
      case .background: Task { await voice.suspend() }
      case .active: Task { await voice.resume() }
      default: break
      }
    }
  }

  // MARK: - Steps

  private var pages: some View {
    let texts = recipeDetails.stepTexts(scaledBy: scaleFactor, metric: showsMetric)
    return TabView(selection: step) {
      ForEach(Array(instructions.enumerated()), id: \.element.id) { index, instruction in
        Tab(value: index) {
          CookingStepPage(
            number: index + 1, count: instructions.count, instruction: instruction,
            text: texts[index],
            ingredients: recipeDetails.ingredients(usedIn: instruction), scaleFactor: scaleFactor,
            checkedIDs: $checkedIngredients
          ) { time in
            // Tapping a time in the step is asking for that timer.
            startTimer(seconds: time.totalSeconds, step: index)
          }
        }
      }
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
  }

  // MARK: - Timers

  private var timersButton: some View {
    let timerCount = TimerManager.shared.timers.count
    return Button("Timers", systemImage: "timer") {
      showsIngredients = false
      showsTimers = true
    }
    .sensoryFeedback(.success, trigger: timerCount) { $1 > $0 }
    .badge(timerCount)
  }

  private func goToStep(_ index: Int) {
    withAnimation { step.wrappedValue = index }
  }

  /// Starts a timer without asking, for a tap on a time in the step or a gesture.
  private func startTimer(seconds: Int, step index: Int) {
    Task {
      do {
        try await TimerManager.shared.start(seconds: seconds, for: recipeDetails, step: index)
        showStartedToast(seconds: seconds)
      } catch {
        ToastManager.shared.show(
          icon: "exclamationmark.triangle.fill", title: "The timer could not be started",
          subtitle: LocalizedStringKey(error.localizedDescription), tint: .red)
      }
    }
  }

  private func showStartedToast(seconds: Int) {
    let duration = Duration.seconds(seconds)
      .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    ToastManager.shared.show(
      icon: "timer", title: "Timer started", subtitle: LocalizedStringKey(duration), tint: .accent)
    // Whoever cooks by voice may not see the screen.
    if voice.isListening { voice.answer(String(localized: "Timer started: \(duration)")) }
  }

  // MARK: - Hands-free mode

  /// The ways to cook without touching the screen. On its own in the toolbar, and green while one
  /// is on.
  private var handsFreeMenu: some View {
    let isOn = faceTracking.isTracking || voice.isListening || voice.readsSteps
    return Button {
      showsHandsFreeOptions = true
    } label: {
      Label("Hands-free", systemImage: isOn ? "hand.raised.fill" : "hand.raised")
        .symbolEffect(.pulse, isActive: faceTracking.isTracking || voice.isListening)
        .foregroundStyle(isOn ? Color.green : .primary)
    }
    .tint(isOn ? .green : nil)
    // Not a menu: it would close as soon as the button's icon changes, after a single option.
    .popover(isPresented: $showsHandsFreeOptions) {
      VStack(alignment: .leading, spacing: 20) {
        handsFreeToggle("Read Steps Aloud", systemImage: "speaker.wave.2", isOn: readsSteps)
        handsFreeToggle(
          "Voice Control", systemImage: "mic", isOn: usesVoiceControl,
          note: voiceNote, isError: voiceError != nil)
        if FaceTrackingManager.isSupported {
          handsFreeToggle(
            "Face Gestures", systemImage: "face.smiling", isOn: usesGestures,
            note: faceTracking.isTracking
              ? Text("Wink to change step, raise your eyebrows for its timer") : nil)
        }
      }
      .tint(.green)
      .padding(24)
      // Fixed, because the popover measures its height before the words wrap.
      .frame(width: dynamicTypeSize.isAccessibilitySize ? 340 : 300)
      .presentationCompactAdaptation(.popover)
      .preferredColorScheme(.dark)
    }
    .accessibilityLabel("Hands-free")
    .accessibilityValue(isOn ? Text("On") : Text("Off"))
    .sensoryFeedback(.selection, trigger: isOn)
  }

  private func handsFreeToggle(
    _ title: LocalizedStringKey, systemImage: String, isOn: Binding<Bool>, note: Text? = nil,
    isError: Bool = false
  ) -> some View {
    Toggle(isOn: isOn) {
      HStack(spacing: 12) {
        // The words need the room at large text sizes.
        if !dynamicTypeSize.isAccessibilitySize {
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
      if $0 { readStep() } else { voice.stopSpeaking() }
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
          let hints = recipeDetails.ingredients.map(\.text.ingredientName)
          try await voice.startListening(hints: hints, onCommand: handle)
        } catch {
          voiceError = error.localizedDescription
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
        faceTracking.start(onGesture: handle)
      }
    }
  }

  private func readStep() {
    let index = step.wrappedValue
    guard instructions.indices.contains(index) else { return }
    let text = recipeDetails.stepTexts(scaledBy: scaleFactor, metric: showsMetric)[index]
      .shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric)
    voice.speak(text, in: recipeDetails.spokenLanguage)
  }

  private func handle(_ command: VoiceCommand) {
    switch command {
    case .next where step.wrappedValue < instructions.count - 1:
      withAnimation { step.wrappedValue += 1 }
    case .next:
      voice.answer(String(localized: "This is the last step."))
    case .back where step.wrappedValue > 0:
      withAnimation { step.wrappedValue -= 1 }
    case .back:
      voice.answer(String(localized: "This is the first step."))
    case .repeatStep:
      readStep()
    case .startTimer:
      startStepTimer()
    case .quiet:
      voice.stopSpeaking()
    case .amount(let food):
      let amounts = recipeDetails.amounts(of: food, scaledBy: scaleFactor, metric: showsMetric)
      if amounts.isEmpty {
        voice.answer(String(localized: "I can't find that in the ingredients."))
      } else {
        let text = amounts.formatted(.list(type: .and))
        voice.speak(text, in: recipeDetails.spokenLanguage)
        ToastManager.shared.show(
          icon: "scalemass", title: LocalizedStringKey(text), tint: .accent, duration: 4)
      }
    }
  }

  private func handle(_ gesture: FaceTrackingManager.Gesture) {
    switch gesture {
    case .rightWink where step.wrappedValue < instructions.count - 1:
      withAnimation { step.wrappedValue += 1 }
    case .leftWink where step.wrappedValue > 0:
      withAnimation { step.wrappedValue -= 1 }
    case .openMouth:
      showsTimers = false
      showsIngredients.toggle()
    case .raisedEyebrows:
      startStepTimer()
    case .rightWink, .leftWink:
      break
    }
  }

  /// Starts a timer for the first time the step mentions, without asking: hands are busy.
  private func startStepTimer() {
    let index = step.wrappedValue
    guard instructions.indices.contains(index),
      let time = instructions[index].text.detectTimes().first
    else {
      ToastManager.shared.show(icon: "timer", title: "No time in this step to start a timer for")
      if voice.isListening {
        voice.answer(String(localized: "No time in this step to start a timer for"))
      }
      return
    }
    startTimer(seconds: time.totalSeconds, step: index)
  }
}

/// One segment per step, filled up to the current one.
private struct StepProgress: View {
  let step: Int
  let count: Int

  var body: some View {
    HStack(spacing: 4) {
      ForEach(0..<count, id: \.self) { index in
        Capsule()
          .fill(index < step ? Color.accentColor : index == step ? .white : .white.opacity(0.2))
          .frame(height: 5)
      }
    }
    .animation(.snappy, value: step)
    .accessibilityElement()
    .accessibilityLabel("Step \(step + 1) of \(count)")
  }
}

private struct CookingStepPage: View {
  let number: Int
  let count: Int
  let instruction: RecipeInstruction
  /// The instruction's text with the amounts of its ingredients.
  let text: String
  let ingredients: [RecipeIngredient]
  let scaleFactor: Double
  @Binding var checkedIDs: Set<RecipeIngredient.ID>
  let onTimeTap: (DetectedTime) -> Void

  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack(spacing: 8) {
          Text("Step \(number) of \(count)")
            .foregroundStyle(.tint)
          if let section = instruction.section {
            Text(verbatim: "·")
            Text(section)
          }
        }
        .font(.subheadline.weight(.bold).monospaced())
        .foregroundStyle(.secondary)
        .textCase(.uppercase)

        StepText(
          text: text.shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric),
          onTimeTap: onTimeTap
        )
        .font(.system(.largeTitle, weight: .bold))
        .frame(maxWidth: .infinity, alignment: .leading)

        if !ingredients.isEmpty {
          VStack(alignment: .leading, spacing: 4) {
            Text("This step uses")
              .font(.caption.weight(.bold).monospaced())
              .textCase(.uppercase)
              .foregroundStyle(.secondary)
              .padding(.bottom, 4)
            ForEach(ingredients) { ingredient in
              ingredientRow(ingredient)
            }
          }
          .padding(.top, 10)
        }
      }
      .padding(.horizontal, 22)
      .padding(.top, 22)
      .padding(.bottom, 20)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollIndicators(.hidden)
  }

  private func ingredientRow(_ ingredient: RecipeIngredient) -> some View {
    let isChecked = checkedIDs.contains(ingredient.id)
    return Button {
      withAnimation(.snappy) { checkedIDs.formSymmetricDifference([ingredient.id]) }
    } label: {
      HStack(spacing: 12) {
        Image(systemName: isChecked ? "checkmark.square.fill" : "square")
          .font(.title2)
          .foregroundStyle(isChecked ? Color.accentColor : .secondary)
          .accessibilityHidden(true)
        IngredientText(ingredient.text, scaleFactor: scaleFactor)
          .font(.title3.weight(.semibold))
          .strikethrough(isChecked)
          .opacity(isChecked ? 0.45 : 1)
          .multilineTextAlignment(.leading)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.vertical, 6)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isChecked ? .isSelected : [])
  }
}

/// A small Back button and a large Next button, easy to hit with a knuckle.
private struct StepButtons: View {
  @Binding var step: Int
  let count: Int
  let onFinish: () -> Void

  private var isLast: Bool { step >= count - 1 }

  var body: some View {
    HStack(spacing: 10) {
      Button {
        withAnimation { step -= 1 }
      } label: {
        Label("Back", systemImage: "arrow.left")
          .font(.title3.weight(.bold))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .contentShape(.rect)
      }
      .foregroundStyle(.white)
      .background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
      .frame(width: 116)
      .disabled(step == 0)
      .opacity(step == 0 ? 0.4 : 1)

      Button {
        if isLast { onFinish() } else { withAnimation { step += 1 } }
      } label: {
        HStack(spacing: 10) {
          Text(isLast ? "Done" : "Next step")
          Image(systemName: isLast ? "checkmark" : "arrow.right")
        }
        .font(.title3.weight(.heavy))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
      }
      .foregroundStyle(.black)
      .background(.tint, in: .rect(cornerRadius: 24))
    }
    .buttonStyle(.plain)
    .frame(height: 76)
    .padding(.horizontal, 16)
    .padding(.top, 8)
    .padding(.bottom, 6)
    .sensoryFeedback(trigger: step) { $1 > $0 ? .increase : .decrease }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    @Previewable @State var currentStep = 0
    RecipeCookingScreen(
      recipeDetails: SampleRecipes.risotto, scaleFactor: 1, currentStep: $currentStep)
  }
#endif
