//
//  RecipeCookingScreen.swift
//  Recipes
//
//  Created by Eliott on 12-12-2025.
//

import SwiftUI

struct RecipeCookingScreen: View {
  let recipeDetails: RecipeDetails
  let scaleFactor: Double
  @Binding var currentStep: Int

  @State private var checkedIngredients: Set<RecipeIngredient.ID> = []
  @State private var showsIngredients = false
  @State private var ingredientsDetent = PresentationDetent.fraction(0.45)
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
        Group {
          if instructions.isEmpty {
            ContentUnavailableView("This recipe has no instructions", systemImage: "list.number")
          } else {
            steps
          }
        }
        .padding(.bottom, showsIngredients ? geometry.size.height * 0.45 : 0)
        .animation(.easeOut(duration: 0.25), value: showsIngredients)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { AppRouter.shared.closeCookingScreen() }
          }
          ToolbarItemGroup(placement: .primaryAction) {
            if FaceTrackingManager.isSupported { handsFreeButton }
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
        .presentationDetents([.fraction(0.45), .large], selection: $ingredientsDetent)
        .presentationDragIndicator(.hidden)
        .presentationContentInteraction(.scrolls)
        .presentationBackgroundInteraction(.enabled)
      }
    }
    .toastPresenter()
    .onDisappear { faceTracking.stop() }
  }

  // MARK: - Steps

  private var steps: some View {
    TabView(selection: step) {
      ForEach(Array(instructions.enumerated()), id: \.element.id) { index, instruction in
        Tab(value: index) {
          CookingStepView(number: index + 1, instruction: instruction) { time in
            timerDuration = TimerDuration(totalSeconds: time.totalSeconds)
            showsIngredients = false
            showsTimers = true
          }
        }
      }
    }
    .tabViewStyle(.page(indexDisplayMode: .automatic))
    .overlay(alignment: .bottom) {
      CookingStepButtons(step: step, stepCount: instructions.count)
    }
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
      .frame(width: width)
      .presentationCompactAdaptation(.popover)
    }
  }

  // MARK: - Hands-free mode

  private var handsFreeButton: some View {
    Button(
      "Hands Free",
      systemImage: faceTracking.isTracking ? "hand.raised.fill" : "hand.raised.slash"
    ) {
      if faceTracking.isTracking {
        faceTracking.stop()
        ToastManager.shared.show(
          icon: "hand.raised.slash", title: "Hands Free", subtitle: "Disabled")
      } else {
        faceTracking.start(onGesture: handle)
        ToastManager.shared.show(
          icon: "hand.raised.fill", title: "Hands Free", subtitle: "Enabled", tint: .green)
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
    case .rightWink, .leftWink:
      break
    }
  }
}

private struct CookingStepView: View {
  let number: Int
  let instruction: RecipeInstruction
  let onTimeTap: (DetectedTime) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack {
        Text("Step \(number)")
        if let section = instruction.section {
          Text(verbatim: "· \(section)")
        }
      }
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(.secondary)

      ScrollView {
        HighlightedTimeText(text: instruction.text, font: .title3.weight(.semibold)) {
          onTimeTap($0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .scrollBounceBehavior(.basedOnSize, axes: .vertical)
      .scrollIndicators(.hidden)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(.horizontal, 30)
    .padding(.top, 20)
    .padding(.bottom, 70)
  }
}

private struct CookingStepButtons: View {
  @Binding var step: Int
  let stepCount: Int

  var body: some View {
    HStack {
      if step > 0 {
        button("Previous step", systemImage: "arrow.left") { step -= 1 }
      }
      Spacer()
      if step < stepCount - 1 {
        button("Next step", systemImage: "arrow.right") { step += 1 }
      }
    }
    .sensoryFeedback(trigger: step) { $1 > $0 ? .increase : .decrease }
    .padding(.horizontal, 30)
  }

  private func button(
    _ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void
  ) -> some View {
    Button {
      withAnimation { action() }
    } label: {
      Label(title, systemImage: systemImage)
        .labelStyle(.iconOnly)
        .font(.title2.bold())
        .foregroundStyle(Color.accentContrasting)
    }
    .buttonStyle(.glassProminent)
    .buttonBorderShape(.circle)
    .controlSize(.large)
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    @Previewable @State var currentStep = 0
    RecipeCookingScreen(
      recipeDetails: SampleRecipes.risotto, scaleFactor: 1, currentStep: $currentStep)
  }
#endif
