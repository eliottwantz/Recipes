//
//  TimerManager.swift
//  Recipes
//
//  Created by Eliott on 17-12-2025.
//

import AlarmKit
import SQLiteData
import SwiftUI
import os

/// Starts and cancels cooking timers. AlarmKit rings them, and the database remembers which
/// recipe each one is for.
@MainActor @Observable
final class TimerManager {
  static let shared = TimerManager()

  /// The running timers, the next one to end first.
  @ObservationIgnored
  @FetchAll(CookingTimer.order(by: \.endDate), animation: .default)
  var timers

  @ObservationIgnored @Dependency(\.defaultDatabase) private var database
  /// Timers whose alarm AlarmKit doesn't report yet, so that they aren't taken for ended ones.
  @ObservationIgnored private var startingIDs: Set<UUID> = []

  private init() {}

  /// Keeps the timers in line with AlarmKit for as long as the app runs.
  func observeAlarms() async {
    do {
      try await reconcile(with: AlarmManager.shared.alarms)
    } catch {
      logger.error("Could not read the alarms: \(error)")
    }
    for await alarms in AlarmManager.shared.alarmUpdates {
      await reconcile(with: alarms)
    }
  }

  func start(seconds: Int, for details: RecipeDetails, step: Int) async throws {
    guard try await isAuthorized() else { throw TimerError.notAuthorized }

    let timer = CookingTimer(
      id: UUID(),
      recipeId: details.id,
      recipeName: details.recipe.name,
      instructionStep: step,
      endDate: .now.addingTimeInterval(TimeInterval(seconds))
    )
    startingIDs.insert(timer.id)
    defer { startingIDs.remove(timer.id) }

    if let photo = details.photos.first { TimerImages.save(photo.photoData, for: timer.id) }
    try await database.write { try CookingTimer.insert { timer }.execute($0) }
    do {
      _ = try await AlarmManager.shared.schedule(
        id: timer.id, configuration: configuration(for: timer, seconds: seconds))
    } catch {
      await remove([timer.id])
      throw error
    }
  }

  func cancel(_ id: CookingTimer.ID) {
    do {
      try AlarmManager.shared.cancel(id: id)
    } catch {
      logger.error("Could not cancel alarm \(id): \(error)")
    }
    Task { await remove([id]) }
  }

  func cancelTimers(for recipeId: Recipe.ID) {
    for timer in timers where timer.recipeId == recipeId { cancel(timer.id) }
  }

  nonisolated private func configuration(for timer: CookingTimer, seconds: Int)
    -> AlarmManager.AlarmConfiguration<CookingAlarmMetadata>
  {
    let metadata = CookingAlarmMetadata(
      alarmID: timer.id, recipeID: timer.recipeId, recipeName: timer.recipeName,
      instructionStep: timer.instructionStep)
    let alert = AlarmPresentation.Alert(
      title: "Timer ended",
      secondaryButton: AlarmButton(
        text: "Open App", textColor: .black, systemImageName: "arrowshape.up.circle.fill"),
      secondaryButtonBehavior: .custom
    )
    return .timer(
      duration: TimeInterval(seconds),
      attributes: AlarmAttributes(
        presentation: AlarmPresentation(alert: alert, countdown: .init(title: "Cooking Timer")),
        metadata: metadata,
        tintColor: .accent
      ),
      secondaryIntent: OpenTimerIntent(alarmID: timer.id, deepLink: metadata.deepLink)
    )
  }

  /// Forgets timers that rang or were canceled elsewhere, such as from the Live Activity, and
  /// cancels alarms that nothing in the app refers to anymore.
  private func reconcile(with alarms: [Alarm]) async {
    let running = Set(alarms.filter { $0.state != .alerting }.map(\.id))
    do {
      let known = try await database.read { try Set(CookingTimer.select(\.id).fetchAll($0)) }
      await remove(known.subtracting(running).subtracting(startingIDs))
      for id in running.subtracting(known).subtracting(startingIDs) {
        try? AlarmManager.shared.cancel(id: id)
      }
    } catch {
      logger.error("Could not update the timers: \(error)")
    }
  }

  private func remove(_ ids: Set<CookingTimer.ID>) async {
    guard !ids.isEmpty else { return }
    ids.forEach(TimerImages.delete)
    await withErrorReporting {
      try await database.write { db in
        try CookingTimer.where { $0.id.in(Array(ids)) }.delete().execute(db)
      }
    }
  }

  private func isAuthorized() async throws -> Bool {
    switch AlarmManager.shared.authorizationState {
    case .authorized: true
    case .notDetermined: try await AlarmManager.shared.requestAuthorization() == .authorized
    case .denied: false
    @unknown default: false
    }
  }
}

enum TimerError: LocalizedError {
  case notAuthorized

  var errorDescription: String? {
    String(localized: "Allow alarms for this app in the Settings app to use timers.")
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "TimerManager")
