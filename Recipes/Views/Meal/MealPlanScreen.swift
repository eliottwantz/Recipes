import SQLiteData
import SwiftUI

/// A meal before it's cooked: when it's ready, and when each dish needs the cook.
struct MealPlanScreen: View {
  private let planner = MealPlanner.shared

  var body: some View {
    if let plan = planner.plan {
      MealLoader(ids: plan.recipeIds) { MealPlanView(plan: plan, meal: $0) }
        // Loads the recipes again when another meal replaces it.
        .id(plan.recipeIds)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
    } else {
      ContentUnavailableView(
        "No meal planned", systemImage: "fork.knife",
        description: Text("Choose “Cook several dishes” in the menu of your library."))
    }
  }
}

private struct MealPlanView: View {
  let plan: MealPlan
  let meal: Meal

  @State private var showsSteps = false
  @State private var showsTime = false
  @State private var showsNotificationsDenied = false
  @Environment(\.dynamicTypeSize) private var typeSize

  private let planner = MealPlanner.shared
  /// Long enough to do something else first.
  private static let earliness: TimeInterval = 5 * 60

  var body: some View {
    // Follows the clock, for when it can be ready.
    TimelineView(.everyMinute) { context in
      let forecast = plan.forecast(
        meal.dishes, timers: TimerManager.shared.timers, at: context.date)
      let start = forecast.tasks.first?.start ?? context.date
      ScrollView {
        VStack(alignment: .leading, spacing: 20) {
          artwork
          time(forecast, at: context.date)
          MealChart(meal: meal, tasks: forecast.tasks, end: forecast.readyAt) {
            showsSteps = true
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
      }
      .safeAreaBar(edge: .bottom) {
        buttons(start: start, readyAt: forecast.readyAt, now: context.date)
      }
      .onChange(of: reminder(at: start, readyAt: forecast.readyAt), initial: true) { _, reminder in
        // Cooking has its own.
        if !plan.isCooking { planner.remind(of: reminder) }
      }
    }
    .background(Color.screenBackground)
    .sheet(isPresented: $showsSteps) { MealStepsSheet(meal: meal) }
    .sheet(isPresented: $showsTime) {
      MealTimeSheet(meal: meal)
        .presentationDetents([.medium, .large])
    }
    .alert("Notifications are off", isPresented: $showsNotificationsDenied) {
    } message: {
      Text("Allow notifications for this app in the Settings app to be reminded.")
    }
  }

  private var artwork: some View {
    HStack(spacing: 8) {
      ForEach(meal.recipes) { details in
        RecipeArtwork(photo: details.photos.first?.photoData, recipe: details.recipe)
          .frame(height: 116)
          .clipShape(.rect(cornerRadius: 24))
      }
    }
  }

  // MARK: - Time

  private func time(_ forecast: MealForecast, at now: Date) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text("Everything ready at")
        .font(.headline)
        .foregroundStyle(.secondary)
      HStack(spacing: 10) {
        Button {
          showsTime = true
        } label: {
          VStack(alignment: .leading, spacing: 0) {
            Text(forecast.readyAt, format: .dateTime.hour().minute())
              .font(.system(size: 52, weight: .bold).monospacedDigit())
              .lineLimit(1)
              .minimumScaleFactor(0.6)
              .contentTransition(.numericText())
            if !Calendar.current.isDate(forecast.readyAt, inSameDayAs: now) {
              Text(forecast.readyAt, format: .dateTime.weekday(.wide).day().month())
                .font(.headline)
            }
          }
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Changes when it’s ready")
        Spacer(minLength: 0)
        if !plan.isCooking {
          step("Earlier", systemImage: "minus", by: -1, forecast: forecast, now: now)
          step("Later", systemImage: "plus", by: 1, forecast: forecast, now: now)
        }
      }
    }
    .sensoryFeedback(.selection, trigger: plan.readyAt)
  }

  /// To the next five minutes. As early as it can be ready, it's flexible again.
  private func step(
    _ title: LocalizedStringKey, systemImage: String, by direction: Double, forecast: MealForecast,
    now: Date
  ) -> some View {
    let shown = forecast.readyAt.timeIntervalSinceReferenceDate / 300
    let next = direction > 0 ? (shown + 0.01).rounded(.up) : (shown - 0.01).rounded(.down)
    let date = Date(timeIntervalSinceReferenceDate: next * 300)
    let isEarliest = plan.isFlexible || (forecast.tasks.first?.start ?? now) <= now
    return Button(title, systemImage: systemImage) {
      withAnimation(.snappy) { planner.update { $0.setReady(at: date, meal.dishes) } }
    }
    .labelStyle(.iconOnly)
    .font(.title3.weight(.bold))
    .frame(width: 46, height: 46)
    .background(Color.cardBackground, in: .circle)
    .buttonStyle(.plain)
    .buttonRepeatBehavior(.enabled)
    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    .disabled(direction < 0 && isEarliest)
  }

  // MARK: - Starting

  private func buttons(start: Date, readyAt: Date, now: Date) -> some View {
    let isEarly = start.timeIntervalSince(now) > Self.earliness
    return VStack(spacing: 4) {
      if plan.isCooking {
        primary("Continue cooking", systemImage: "play.fill") { AppRouter.shared.openMealCooking() }
      } else if isEarly {
        if plan.hasReminder {
          primary("Reminder at \(start.formatted(date: .omitted, time: .shortened))", systemImage: "checkmark") {
            planner.update { $0.hasReminder = false }
          }
        } else {
          primary("Remind me at \(start.formatted(date: .omitted, time: .shortened))", systemImage: "bell.fill", action: setReminder)
        }
        Button("Start now instead") { cook(isEarly: true) }
          .font(.body.weight(.medium))
          .padding(12)
          .buttonStyle(.plain)
          .foregroundStyle(.secondary)
      } else {
        primary("Start cooking", systemImage: "play.fill") { cook(isEarly: false) }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 4)
  }

  private func primary(
    _ title: LocalizedStringKey, systemImage: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Label(title, systemImage: systemImage)
        .font(.headline)
        .foregroundStyle(Color.accentForeground)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
    .buttonStyle(.glassProminent)
    .controlSize(.large)
  }

  private func cook(isEarly: Bool) {
    planner.remind(of: nil)
    planner.update { $0.start(meal.dishes, isEarly: isEarly) }
    AppRouter.shared.openMealCooking()
  }

  private func setReminder() {
    Task {
      if await planner.requestReminders() {
        withAnimation { planner.update { $0.hasReminder = true } }
      } else {
        showsNotificationsDenied = true
      }
    }
  }

  private func reminder(at start: Date, readyAt: Date) -> MealPlanner.Reminder? {
    guard plan.hasReminder else { return nil }
    let time = readyAt.formatted(date: .omitted, time: .shortened)
    return .init(
      date: start, title: String(localized: "Time to start cooking"),
      body: String(localized: "Everything will be ready at \(time)."))
  }
}

/// A line for each dish, with when it needs the cook and when it cooks by itself.
private struct MealChart: View {
  let meal: Meal
  let tasks: [MealTask]
  let end: Date
  let onShowSteps: () -> Void

  var body: some View {
    let start = tasks.first?.start ?? end
    VStack(alignment: .leading, spacing: 16) {
      ForEach(meal.recipes) { details in
        let color = meal.color(of: details.id)
        let own = tasks.filter { $0.id.recipeId == details.id }
        VStack(alignment: .leading, spacing: 6) {
          Text(details.recipe.name)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
          lane(own, color: color, from: start)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(
          own.first.map { Text("Starts at \($0.start.formatted(date: .omitted, time: .shortened))") }
            ?? Text(verbatim: ""))
      }
      HStack {
        Text(start, format: .dateTime.hour().minute())
        Spacer()
        Text(end, format: .dateTime.hour().minute())
      }
      .font(.footnote.weight(.medium).monospacedDigit())
      .foregroundStyle(.secondary)
      .accessibilityHidden(true)
      Divider()
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 16) { legend }
        VStack(alignment: .leading, spacing: 6) { legend }
      }
      .font(.footnote)
      .foregroundStyle(.secondary)
      .accessibilityHidden(true)
      Button(action: onShowSteps) {
        HStack {
          Text("See all \(tasks.count) steps").lineLimit(1)
          Spacer()
          Image(systemName: "chevron.right").font(.footnote.weight(.bold))
        }
        .font(.subheadline.weight(.semibold))
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .foregroundStyle(.tint)
    }
    .padding(18)
    .background(Color.cardBackground, in: .rect(cornerRadius: 24))
  }

  @ViewBuilder private var legend: some View {
    legend("You cook", opacity: 1)
    legend("It cooks by itself", opacity: Self.waitOpacity)
  }

  private func legend(_ title: LocalizedStringKey, opacity: Double) -> some View {
    HStack(spacing: 6) {
      RoundedRectangle(cornerRadius: 4).fill(.secondary.opacity(opacity)).frame(width: 16, height: 12)
      Text(title).lineLimit(1)
    }
  }

  private static let waitOpacity = 0.3

  private func lane(_ tasks: [MealTask], color: Color, from start: Date) -> some View {
    GeometryReader { geometry in
      let scale = geometry.size.width / max(1, end.timeIntervalSince(start))
      ForEach(tasks) { task in
        let x = task.start.timeIntervalSince(start) * scale
        let width = Double(task.minutes * 60) * scale
        let busy = Double(task.handsOn * 60) * scale
        ZStack(alignment: .leading) {
          RoundedRectangle(cornerRadius: 6).fill(color.opacity(Self.waitOpacity))
          RoundedRectangle(cornerRadius: 6).fill(color).frame(width: max(2, busy - 1.5))
        }
        .frame(width: max(2, width - 1.5))
        .offset(x: x)
      }
    }
    .frame(height: 26)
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
    Button {
      AppRouter.shared.openMeal()
    } label: {
      HStack(spacing: 14) {
        Image(systemName: plan.isCooking ? "play.fill" : "fork.knife")
          .font(.title3.weight(.semibold))
          .foregroundStyle(Color.accentForeground)
          .frame(width: 44, height: 44)
          .background(.tint, in: .circle)
        VStack(alignment: .leading, spacing: 2) {
          title.font(.headline)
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

  private var title: Text {
    if plan.isCooking {
      Text("Continue cooking")
    } else if plan.isFlexible {
      Text("Your meal")
    } else {
      Text("Ready at \(plan.readyAt.formatted(date: .omitted, time: .shortened))")
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    NavigationStack {
      MealPlanScreen()
        .onAppear {
          MealPlanner.shared.start(
            [SampleRecipes.curry.id, SampleRecipes.bruschetta.id], readyAt: .now)
        }
    }
  }
#endif
