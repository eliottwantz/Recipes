//
//  TimerManager.swift
//  Recipes
//
//  Created by Eliott on 17-12-2025.
//

import ActivityKit
import AlarmKit
import SQLiteData
import SwiftUI
import os

/// Starts and cancels cooking timers. AlarmKit rings them, and the database remembers which
/// recipe each one is for.
@MainActor @Observable
final class TimerManager {
  static let shared = TimerManager()

  /// The timers that haven't been stopped, the next one to end first. Ended ones stay until their
  /// alarm is stopped.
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

  /// - Parameter stepTime: Which of the times in the step it's for, which then counts down.
  func start(seconds: Int, for details: RecipeDetails, step: Int, stepTime: Int?) async throws {
    let timer = CookingTimer(
      id: UUID(),
      recipeId: details.id,
      recipeName: details.recipe.name,
      instructionStep: step,
      endDate: .now.addingTimeInterval(TimeInterval(seconds)),
      durationSeconds: seconds,
      stepTime: stepTime
    )
    try await schedule(timer, seconds: seconds) {
      if let photo = details.photos.first { TimerImages.save(photo.photoData, for: timer.id) }
    }
  }

  /// Stops a timer, ringing or not.
  func cancel(_ id: CookingTimer.ID) {
    do {
      try AlarmManager.shared.cancel(id: id)
    } catch {
      // A ringing alarm can only be stopped.
      try? AlarmManager.shared.stop(id: id)
    }
    Task { await remove([id]) }
  }

  func pause(_ timer: CookingTimer) async throws {
    guard !timer.isPaused, !timer.hasEnded(at: .now) else { return }
    try AlarmManager.shared.pause(id: timer.id)
    try await database.write { try CookingTimer.notePaused(timer.id, in: $0) }
  }

  func resume(_ timer: CookingTimer) async throws {
    guard timer.isPaused else { return }
    try AlarmManager.shared.resume(id: timer.id)
    try await database.write { try CookingTimer.noteResumed(timer.id, in: $0) }
  }

  /// AlarmKit can't lengthen an alarm, so this replaces it with a longer one. On an ended timer,
  /// it starts again with just the added time.
  func add(seconds: Int, to timer: CookingTimer) async throws {
    let hasEnded = timer.hasEnded(at: .now)
    let remaining = hasEnded ? 0 : Int(timer.remainingSeconds(at: .now).rounded())
    let total = remaining + seconds
    let longer = CookingTimer(
      id: UUID(),
      recipeId: timer.recipeId,
      recipeName: timer.recipeName,
      instructionStep: timer.instructionStep,
      endDate: .now.addingTimeInterval(TimeInterval(total)),
      // The ring keeps showing the share of the whole, unless it starts over.
      durationSeconds: hasEnded ? total : max(timer.durationSeconds, total),
      stepTime: timer.stepTime
    )
    try await schedule(longer, seconds: total) {
      if let image = TimerImages.data(for: timer.id) { TimerImages.save(image, for: longer.id) }
    }
    cancel(timer.id)
  }

  private func schedule(_ timer: CookingTimer, seconds: Int, prepare: () -> Void) async throws {
    guard try await isAuthorized() else { throw TimerError.notAuthorized }
    startingIDs.insert(timer.id)
    defer { startingIDs.remove(timer.id) }

    prepare()
    try await database.write { try CookingTimer.insert { timer }.execute($0) }
    do {
      _ = try await AlarmManager.shared.schedule(
        id: timer.id, configuration: configuration(for: timer, seconds: seconds))
    } catch {
      await remove([timer.id])
      throw error
    }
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
    let paused = AlarmPresentation.Paused(
      title: "Paused",
      resumeButton: AlarmButton(text: "Resume", textColor: .black, systemImageName: "play.fill"))
    return .timer(
      duration: TimeInterval(seconds),
      attributes: AlarmAttributes(
        presentation: AlarmPresentation(
          alert: alert, countdown: .init(title: "Cooking Timer"), paused: paused),
        metadata: metadata,
        tintColor: .accent
      ),
      secondaryIntent: OpenTimerIntent(alarmID: timer.id, deepLink: metadata.deepLink)
    )
  }

  /// Forgets timers that were stopped or canceled elsewhere, such as from the Live Activity or the
  /// alarm, notes the ones paused or resumed there, and cancels alarms that nothing in the
  /// app refers to anymore. Ringing alarms keep their timer, which shows as ended.
  private func reconcile(with alarms: [Alarm]) async {
    let existing = Set(alarms.map(\.id))
    let counting = Set(alarms.filter { $0.state == .countdown }.map(\.id))
    let paused = Set(alarms.filter { $0.state == .paused }.map(\.id))
    do {
      let knownIDs = try await database.read { try Set(CookingTimer.select(\.id).fetchAll($0)) }
      await remove(knownIDs.subtracting(existing).subtracting(startingIDs))
      // Pauses and resumes from the Live Activity.
      let pausedRemaining = knownIDs.intersection(paused).map { ($0, Self.pausedRemaining(of: $0)) }
      try await database.write { db in
        for id in knownIDs.intersection(counting) { try CookingTimer.noteResumed(id, in: db) }
        for (id, remaining) in pausedRemaining {
          try CookingTimer.notePaused(id, remaining: remaining, in: db)
        }
      }
      for id in existing.subtracting(knownIDs).subtracting(startingIDs) {
        try? AlarmManager.shared.cancel(id: id)
      }
    } catch {
      logger.error("Could not update the timers: \(error)")
    }
  }

  /// What was left when a timer was paused from its Live Activity, which AlarmKit only tells it.
  private static func pausedRemaining(of id: CookingTimer.ID) -> Int? {
    let activity = Activity<AlarmAttributes<CookingAlarmMetadata>>.activities.first {
      $0.content.state.alarmID == id
    }
    guard case .paused(let paused) = activity?.content.state.mode else { return nil }
    return Int((paused.totalCountdownDuration - paused.previouslyElapsedDuration).rounded())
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
