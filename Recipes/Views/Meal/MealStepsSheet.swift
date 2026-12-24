import SwiftUI

/// Every step of the meal with its time, to look ahead. Tapping one opens it in place.
struct MealStepsSheet: View {
  let meal: Meal

  @State private var openSteps: Set<MealTask.ID> = []
  @State private var showsDone = false
  @State private var showsTime = false
  @State private var confirmsEnding = false
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var typeSize

  private let planner = MealPlanner.shared

  var body: some View {
    NavigationStack {
      if let plan = planner.plan {
        TimelineView(.everyMinute) { _ in
          list(plan, plan.forecast(meal.dishes, timers: TimerManager.shared.timers))
        }
        .navigationTitle("All steps")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { dismiss() }
          }
        }
      }
    }
    .sheet(isPresented: $showsTime) {
      MealTimeSheet(meal: meal)
        .presentationDetents([.medium, .large])
    }
  }

  private func list(_ plan: MealPlan, _ forecast: MealForecast) -> some View {
    let all = meal.dishes.timeline(readyAt: plan.readyAt)
    let done = plan.done.compactMap { id in all.first { $0.id == id } }
    return List {
      Section {
        Button {
          showsTime = true
        } label: {
          LabeledContent("Ready at") {
            Text(forecast.readyAt, format: .dateTime.hour().minute())
              .fontWeight(.semibold)
              .foregroundStyle(.tint)
          }
        }
        .foregroundStyle(.primary)
      } footer: {
        if !plan.isFlexible, forecast.readyAt.timeIntervalSince(plan.readyAt) >= 60 {
          Text("Later than the \(plan.readyAt.formatted(date: .omitted, time: .shortened)) you chose.")
        }
      }
      Section {
        if !done.isEmpty {
          DisclosureGroup(isExpanded: $showsDone) {
            ForEach(done) { row($0, time: Text(Image(systemName: "checkmark"))).opacity(0.6) }
          } label: {
            Text("\(done.count) steps done").foregroundStyle(.secondary)
          }
        }
        if let current = plan.currentTask(in: meal.dishes) {
          row(current, time: Text("Now"), isCurrent: true)
        }
        ForEach(Array(forecast.tasks.enumerated()), id: \.element.id) { index, task in
          if index > 0 {
            breakRow(
              from: forecast.tasks[index - 1].start
                .addingTimeInterval(TimeInterval(forecast.tasks[index - 1].handsOn * 60)),
              to: task.start)
          }
          row(task, time: Text(task.start, format: .dateTime.hour().minute()))
        }
      } footer: {
        Text("Steps that don't say how long they take are estimates.")
      }
      Section {
        Button("End Meal", role: .destructive) { confirmsEnding = true }
          .confirmationDialog(
            "End this meal?", isPresented: $confirmsEnding, titleVisibility: .visible
          ) {
            Button("End Meal", role: .destructive) { AppRouter.shared.endMeal() }
          } message: {
            Text("Running timers go on, and your recipes stay.")
          }
      }
    }
  }

  @ViewBuilder private func breakRow(from start: Date, to end: Date) -> some View {
    let minutes = Int(end.timeIntervalSince(start) / 60)
    if minutes >= 2 {
      Label("\(minutes) min break", systemImage: "cup.and.saucer.fill")
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
  }

  private func row(_ task: MealTask, time: Text, isCurrent: Bool = false) -> some View {
    let isOpen = openSteps.contains(task.id)
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    return Button {
      withAnimation(.snappy) { openSteps.formSymmetricDifference([task.id]) }
    } label: {
      layout {
        time
          .font(.subheadline.weight(.semibold).monospacedDigit())
          .foregroundStyle(isCurrent ? Color.accentColor : .primary)
          .lineLimit(1)
          .frame(minWidth: 50, alignment: .leading)
        VStack(alignment: .leading, spacing: 2) {
          Text(task.recipeName)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(meal.color(of: task.id.recipeId))
            .lineLimit(1)
          StepText(text: meal.text(of: task))
            .font(.subheadline)
            .lineLimit(isOpen ? nil : 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .multilineTextAlignment(.leading)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .listRowBackground(isCurrent ? Color.accentColor.opacity(0.18) : nil)
    .accessibilityHint(isOpen ? Text(verbatim: "") : Text("Shows the whole step"))
  }
}

/// Chooses when the meal is ready.
struct MealTimeSheet: View {
  let meal: Meal
  @Environment(\.dismiss) private var dismiss
  @State private var date = Date.now

  private let planner = MealPlanner.shared

  /// When it's ready without any break.
  private var earliest: Date {
    guard var plan = planner.plan else { return .now }
    plan.isFlexible = true
    return plan.forecast(meal.dishes, timers: TimerManager.shared.timers).readyAt
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 12) {
          DatePicker(
            "Ready at", selection: $date, in: earliest..., displayedComponents: [.date, .hourAndMinute]
          )
          .datePickerStyle(.wheel)
          .labelsHidden()
          Button {
            planner.update { $0.isFlexible = true }
            dismiss()
          } label: {
            Text("As soon as possible")
              .font(.headline)
              .frame(maxWidth: .infinity, minHeight: 34)
          }
          .buttonStyle(.glass)
          .controlSize(.large)
        }
        .padding(.horizontal, 16)
      }
      .scrollBounceBehavior(.basedOnSize)
      .navigationTitle("Ready at")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button(role: .confirm) {
            planner.update { $0.setReady(at: date, meal.dishes) }
            dismiss()
          }
        }
      }
    }
    .onAppear {
      if let plan = planner.plan {
        date = plan.forecast(meal.dishes, timers: TimerManager.shared.timers).readyAt
      }
    }
  }
}
