import SQLiteData
import SwiftUI

/// One timeline for all the dishes of a meal, with when to start each step.
struct MealPlanScreen: View {
  private let planner = MealPlanner.shared

  var body: some View {
    if let plan = planner.plan {
      MealTimeline(plan: plan)
        // Loads the recipes again when another meal replaces it.
        .id(plan.recipeIds)
    } else {
      ContentUnavailableView(
        "No meal planned", systemImage: "fork.knife",
        description: Text("Choose “Cook several dishes” in the menu of your library."))
    }
  }
}

private struct MealTimeline: View {
  let plan: MealPlan
  @Fetch private var recipes: [RecipeDetails]
  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @State private var confirmsEnding = false
  @State private var showsNotificationsDenied = false
  @Environment(\.dismiss) private var dismiss

  private let planner = MealPlanner.shared

  init(plan: MealPlan) {
    self.plan = plan
    _recipes = Fetch(wrappedValue: [], MealRecipes(ids: plan.recipeIds))
  }

  private var tasks: [MealTask] { MealPlan.timeline(of: recipes, readyAt: plan.readyAt) }

  var body: some View {
    let tasks = tasks
    // Follows the clock, for what's next and what's late.
    TimelineView(.everyMinute) { context in
      List {
        Section {
          DatePicker("Ready at", selection: readyAt, displayedComponents: [.date, .hourAndMinute])
          Toggle("Remind me of each step", isOn: hasReminders)
        } footer: {
          if let warning = lateWarning(tasks, at: context.date) { warning }
        }
        if let minutes = minutesNeeded(tasks), isLate(tasks, at: context.date) {
          Section {
            Button("Start Now", systemImage: "play.fill") {
              withAnimation {
                planner.update { $0.readyAt = MealPlan.readyDate(adding: minutes) }
              }
            }
          }
        }
        Section {
          ForEach(tasks) { task in
            MealTaskRow(
              task: task, text: text(of: task), isDone: plan.done.contains(task.id),
              isDue: task.start <= context.date
            ) {
              withAnimation(.snappy) {
                planner.update { $0.done.formSymmetricDifference([task.id]) }
              }
            }
          }
        } header: {
          Text("Timeline")
        } footer: {
          Text("Steps that don't say how long they take are estimates.")
        }
        Section {
          Button("End Meal", role: .destructive) { confirmsEnding = true }
            .confirmationDialog(
              "End this meal?", isPresented: $confirmsEnding, titleVisibility: .visible
            ) {
              Button("End Meal", role: .destructive) {
                dismiss()
                planner.end()
              }
            } message: {
              Text("The timeline and its reminders are removed. Your recipes stay.")
            }
        }
      }
    }
    .navigationTitle("Meal")
    .navigationBarTitleDisplayMode(.inline)
    .toolbarVisibility(.hidden, for: .tabBar)
    .sensoryFeedback(.selection, trigger: plan.done)
    .onChange(
      of: Reminders(isOn: plan.hasReminders, done: plan.done, tasks: tasks), initial: true
    ) {
      // The recipes are still loading.
      guard !tasks.isEmpty else { return }
      planner.scheduleReminders(for: tasks)
    }
    .alert("Notifications are off", isPresented: $showsNotificationsDenied) {
    } message: {
      Text("Allow notifications for this app in the Settings app to be reminded.")
    }
  }

  private struct Reminders: Equatable {
    let isOn: Bool
    let done: Set<MealPlan.TaskID>
    let tasks: [MealTask]
  }

  private var readyAt: Binding<Date> {
    Binding { plan.readyAt } set: { date in withAnimation { planner.update { $0.readyAt = date } } }
  }

  private var hasReminders: Binding<Bool> {
    Binding {
      plan.hasReminders
    } set: { isOn in
      planner.update { $0.hasReminders = isOn }
      guard isOn else { return }
      Task {
        if await !planner.requestReminders() {
          planner.update { $0.hasReminders = false }
          showsNotificationsDenied = true
        }
      }
    }
  }

  private func text(of task: MealTask) -> String {
    guard let step = task.step else { return String(localized: "Get the ingredients ready") }
    let recipe = recipes.first { $0.id == task.id.recipeId }
    let texts = recipe?.stepTexts(metric: showsMetric) ?? []
    return (texts.indices.contains(step) ? texts[step] : task.text)
      .shownInRecipe(fahrenheitFirst: fahrenheitFirst, metric: showsMetric)
  }

  // MARK: - Being late

  /// Only before starting, since there's no point in starting over halfway.
  private func isLate(_ tasks: [MealTask], at date: Date) -> Bool {
    guard plan.done.isEmpty, let first = tasks.first else { return false }
    return first.start.timeIntervalSince(date) < -60
  }

  private func minutesNeeded(_ tasks: [MealTask]) -> Int? {
    tasks.first.map { Int((plan.readyAt.timeIntervalSince($0.start) / 60).rounded(.up)) }
  }

  private func lateWarning(_ tasks: [MealTask], at date: Date) -> Text? {
    guard isLate(tasks, at: date), let first = tasks.first else { return nil }
    return Text("You would have had to start at \(first.start.formatted(date: .omitted, time: .shortened)). Choose a later time, or start now.")
  }
}

private struct MealTaskRow: View {
  let task: MealTask
  let text: String
  let isDone: Bool
  let isDue: Bool
  let onToggle: () -> Void

  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
    layout {
      Text(task.start, format: .dateTime.hour().minute())
        .font(.headline.monospacedDigit())
        .foregroundStyle(isDue && !isDone ? Color.accentColor : .primary)
        .lineLimit(1)
        .frame(minWidth: 58, alignment: .leading)
      Button {
        AppRouter.shared.openCookingScreen(for: task.id.recipeId, step: task.step ?? 0)
      } label: {
        VStack(alignment: .leading, spacing: 4) {
          Text(task.recipeName)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
          StepText(text: text)
            .strikethrough(isDone)
          Text("\(task.minutes) min")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityHint("Opens the step in cooking mode")
      Button(action: onToggle) {
        Label("Done", systemImage: isDone ? "checkmark.circle.fill" : "circle")
          .labelStyle(AdaptiveDoneStyle(showsTitle: typeSize.isAccessibilitySize))
          .foregroundStyle(isDone ? Color.accentColor : .secondary)
          .frame(minWidth: 36, minHeight: 36)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Done")
      .accessibilityAddTraits(isDone ? .isSelected : [])
    }
    .opacity(isDone ? 0.5 : 1)
  }
}

/// With its title when it has a row to itself.
private struct AdaptiveDoneStyle: LabelStyle {
  let showsTitle: Bool

  func makeBody(configuration: LabelStyleConfiguration) -> some View {
    HStack {
      configuration.icon.font(.title2)
      if showsTitle { configuration.title }
    }
  }
}

/// The recipes of a meal, in the order they were chosen. Leaves out the ones deleted since.
private struct MealRecipes: FetchKeyRequest {
  let ids: [Recipe.ID]

  func fetch(_ db: Database) throws -> [RecipeDetails] {
    try ids.compactMap { try RecipeDetails.Request(id: $0).fetch(db) }
  }
}

/// The way back to the meal from the library.
struct MealCard: View {
  let plan: MealPlan
  @FetchAll private var recipes: [Recipe]
  @Environment(\.dynamicTypeSize) private var typeSize

  init(plan: MealPlan) {
    self.plan = plan
    _recipes = FetchAll(Recipe.where { $0.id.in(plan.recipeIds) }.order(by: \.name))
  }

  var body: some View {
    NavigationLink(value: AppRouter.Route.meal) {
      HStack(spacing: 14) {
        Image(systemName: "fork.knife")
          .font(.title3.weight(.semibold))
          .foregroundStyle(Color.accentForeground)
          .frame(width: 44, height: 44)
          .background(.tint, in: .circle)
        VStack(alignment: .leading, spacing: 2) {
          Text("Ready at \(plan.readyAt.formatted(date: .omitted, time: .shortened))")
            .font(.headline)
          Text(recipes.map(\.name).formatted(.list(type: .and)))
            .font(.subheadline)
            // The secondary style is too dim on glass in dark mode.
            .foregroundStyle(Color.primary.opacity(0.7))
            .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
        }
        .multilineTextAlignment(.leading)
        Spacer(minLength: 8)
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
      .padding(12)
      .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 16)
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    NavigationStack {
      MealPlanScreen()
        .onAppear {
          MealPlanner.shared.start(
            [SampleRecipes.risotto.id, SampleRecipes.bruschetta.id],
            readyAt: .now.addingTimeInterval(3600))
        }
    }
  }
#endif
