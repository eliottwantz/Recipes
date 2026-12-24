import Foundation
import SwiftUI
import UserNotifications
import os

/// Keeps the meal being cooked on this device, and reminds the user to start and to come back.
@MainActor @Observable
final class MealPlanner {
  static let shared = MealPlanner()

  private(set) var plan: MealPlan? {
    didSet {
      if let plan, let data = try? JSONEncoder().encode(plan) {
        UserDefaults.standard.set(data, forKey: Self.key)
      } else {
        UserDefaults.standard.removeObject(forKey: Self.key)
      }
    }
  }

  private static let key = "mealPlan"
  private static let notificationPrefix = "meal-"

  private init() {
    plan = UserDefaults.standard.data(forKey: Self.key)
      .flatMap { try? JSONDecoder().decode(MealPlan.self, from: $0) }
  }

  /// The changes to the reminder, one after the other so that an older one can't undo a newer one.
  private var reminderTask: Task<Void, Never>?

  func start(_ recipeIds: [Recipe.ID], readyAt: Date) {
    plan = MealPlan(recipeIds: recipeIds, readyAt: readyAt)
  }

  func update(_ change: (inout MealPlan) -> Void) {
    guard var changed = plan else { return }
    change(&changed)
    if changed != plan { plan = changed }
  }

  func end() {
    plan = nil
    remind(of: nil)
  }

  // MARK: - Cooking

  private var timers: [CookingTimer] { TimerManager.shared.timers }

  /// Done with the current step, which goes on cooking for some time.
  /// - Parameter hasTimer: Starts a timer for it.
  func finish(_ dishes: MealDishes, waiting seconds: Int? = nil, hasTimer: Bool = false)
    async throws
  {
    guard let task = plan?.currentTask(in: dishes) else { return }
    if let seconds, hasTimer { try await startTimer(for: task, in: dishes, seconds: seconds) }
    // Changed while the timer started.
    guard plan?.current == task.id else { return }
    if seconds == nil {
      // What the cook stayed with is done, even if its timer isn't.
      stopTimers { $0.recipeId == task.id.recipeId && $0.instructionStep == task.step && task.needsAttention }
    }
    // Whoever moves on has heard them.
    stopTimers { $0.hasEnded(at: .now) }
    update { $0.finish(dishes, waiting: seconds, hasTimer: hasTimer, timers: timers) }
  }

  func startTimer(for task: MealTask, in dishes: MealDishes, seconds: Int, stepTime: Int = 0)
    async throws
  {
    guard let details = dishes[task.id.recipeId], let step = task.step else { return }
    try await TimerManager.shared.start(
      seconds: seconds, for: details, step: step, stepTime: stepTime)
  }

  /// Cuts a break short, and the timer of the dish it was for.
  func begin(_ task: MealTask) {
    if let wait = plan?.waits[task.id.recipeId] {
      stopTimers { $0.recipeId == task.id.recipeId && $0.instructionStep == wait.step }
    }
    update { $0.begin(task.id) }
  }

  /// For the dishes that were still cooking after the last step.
  func endWaits() {
    let steps = plan?.waits.mapValues(\.step) ?? [:]
    stopTimers { steps[$0.recipeId] == $0.instructionStep }
    update { $0.waits = [:] }
  }

  func settle(_ dishes: MealDishes) {
    update { $0.settle(dishes, timers: timers) }
  }

  private func stopTimers(_ isIncluded: (CookingTimer) -> Bool) {
    guard let plan else { return }
    for timer in timers where plan.recipeIds.contains(timer.recipeId) && isIncluded(timer) {
      TimerManager.shared.cancel(timer.id)
    }
  }

  // MARK: - Reminders

  struct Reminder: Equatable {
    let date: Date
    let title: String
    let body: String
  }

  /// - Returns: Whether the user allows notifications.
  func requestReminders() async -> Bool {
    let isAllowed = try? await UNUserNotificationCenter.current()
      .requestAuthorization(options: [.alert, .sound])
    return isAllowed == true
  }

  /// Replaces the previous reminder: to start cooking, or that a break is over.
  func remind(of reminder: Reminder?) {
    reminderTask = Task { [previous = reminderTask] in
      await previous?.value
      await removeReminders()
      guard let reminder, reminder.date > .now else { return }
      let content = UNMutableNotificationContent()
      content.title = reminder.title
      content.body = reminder.body
      content.sound = .default
      content.interruptionLevel = .timeSensitive
      content.userInfo = ["mealPlan": true]
      let trigger = UNTimeIntervalNotificationTrigger(
        timeInterval: max(1, reminder.date.timeIntervalSinceNow), repeats: false)
      do {
        try await UNUserNotificationCenter.current().add(
          UNNotificationRequest(
            identifier: Self.notificationPrefix + "next", content: content, trigger: trigger))
      } catch {
        logger.error("Could not schedule a reminder: \(error)")
      }
    }
  }

  private func removeReminders() async {
    let center = UNUserNotificationCenter.current()
    let ids = await center.pendingNotificationRequests().map(\.identifier)
      .filter { $0.hasPrefix(Self.notificationPrefix) }
    center.removePendingNotificationRequests(withIdentifiers: ids)
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "MealPlanner")
