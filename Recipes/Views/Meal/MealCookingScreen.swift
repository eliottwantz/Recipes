import SwiftUI

/// Cooks all the dishes of a meal as one: the next step is always the right thing to do now,
/// whichever dish it's for.
struct MealCookingScreen: View {
  private let planner = MealPlanner.shared

  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()
      if let plan = planner.plan {
        MealLoader(ids: plan.recipeIds) { MealCookingView(meal: $0) }
          .id(plan.recipeIds)
      }
    }
    .preferredColorScheme(.dark)
  }
}

private struct MealCookingView: View {
  let meal: Meal

  /// What changes as time passes. Everything else follows from the plan.
  private struct Tick: Equatable {
    let moment: MealMoment
    let next: Next?
  }

  private enum Next: Equatable {
    case task(MealTask.ID)
    case rest(minutes: Int)
    case ready
  }

  @State private var tick: Tick?
  @State private var isStartingTimer = false
  /// The steps the cook stays with whose timer was started, so that it's offered once.
  @State private var timedSteps: Set<MealTask.ID> = []
  @State private var checkedIngredients: Set<RecipeIngredient.ID> = []
  /// The ingredients last asked about, lit up for as long as the toast with the answer shows.
  @State private var answer: (toast: UUID, ingredients: Set<RecipeIngredient.ID>)?
  @State private var showsSteps = false
  @State private var journalEntry: JournalEntry?
  /// When the cook last heard it would be ready.
  @State private var toldReadyAt: Date?
  @State private var voice = CookingVoice()
  @State private var faceTracking = FaceTrackingManager()
  @State private var usedHandsFree = false
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var typeSize

  private let planner = MealPlanner.shared
  /// Always the latest, since the loop and voice control hold on to an older view.
  private var plan: MealPlan { planner.plan ?? MealPlan(recipeIds: [], readyAt: .now) }
  private var timers: [CookingTimer] { TimerManager.shared.timers }
  private var moment: MealMoment { plan.moment(meal.dishes, timers: timers) }

  var body: some View {
    // Read, so that the view follows it.
    let _ = tick
    let moment = moment
    NavigationStack {
      VStack(spacing: 0) {
        MealProgressBar(plan: plan, meal: meal, isFinished: moment == .finished)
          .padding(.horizontal, 20)
          .padding(.top, 6)
        page(moment)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .contentShape(.rect)
          .simultaneousGesture(swipe)
          .toastPresenter()
        VStack(spacing: 8) {
          waits
          buttons(moment)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 6)
      }
      .background(.black)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { AppRouter.shared.destination = nil }
        }
        ToolbarItem(placement: .primaryAction) {
          HandsFreeButton(
            isLargeText: typeSize.isAccessibilitySize, voice: voice, faceTracking: faceTracking,
            wasUsed: $usedHandsFree,
            hints: meal.recipes.flatMap { $0.ingredients.map(\.text.ingredientName) },
            onRead: read, onCommand: handle, onGesture: handle)
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
          Button("All steps", systemImage: "list.bullet") { showsSteps = true }
        }
      }
    }
    .sheet(isPresented: $showsSteps) {
      MealStepsSheet(meal: meal).preferredColorScheme(.dark)
    }
    .sheet(item: $journalEntry) { JournalEntryScreen(entry: $0).preferredColorScheme(.dark) }
    .task(id: meal.recipes) {
      while !Task.isCancelled {
        refresh()
        try? await Task.sleep(for: .seconds(1))
      }
    }
    .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
    .onDisappear {
      UIApplication.shared.isIdleTimerDisabled = false
      ToastManager.shared.dismiss()
      faceTracking.stop()
      Task { await voice.stop() }
    }
    .onChange(of: Shown(moment)) { _, shown in
      if voice.readsSteps { read() }
      tellIfLate()
      if case .task = shown { AccessibilityNotification.ScreenChanged().post() }
    }
    .onChange(of: reminder(for: moment), initial: true) { _, reminder in
      planner.remind(of: reminder)
    }
    .onChange(of: scenePhase) { _, phase in
      switch phase {
      case .background: Task { await voice.suspend() }
      case .active: Task { await voice.resume() }
      default: break
      }
    }
    .sensoryFeedback(.increase, trigger: Shown(moment))
  }

  /// Which page shows, whatever its countdown.
  private enum Shown: Equatable, Hashable {
    case task(MealTask.ID), rest, finished

    init(_ moment: MealMoment) {
      self =
        switch moment {
        case .task(let task): .task(task.id)
        case .rest: .rest
        case .finished: .finished
        }
    }
  }

  // MARK: - Following the clock

  private func refresh() {
    let before = plan.current
    withAnimation(.snappy) { planner.settle(meal.dishes) }
    guard before == planner.plan?.current else { return }
    let moment = moment
    var next: Next?
    if case .task(let task) = moment { next = self.next(after: task) }
    let new = Tick(moment: moment, next: next)
    if new != tick { withAnimation(.snappy) { tick = new } }
  }

  /// What the main button leads to.
  private func next(after task: MealTask) -> Next {
    var later = plan
    let now = Date.now
    later.finish(meal.dishes, waiting: waitSeconds(of: task), timers: timers, at: now)
    switch later.moment(meal.dishes, timers: timers, at: now) {
    case .task(let next): return .task(next.id)
    case .rest(let until, _):
      return .rest(minutes: max(1, Int((until.timeIntervalSince(now) / 60).rounded())))
    case .finished: return .ready
    }
  }

  /// A break only ends with an alarm when it was for a timer.
  private func reminder(for moment: MealMoment) -> MealPlanner.Reminder? {
    guard case .rest(let until, let next?) = moment, plan.waits[next.id.recipeId]?.hasTimer != true
    else { return nil }
    return .init(date: until, title: next.recipeName, body: meal.text(of: next))
  }

  /// The meal moves with the cook, who should know when it's by much.
  private func tellIfLate() {
    let readyAt = plan.forecast(meal.dishes, timers: timers).readyAt
    guard let told = toldReadyAt else { return toldReadyAt = readyAt }
    guard readyAt.timeIntervalSince(told) >= 5 * 60, moment != .finished else {
      toldReadyAt = min(told, readyAt)
      return
    }
    toldReadyAt = readyAt
    let time = readyAt.formatted(date: .omitted, time: .shortened)
    ToastManager.shared.show(
      .init(
        style: .message(icon: "clock", isError: false),
        title: String(localized: "Now ready around \(time)"), duration: .seconds(5)))
  }

  // MARK: - Pages

  @ViewBuilder private func page(_ moment: MealMoment) -> some View {
    Group {
      switch moment {
      case .task(let task): stepPage(task)
      case .rest(let until, let next): MealRestPage(until: until, next: next.map(meal.shortText))
      case .finished: MealReadyPage(meal: meal) { journalEntry = JournalEntry(id: UUID(), recipeId: $0) }
      }
    }
    .id(Shown(moment))
    .transition(.push(from: .trailing))
  }

  @ViewBuilder private func stepPage(_ task: MealTask) -> some View {
    if let details = meal.dishes[task.id.recipeId] {
      let highlighted =
        answer.flatMap { $0.toast == ToastManager.shared.currentToast?.id ? $0.ingredients : nil }
        ?? []
      CookingStepPage(
        text: meal.plainText(of: task),
        ingredients: task.step.map { details.ingredients(usedIn: details.instructions[$0]) }
          ?? details.ingredients,
        scaleFactor: 1, highlightedIDs: highlighted,
        timers: task.step.map {
          CookingTimer.countingDown(timers, in: details.id, step: $0, at: .now)
        } ?? [:],
        checkedIDs: $checkedIngredients, showsIngredientsTitle: task.step != nil
      ) { index, time in
        startTimer(for: task, seconds: time.totalSeconds, stepTime: index)
      } header: {
        DishChip(details: details, color: meal.color(of: details.id))
      }
    }
  }

  private var swipe: some Gesture {
    DragGesture(minimumDistance: 30).onEnded { drag in
      let distance = drag.translation
      guard abs(distance.width) > 60, abs(distance.width) > 2 * abs(distance.height) else { return }
      if distance.width < 0 { goOn() } else { goBack() }
    }
  }

  // MARK: - What cooks by itself

  @ViewBuilder private var waits: some View {
    let waiting = meal.recipes.filter { plan.waits[$0.id] != nil }
    if !waiting.isEmpty {
      let rows = ForEach(waiting) { details in
        MealWaitRow(
          details: details, color: meal.color(of: details.id),
          timer: plan.waits[details.id].flatMap { wait in
            timers.last { $0.recipeId == details.id && $0.instructionStep == wait.step }
          },
          end: plan.waitEnd(of: details.id, timers: timers) ?? .now,
          isBusy: plan.current != nil)
      }
      // The step needs the room.
      if waiting.count > 2 || (typeSize.isAccessibilitySize && waiting.count > 1) {
        ScrollView(.horizontal) {
          // Narrower than the screen, so each time shows and the next dish peeks in.
          HStack(spacing: 8) {
            rows.containerRelativeFrame(.horizontal) { width, _ in width * 0.85 }
          }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
      } else {
        rows
      }
    }
  }

  // MARK: - Buttons

  @ViewBuilder private func buttons(_ moment: MealMoment) -> some View {
    switch moment {
    case .task(let task):
      let offersTimer = offersTimer(task)
      HStack(spacing: 10) {
        backButton
        Button {
          if offersTimer, task.needsAttention { startStepTimer() } else { goOn() }
        } label: {
          if offersTimer, let seconds = task.timerSeconds {
            MealButtonLabel(
              title: Text("Start \(TimersSheet.format(seconds: seconds))"), systemImage: "timer",
              subtitle: task.needsAttention ? Text("Stay with this one") : subtitle(after: task))
          } else {
            MealButtonLabel(
              title: Text("Done"), systemImage: "arrow.right", subtitle: subtitle(after: task))
          }
        }
        .foregroundStyle(.black)
        .background(.tint, in: .rect(cornerRadius: 24))
        .disabled(isStartingTimer)
      }
      .buttonStyle(.plain)
      .fixedSize(horizontal: false, vertical: true)
      if offersTimer {
        Button("Go on without a timer") { finish(task, withTimer: false) }
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.secondary)
          .buttonStyle(.plain)
          .padding(.vertical, 6)
      }
    case .rest(_, let next):
      HStack(spacing: 10) {
        backButton
        Button {
          withAnimation(.snappy) { cutBreakShort(next) }
        } label: {
          let isWaiting = next.map { plan.waits[$0.id.recipeId] != nil } ?? true
          MealButtonLabel(
            title: isWaiting ? Text("It’s done already") : Text("Start it now"),
            systemImage: nil, subtitle: isWaiting ? next.map { Text($0.recipeName) } : nil)
        }
        .foregroundStyle(.white)
        .background(.white.opacity(0.16), in: .rect(cornerRadius: 24))
      }
      .buttonStyle(.plain)
      .fixedSize(horizontal: false, vertical: true)
    case .finished:
      Button {
        AppRouter.shared.endMeal()
      } label: {
        MealButtonLabel(title: Text("Finish"), systemImage: "checkmark", subtitle: nil)
      }
      .buttonStyle(.plain)
      .foregroundStyle(.black)
      .background(.tint, in: .rect(cornerRadius: 24))
      .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var backButton: some View {
    Button(action: goBack) {
      Image(systemName: "arrow.left")
        .font(.title3.weight(.bold))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
    }
    .foregroundStyle(.white)
    .background(.white.opacity(0.12), in: .rect(cornerRadius: 24))
    .frame(width: 72)
    .disabled(plan.done.isEmpty)
    .opacity(plan.done.isEmpty ? 0.4 : 1)
    .accessibilityLabel("Back")
  }

  private func subtitle(after task: MealTask) -> Text {
    switch next(after: task) {
    case .task(let id):
      let next = meal.dishes.timeline(readyAt: plan.readyAt).first { $0.id == id }
      return Text("Next: \(next.map(meal.shortText) ?? "")")
    case .rest(let minutes): return Text("Next: a \(minutes) min break")
    case .ready: return Text("Next: everything is ready")
    }
  }

  // MARK: - Actions

  /// Once: not while it runs, or after it was stopped.
  private func offersTimer(_ task: MealTask) -> Bool {
    task.timerSeconds != nil && !timedSteps.contains(task.id)
      && !timers.contains { $0.recipeId == task.id.recipeId && $0.instructionStep == task.step }
  }

  /// For how long the step goes on by itself once the cook moves on.
  private func waitSeconds(of task: MealTask) -> Int? {
    offersTimer(task) && !task.needsAttention ? task.timerSeconds : nil
  }

  /// To what comes next, with a timer for what goes on cooking.
  private func goOn() {
    switch moment {
    case .task(let task): finish(task, withTimer: true)
    case .rest, .finished: break
    }
  }

  private func finish(_ task: MealTask, withTimer: Bool) {
    guard !isStartingTimer else { return }
    let seconds = waitSeconds(of: task)
    isStartingTimer = true
    Task {
      defer { isStartingTimer = false }
      do {
        // Animated through the plan, which only changes once the timer runs.
        try await planner.finish(meal.dishes, waiting: seconds, hasTimer: seconds != nil && withTimer)
        ToastManager.shared.dismiss()
        refresh()
      } catch {
        show(error)
      }
    }
  }

  private func goBack() {
    withAnimation(.snappy) { planner.update { $0.goBack() } }
  }

  private func cutBreakShort(_ next: MealTask?) {
    if let next {
      planner.begin(next)
    } else {
      planner.endWaits()
    }
  }

  private func startTimer(for task: MealTask, seconds: Int, stepTime: Int) {
    Task {
      do {
        try await planner.startTimer(
          for: task, in: meal.dishes, seconds: seconds, stepTime: stepTime)
        withAnimation(.snappy) { _ = timedSteps.insert(task.id) }
        ToastManager.shared.dismiss()
        // Whoever cooks by voice may not see the time counting down.
        if voice.isListening {
          let duration = TimersSheet.format(seconds: seconds)
          voice.answer(String(localized: "Timer started: \(duration)"))
        }
      } catch {
        show(error)
      }
    }
  }

  private func show(_ error: any Error) {
    ToastManager.shared.show(error, title: String(localized: "The timer could not be started"))
  }

  // MARK: - Hands-free

  private func read() {
    switch moment {
    case .task(let task):
      let language = meal.dishes[task.id.recipeId]?.spokenLanguage ?? "en"
      voice.speak("\(task.recipeName). \(meal.text(of: task))", in: language)
    case .rest(let until, _):
      let minutes = max(1, Int((until.timeIntervalSinceNow / 60).rounded()))
      voice.answer(String(localized: "Nothing to do for \(minutes) min."))
    case .finished: voice.answer(String(localized: "Everything is ready"))
    }
  }

  private func handle(_ command: VoiceCommand) {
    switch command {
    case .next: goOn()
    case .back where plan.done.isEmpty: voice.answer(String(localized: "This is the first step."))
    case .back: goBack()
    case .repeatStep: read()
    case .startTimer: startStepTimer()
    case .quiet: voice.stopSpeaking()
    case .amount(let food): tellAmount(of: food)
    }
  }

  private func handle(_ gesture: FaceTrackingManager.Gesture) {
    switch gesture {
    case .rightWink: goOn()
    case .leftWink: goBack()
    case .openMouth: showsSteps.toggle()
    case .raisedEyebrows: startStepTimer()
    }
  }

  /// Without moving on.
  private func startStepTimer() {
    guard case .task(let task) = moment, let time = task.text.detectTimes().first else {
      let message = String(localized: "No time in this step to start a timer for")
      ToastManager.shared.show(
        .init(
          style: .message(icon: "timer", isError: false), title: message, duration: .seconds(4)))
      if voice.isListening { voice.answer(message) }
      return
    }
    startTimer(for: task, seconds: time.totalSeconds, stepTime: 0)
  }

  /// In the dish being cooked, and otherwise in the others.
  private func tellAmount(of food: String) {
    var current: Recipe.ID?
    if case .task(let task) = moment { current = task.id.recipeId }
    let recipes = meal.recipes.filter { $0.id == current } + meal.recipes.filter { $0.id != current }
    guard
      let (details, ingredients) = recipes.lazy.map({ ($0, $0.ingredients(matching: food)) })
        .first(where: { !$0.1.isEmpty })
    else { return voice.answer(String(localized: "I can't find that in the ingredients.")) }
    let showsMetric =
      UserDefaults.standard.object(forKey: MetricAmounts.key) as? Bool ?? MetricAmounts.isOnByDefault
    let amounts = ingredients.map { $0.answer(scaledBy: 1, metric: showsMetric) }
    voice.speak(amounts.formatted(.list(type: .and)), in: details.spokenLanguage)
    let toast = ToastManager.Toast(
      style: .answer, title: amounts.joined(separator: "\n"),
      subtitle: details.id == current ? nil : details.recipe.name, duration: .seconds(6))
    answer = (toast.id, Set(ingredients.map(\.id)))
    ToastManager.shared.show(toast)
  }
}

// MARK: - Parts

/// One segment per step in the color of its dish, filled up to the current one.
private struct MealProgressBar: View {
  let plan: MealPlan
  let meal: Meal
  let isFinished: Bool

  var body: some View {
    let left = plan.forecast(meal.dishes, timers: TimerManager.shared.timers).tasks.map(\.id)
    let current = plan.currentTask(in: meal.dishes)?.id
    let steps = plan.done + [current].compactMap(\.self) + left
    HStack(spacing: 3) {
      ForEach(steps, id: \.self) { step in
        Capsule()
          .fill(step == current ? .white : meal.color(of: step.recipeId))
          .opacity(step == current || plan.done.contains(step) ? 1 : 0.3)
          .frame(height: 5)
      }
    }
    .animation(.snappy, value: plan.done)
    .accessibilityElement()
    .accessibilityLabel(
      "Step \(min(plan.done.count + (isFinished ? 0 : 1), steps.count)) of \(steps.count)")
  }
}

/// Whose step it is.
private struct DishChip: View {
  let details: RecipeDetails
  let color: Color

  var body: some View {
    HStack(spacing: 8) {
      DishIcon(details: details, size: 30)
      Text(details.recipe.name)
        .font(.headline)
        .foregroundStyle(color)
        .lineLimit(1)
    }
    .padding(.leading, 5)
    .padding(.trailing, 14)
    .padding(.vertical, 5)
    .background(color.opacity(0.22), in: .capsule)
  }
}

private struct MealButtonLabel: View {
  let title: Text
  let systemImage: String?
  let subtitle: Text?

  var body: some View {
    VStack(spacing: 2) {
      HStack(spacing: 10) {
        title.lineLimit(subtitle == nil ? 2 : 1).minimumScaleFactor(0.7)
        if let systemImage { Image(systemName: systemImage) }
      }
      .font(.title3.weight(.heavy))
      subtitle?
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
        .opacity(0.75)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 12)
    .frame(maxWidth: .infinity, minHeight: 72)
    .contentShape(.rect)
  }
}

/// A dish that cooks by itself: how long it still takes, or that it's done.
private struct MealWaitRow: View {
  let details: RecipeDetails
  let color: Color
  /// Nil when the cook went on without one.
  let timer: CookingTimer?
  let end: Date
  /// Whether the cook is in the middle of another step.
  let isBusy: Bool

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let hasEnded = timer.map { $0.hasEnded(at: context.date) } ?? (end <= context.date)
      HStack(spacing: 10) {
        DishIcon(details: details)
        VStack(alignment: .leading, spacing: 1) {
          Text(details.recipe.name).font(.subheadline.weight(.semibold))
          if hasEnded, isBusy {
            Text("Finish this step first, it’s next").font(.footnote).opacity(0.85)
          }
        }
        .lineLimit(1)
        Spacer(minLength: 8)
        if hasEnded {
          if let timer {
            Button("Stop") { TimerManager.shared.cancel(timer.id) }
              .font(.subheadline.weight(.bold))
              .lineLimit(1)
              .padding(.horizontal, 14)
              .padding(.vertical, 7)
              .background(.white.opacity(0.25), in: .capsule)
              .buttonStyle(.plain)
              .accessibilityLabel("Stop the alarm")
          } else {
            Text("Done").font(.subheadline.weight(.bold))
          }
        } else if let timer {
          Menu {
            TimerActions(timer: timer, recipeId: timer.recipeId, onGoToStep: nil)
          } label: {
            TimerTime(timer: timer).modifier(WaitTime(color: timer.isPaused ? .secondary : color))
          }
          .buttonStyle(.plain)
          .accessibilityHint("Shows what you can do with the timer")
        } else {
          Text(timerInterval: .countdown(to: end), countsDown: true)
            .modifier(WaitTime(color: color))
        }
      }
      .padding(.leading, 9)
      .padding(.trailing, 14)
      .padding(.vertical, 9)
      .background(
        hasEnded ? Color.red.mix(with: .black, by: 0.25) : Color(white: 0.12),
        in: .rect(cornerRadius: 20))
    }
  }

  private struct WaitTime: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
      content
        .font(.title3.weight(.bold).monospacedDigit())
        .foregroundStyle(color)
        .multilineTextAlignment(.trailing)
        .lineLimit(1)
        .fixedSize()
    }
  }
}

private struct MealRestPage: View {
  let until: Date
  /// Nil when everything is ready after it.
  let next: String?

  var body: some View {
    GeometryReader { geometry in
      ScrollView {
        VStack(spacing: 14) {
          Image(systemName: "cup.and.saucer.fill")
            .font(.system(size: 44))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
          Text("Nothing to do for")
            .font(.title.bold())
          Text(timerInterval: .countdown(to: until), countsDown: true)
            .font(.system(size: 76, weight: .heavy).monospacedDigit())
            .foregroundStyle(.tint)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
          Group {
            if let next { Text("Then: \(next)") } else { Text("Then everything is ready") }
          }
          .font(.title3)
          .foregroundStyle(.secondary)
          .lineLimit(4)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }
}

private struct MealReadyPage: View {
  let meal: Meal
  let onReview: (Recipe.ID) -> Void

  var body: some View {
    GeometryReader { geometry in
      ScrollView {
        VStack(spacing: 24) {
          Image(systemName: "checkmark")
            .font(.system(size: 48, weight: .heavy))
            .foregroundStyle(.black)
            .frame(width: 108, height: 108)
            .background(.tint, in: .circle)
            .accessibilityHidden(true)
          Text("Everything is ready")
            .font(.largeTitle.bold())
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
          VStack(spacing: 10) {
            ForEach(meal.recipes) { details in
              Button {
                onReview(details.id)
              } label: {
                HStack(spacing: 12) {
                  DishIcon(details: details, size: 44)
                  VStack(alignment: .leading, spacing: 2) {
                    Text(details.recipe.name).font(.headline).lineLimit(2)
                    Text("Add a photo or a note").font(.subheadline).foregroundStyle(.secondary)
                  }
                  .multilineTextAlignment(.leading)
                  Spacer(minLength: 0)
                  Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
                }
                .padding(12)
                .background(Color(white: 0.12), in: .rect(cornerRadius: 20))
              }
              .buttonStyle(.plain)
            }
          }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: geometry.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    MealCookingScreen()
      .onAppear {
        let recipes = [SampleRecipes.curry, SampleRecipes.bruschetta]
        MealPlanner.shared.start(recipes.map(\.id), readyAt: .now)
        MealPlanner.shared.update { $0.start(MealDishes(recipes), isEarly: false) }
      }
  }
#endif
