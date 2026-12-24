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
  @Environment(\.dynamicTypeSize) private var typeSize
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
          ToolbarItem(placement: .primaryAction) { handsFreeButton }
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
      text: texts[index],
      ingredients: recipeDetails.ingredients(usedIn: instruction), scaleFactor: scaleFactor,
      highlightedIDs: highlighted,
      timers: CookingTimer.countingDown(
        TimerManager.shared.timers, in: recipeDetails.id, step: index, at: .now),
      checkedIDs: $checkedIngredients
    ) { timeIndex, time in
      // Tapping a time in the step is asking for that timer.
      startTimer(seconds: time.totalSeconds, step: index, stepTime: timeIndex)
    } header: {
      RecipeStepHeader(number: index + 1, count: instructions.count, section: instruction.section)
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

  private var handsFreeButton: some View {
    HandsFreeButton(
      isLargeText: typeSize.isAccessibilitySize, voice: voice, faceTracking: faceTracking, wasUsed: $usedHandsFree,
      hints: recipeDetails.ingredients.map(\.text.ingredientName), onRead: readStep,
      onCommand: handle, onGesture: handle)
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
