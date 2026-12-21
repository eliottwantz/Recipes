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

  @State private var checkedIngredients: Set<RecipeIngredient.ID> = []
  @State private var showsIngredients = false
  @State private var showsTimers = false
  @State private var timerDuration = TimerDuration()
  @State private var faceTracking = FaceTrackingManager()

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
            if FaceTrackingManager.isSupported {
              handsFreeButton
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 14)
            }
            if !TimerManager.shared.timers.isEmpty {
              TimersStrip(recipeId: recipeDetails.id) {
                showsIngredients = false
                showsTimers = true
              }
              .padding(.top, 14)
            }
            pages
            StepButtons(step: step, count: instructions.count) {
              AppRouter.shared.closeCookingScreen()
            }
          }
        }
        .padding(.bottom, showsIngredients ? geometry.size.height * 0.45 : 0)
        .animation(.easeOut(duration: 0.25), value: showsIngredients)
        .background(.black)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { AppRouter.shared.closeCookingScreen() }
          }
          ToolbarItemGroup(placement: .primaryAction) {
            timersButton(width: geometry.size.width)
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
    .preferredColorScheme(.dark)
    .toastPresenter()
    .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
      faceTracking.stop()
    }
  }

  // MARK: - Steps

  private var pages: some View {
    TabView(selection: step) {
      ForEach(Array(instructions.enumerated()), id: \.element.id) { index, instruction in
        Tab(value: index) {
          CookingStepPage(
            number: index + 1, count: instructions.count, instruction: instruction,
            ingredients: recipeDetails.ingredients(usedIn: instruction), scaleFactor: scaleFactor,
            checkedIDs: $checkedIngredients
          ) { time in
            timerDuration = TimerDuration(totalSeconds: time.totalSeconds)
            showsIngredients = false
            showsTimers = true
          }
        }
      }
    }
    .tabViewStyle(.page(indexDisplayMode: .never))
  }

  // MARK: - Timers

  private func timersButton(width: CGFloat) -> some View {
    let timerCount = TimerManager.shared.timers.count
    return Button("Start timer", systemImage: "timer") {
      showsIngredients = false
      showsTimers.toggle()
    }
    .sensoryFeedback(.success, trigger: timerCount) { $1 > $0 }
    .badge(timerCount)
    .popover(isPresented: $showsTimers) {
      TimersPopover(
        recipeDetails: recipeDetails, step: step.wrappedValue, duration: $timerDuration
      )
      // A popover keeps a margin from the screen's edges, so it can't be as wide as the screen.
      .frame(width: min(width - 32, 420))
      .fixedSize(horizontal: false, vertical: true)
      .presentationCompactAdaptation(.popover)
    }
  }

  // MARK: - Hands-free mode

  /// Turns on winking to change steps, and opening the mouth to show the ingredients. Labelled
  /// and at the top of the screen, so it's easy to find and shows when it's on.
  private var handsFreeButton: some View {
    Button {
      withAnimation(.snappy) {
        if faceTracking.isTracking {
          faceTracking.stop()
        } else {
          faceTracking.start(onGesture: handle)
          ToastManager.shared.show(
            icon: "hand.raised.fill", title: "Hands-free",
            subtitle: "Wink to change step, raise your eyebrows for its timer", tint: .green)
        }
      }
    } label: {
      HStack(spacing: 8) {
        Image(systemName: faceTracking.isTracking ? "hand.raised.fill" : "hand.raised")
          .symbolEffect(.pulse, isActive: faceTracking.isTracking)
        if faceTracking.isTracking {
          Text("Hands-free · wink to change step")
        } else {
          Text("Hands-free")
        }
      }
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(faceTracking.isTracking ? Color.green : .primary)
      .padding(.horizontal, 14)
      .padding(.vertical, 9)
      .glassEffect(
        faceTracking.isTracking ? .regular.tint(.green.opacity(0.25)).interactive() : .regular.interactive(),
        in: .capsule)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Hands-free")
    .accessibilityValue(faceTracking.isTracking ? Text("On") : Text("Off"))
    .accessibilityHint("Wink right for next, left for back, and raise your eyebrows to start the step's timer")
    .sensoryFeedback(.selection, trigger: faceTracking.isTracking)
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
      return
    }
    let duration = Duration.seconds(time.totalSeconds)
      .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    Task {
      do {
        try await TimerManager.shared.start(
          seconds: time.totalSeconds, for: recipeDetails, step: index)
        ToastManager.shared.show(
          icon: "timer", title: "Timer started", subtitle: LocalizedStringKey(duration),
          tint: .accent)
      } catch {
        ToastManager.shared.show(
          icon: "exclamationmark.triangle.fill", title: "The timer could not be started",
          subtitle: LocalizedStringKey(error.localizedDescription), tint: .red)
      }
    }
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

/// The running timers, ringing ones first in the accent color.
private struct TimersStrip: View {
  let recipeId: Recipe.ID
  let onTap: () -> Void

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(TimerManager.shared.timers) { timer in
          Button(action: onTap) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
              let hasEnded = timer.endDate <= context.date
              HStack(spacing: 10) {
                Image(systemName: hasEnded ? "bell.fill" : "timer")
                  .font(.title3.weight(.semibold))
                  .symbolEffect(.wiggle, isActive: hasEnded)
                VStack(alignment: .leading, spacing: 0) {
                  Text(timer.endDate, style: .timer)
                    .font(.title2.weight(.bold).monospacedDigit())
                  Group {
                    if timer.recipeId != recipeId {
                      Text(timer.recipeName)
                    } else if let step = timer.instructionStep {
                      Text("Step \(step + 1)")
                    }
                  }
                  .font(.caption.weight(.semibold))
                  .lineLimit(1)
                  .opacity(0.7)
                }
              }
              .foregroundStyle(hasEnded ? .black : .white)
              .padding(.horizontal, 14)
              .padding(.vertical, 8)
              .background(hasEnded ? Color.accentColor : Color.white.opacity(0.1), in: .rect(cornerRadius: 18))
            }
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.horizontal, 20)
    }
    .scrollIndicators(.hidden)
  }
}

private struct CookingStepPage: View {
  let number: Int
  let count: Int
  let instruction: RecipeInstruction
  let ingredients: [RecipeIngredient]
  let scaleFactor: Double
  @Binding var checkedIDs: Set<RecipeIngredient.ID>
  let onTimeTap: (DetectedTime) -> Void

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

        HighlightedTimeText(text: instruction.text, font: .system(.largeTitle, weight: .bold)) {
          onTimeTap($0)
        }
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
