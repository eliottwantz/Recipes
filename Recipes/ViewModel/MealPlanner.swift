import Foundation
import SwiftUI
import UserNotifications
import os

/// Keeps the meal being cooked on this device, and reminds the user when a step starts.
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

  /// The changes to the reminders, one after the other so that an older one can't undo a newer one.
  private var remindersTask: Task<Void, Never>?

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
    scheduleReminders(for: [])
  }

  // MARK: - Reminders

  /// - Returns: Whether the user allows notifications.
  func requestReminders() async -> Bool {
    let isAllowed = try? await UNUserNotificationCenter.current()
      .requestAuthorization(options: [.alert, .sound])
    return isAllowed == true
  }

  /// Replaces the reminders with ones for what's still to be done.
  func scheduleReminders(for tasks: [MealTask]) {
    remindersTask = Task { [previous = remindersTask] in
      await previous?.value
      await replaceReminders(with: tasks)
    }
  }

  private func replaceReminders(with tasks: [MealTask]) async {
    await removeReminders()
    guard let plan, plan.hasReminders else { return }
    let center = UNUserNotificationCenter.current()
    let upcoming = tasks.filter { $0.start > .now && !plan.done.contains($0.id) }
    // iOS keeps at most 64 at once.
    for task in upcoming.prefix(50) {
      let content = UNMutableNotificationContent()
      content.title = task.recipeName
      content.body = task.step == nil ? String(localized: "Get the ingredients ready") : task.text
      content.sound = .default
      content.interruptionLevel = .timeSensitive
      content.userInfo = ["mealPlan": true]
      let trigger = UNTimeIntervalNotificationTrigger(
        timeInterval: max(1, task.start.timeIntervalSinceNow), repeats: false)
      do {
        try await center.add(
          UNNotificationRequest(
            identifier: Self.notificationPrefix + task.id.text, content: content, trigger: trigger))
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
