//
//  RecipeCookingScreen.swift
//  Recipes
//
//  Created by Eliott on 12-12-2025.
//

import SwiftUI
import TipKit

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
  /// The ingredients last asked about, lit up for as long as the toast with the answer shows.
  @State private var answer: (toast: UUID, ingredients: Set<RecipeIngredient.ID>)?
  @State private var checkedIngredients: Set<RecipeIngredient.ID> = []
  @State private var showsIngredients = false
  @State private var showsTimers = false
  @State private var faceTracking = FaceTrackingManager()
  @State private var voice = CookingVoice()
  @State private var usedHandsFree = false
  /// While the practice recipe is being cooked.
  @Environment(Tutorial.self) private var tutorial: Tutorial?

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
            steps
              .toastPresenter()
            TutorialBubble()
              .padding(.bottom, 8)
            StepButtons(step: step, count: instructions.count) {
              if let tutorial {
                tutorial.show(.finished)
              } else {
                AppRouter.shared.finishCooking(recipeDetails.id)
              }
            }
          }
        }
        .padding(.bottom, showsIngredients ? geometry.size.height * 0.45 : 0)
        .animation(.easeOut(duration: 0.25), value: showsIngredients)
        .animation(.snappy, value: TimerManager.shared.timers.isEmpty)
        .background(.black)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) {
              if tutorial == nil {
                AppRouter.shared.closeCookingScreen()
              } else {
                AppRouter.shared.closeTutorial()
              }
            }
          }
          ToolbarItem(placement: .primaryAction) { handsFreeMenu }
          ToolbarSpacer(.fixed, placement: .primaryAction)
          ToolbarItemGroup(placement: .primaryAction) {
            timersButton
            Button("Ingredients", systemImage: "list.bullet") {
              showsTimers = false
              showsIngredients.toggle()
            }
            .disabled(tutorial != nil)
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
      } onStart: {
        showsTimers = false
        ToastManager.shared.dismiss()
      }
      .presentationDetents(
        TimerManager.shared.timers.isEmpty ? [.fraction(0.65), .large] : [.large])
      .preferredColorScheme(.dark)
    }
    .preferredColorScheme(.dark)
    .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
      ToastManager.shared.dismiss()
      faceTracking.stop()
      Task { await voice.stop() }
      if tutorial == nil, !usedHandsFree {
        Task { await FaceGesturesTip.cookedByHand.donate() }
      }
    }
    .onChange(of: step.wrappedValue) { _, step in
      if voice.readsSteps { readStep() }
      tutorial?.stepChanged(to: step, isTimerRunning: hasTimer)
    }
    .onChange(of: hasTimer) { tutorial?.timersChanged(isRunning: hasTimer) }
    .onChange(of: scenePhase) { _, phase in
      switch phase {
      case .background: Task { await voice.suspend() }
      case .active: Task { await voice.resume() }
      default: break
      }
    }
  }

  // MARK: - Steps

  @ViewBuilder private var steps: some View {
    if let tutorial {
      // Not in pages, which can't be kept from being swiped.
      page(at: step.wrappedValue)
        .id(step.wrappedValue)
        .transition(.push(from: .trailing))
        .contentShape(.rect)
        .simultaneousGesture(
          DragGesture(minimumDistance: 30).onEnded { drag in
            let distance = drag.translation
            guard tutorial.lesson.allowsNextStep, tutorial.lesson != .sayNext,
              distance.width < -50, -distance.width > abs(distance.height)
            else { return }
            goToStep(step.wrappedValue + 1)
          })
    } else {
      TabView(selection: step) {
        ForEach(Array(instructions.enumerated()), id: \.element.id) { index, _ in
          Tab(value: index) { page(at: index) }
        }
      }
      .tabViewStyle(.page(indexDisplayMode: .never))
    }
  }

  private func page(at index: Int) -> some View {
    let texts = recipeDetails.stepTexts(scaledBy: scaleFactor, metric: showsMetric)
    let highlighted =
      answer.flatMap { $0.toast == ToastManager.shared.currentToast?.id ? $0.ingredients : nil } ?? []
    let instruction = instructions[index]
    return CookingStepPage(
      number: index + 1, count: instructions.count, instruction: instruction, text: texts[index],
      ingredients: recipeDetails.ingredients(usedIn: instruction), scaleFactor: scaleFactor,
      highlightedIDs: highlighted,
      timers: CookingTimer.countingDown(
        TimerManager.shared.timers, in: recipeDetails.id, step: index, at: .now),
      checkedIDs: $checkedIngredients
    ) { timeIndex, time in
      // Tapping a time in the step is asking for that timer.
      startTimer(seconds: time.totalSeconds, step: index, stepTime: timeIndex)
    }
  }

  // MARK: - Timers

  private var hasTimer: Bool {
    TimerManager.shared.timers.contains { $0.recipeId == recipeDetails.id }
  }

  private var timersButton: some View {
    let timerCount = TimerManager.shared.timers.count
    return Button("Timers", systemImage: "timer") {
      showsIngredients = false
      showsTimers = true
    }
    .sensoryFeedback(.success, trigger: timerCount) { $1 > $0 }
    .badge(timerCount)
    .disabled(tutorial != nil)
  }

  private func goToStep(_ index: Int) {
    withAnimation { step.wrappedValue = index }
  }

  /// Starts a timer without asking, for a tap on a time in the step or a gesture.
  private func startTimer(seconds: Int, step index: Int, stepTime: Int) {
    Task {
      do {
        try await TimerManager.shared.start(
          seconds: seconds, for: recipeDetails, step: index, stepTime: stepTime)
        ToastManager.shared.dismiss()
        // Whoever cooks by voice may not see the time counting down.
        if voice.isListening {
          let duration = TimersSheet.format(seconds: seconds)
          voice.answer(String(localized: "Timer started: \(duration)"))
        }
      } catch {
        // The tutorial goes on without it, and says so.
        if let tutorial { return tutorial.timerFailed() }
        ToastManager.shared.show(
          error, title: String(localized: "The timer could not be started"))
      }
    }
  }

  // MARK: - Hands-free mode

  /// The ways to cook without touching the screen. On its own in the toolbar, and green while one
  /// is on.
  private var handsFreeMenu: some View {
    let isOn = faceTracking.isTracking || voice.isListening || voice.readsSteps
    let isTaught = tutorial?.lesson == .handsFree
    return Button {
      showsHandsFreeOptions = true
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
      usedHandsFree = true
      if faceTracking.isTracking { FaceGesturesTip().invalidate(reason: .actionPerformed) }
    }
    // Not a menu: it would close as soon as the button's icon changes, after a single option.
    .popover(isPresented: $showsHandsFreeOptions) {
      VStack(alignment: .leading, spacing: 20) {
        handsFreeToggle("Read Steps Aloud", systemImage: "speaker.wave.2", isOn: readsSteps)
          .disabledInTutorial()
        handsFreeToggle(
          "Voice Control", systemImage: "mic", isOn: usesVoiceControl,
          note: voiceNote, isError: voiceError != nil)
          .disabled(!tutorial.allows(.handsFree))
        if FaceTrackingManager.isSupported {
          handsFreeToggle(
            "Face Gestures", systemImage: "face.smiling", isOn: usesGestures,
            note: faceTracking.isTracking
              ? Text("Wink to change step, raise your eyebrows for its timer") : nil)
            .disabledInTutorial()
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
          if let tutorial, voice.isListening {
            tutorial.voiceStarted()
            // It would hide the step that is about to change.
            showsHandsFreeOptions = false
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
    if let tutorial {
      guard case .next = command, tutorial.lesson.allowsNextStep else { return }
    }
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
      let ingredients = recipeDetails.ingredients(matching: food)
      if ingredients.isEmpty {
        voice.answer(String(localized: "I can't find that in the ingredients."))
      } else {
        let amounts = ingredients.map { $0.answer(scaledBy: scaleFactor, metric: showsMetric) }
        voice.speak(amounts.formatted(.list(type: .and)), in: recipeDetails.spokenLanguage)
        let toast = ToastManager.Toast(
          style: .answer, title: amounts.joined(separator: "\n"), duration: .seconds(6))
        answer = (toast.id, Set(ingredients.map(\.id)))
        ToastManager.shared.show(toast)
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
      let message = String(localized: "No time in this step to start a timer for")
      ToastManager.shared.show(
        .init(
          style: .message(icon: "timer", isError: false), title: message, duration: .seconds(4)))
      if voice.isListening { voice.answer(message) }
      return
    }
    startTimer(seconds: time.totalSeconds, step: index, stepTime: 0)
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
  /// The ingredients the user just asked about.
  let highlightedIDs: Set<RecipeIngredient.ID>
  /// The timers that are counting down, by the index of their time in the step.
  let timers: [Int: CookingTimer]
  @Binding var checkedIDs: Set<RecipeIngredient.ID>
  /// For a time without a timer.
  let onTimeTap: (Int, DetectedTime) -> Void

  /// The timer whose time was tapped.
  @State private var tappedTimer: CookingTimer?
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        // Side by side, a long section name would be split in the middle of a word.
        ViewThatFits(in: .horizontal) {
          HStack(spacing: 8) {
            stepNumber
            if let section = instruction.section {
              Text(verbatim: "·")
              Text(section)
            }
          }
          .lineLimit(1)
          VStack(alignment: .leading, spacing: 4) {
            stepNumber
            if let section = instruction.section { Text(section) }
          }
        }
        .font(.subheadline.weight(.bold).monospaced())
        .foregroundStyle(.secondary)
        .textCase(.uppercase)

        StepText(
          text: text.shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric),
          timers: timers
        ) { index, time in
          guard tutorial.allows(.timer) else { return }
          if let timer = timers[index], !timer.hasEnded(at: .now) {
            tappedTimer = timer
          } else {
            onTimeTap(index, time)
          }
        }
        .confirmationDialog(
          "Timer", isPresented: Binding { tappedTimer != nil } set: { if !$0 { tappedTimer = nil } },
          presenting: tappedTimer
        ) { timer in
          TimerActions(timer: timer, recipeId: timer.recipeId, onGoToStep: nil)
        }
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
                .disabledInTutorial()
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

  private var stepNumber: some View {
    Text("Step \(number) of \(count)")
      .foregroundStyle(.tint)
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
      .background {
        if highlightedIDs.contains(ingredient.id) {
          RoundedRectangle(cornerRadius: 14)
            .fill(.tint.opacity(0.2))
            .strokeBorder(.tint, lineWidth: 2)
            .padding(.horizontal, -10)
            .transition(.opacity)
        }
      }
      .contentShape(.rect)
      .animation(.snappy, value: highlightedIDs)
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
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  private var isLast: Bool { step >= count - 1 }

  private func nextLabel(_ title: LocalizedStringKey) -> some View {
    HStack(spacing: 10) {
      Text(title).lineLimit(1)
      Image(systemName: isLast ? "checkmark" : "arrow.right")
    }
  }

  var body: some View {
    HStack(spacing: 10) {
      Button {
        withAnimation { step -= 1 }
      } label: {
        ViewThatFits(in: .horizontal) {
          Label("Back", systemImage: "arrow.left")
            .lineLimit(1)
          Label("Back", systemImage: "arrow.left")
            .labelStyle(.iconOnly)
        }
        .font(.title3.weight(.bold))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
      }
      .foregroundStyle(.white)
      .background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
      .frame(width: 116)
      .disabled(step == 0)
      .opacity(step == 0 || tutorial != nil ? 0.4 : 1)
      .disabledInTutorial()

      Button {
        if isLast { onFinish() } else { withAnimation { step += 1 } }
      } label: {
        ViewThatFits(in: .horizontal) {
          nextLabel(isLast ? "Done" : "Next step")
          nextLabel(isLast ? "Done" : "Next")
        }
        .font(.title3.weight(.heavy))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
      }
      .foregroundStyle(.black)
      .background(.tint, in: .rect(cornerRadius: 24))
      .opacity(tutorial.allows(.timerRefused, .timerRuns, .voiceRefused, .nextStep, .lastStep) ? 1 : 0.4)
      .tutorialTarget(
        .timerRefused, .timerRuns, .voiceRefused, .nextStep, .lastStep, cornerRadius: 24)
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
