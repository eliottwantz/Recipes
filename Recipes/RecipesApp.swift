//
//  RecipesApp.swift
//  Recipes
//
//  Created by Eliott on 2025-10-08.
//

import IssueReporting
import SQLiteData
import SwiftUI
import TipKit
import os

@main
struct RecipesApp: App {
  @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
  @Environment(\.scenePhase) private var scenePhase
  private let storageError: (any Error)?

  init() {
    // Tests run inside the app, but set up their own database.
    guard !isTesting else {
      storageError = nil
      return
    }
    do {
      try Storage.bootstrap(startsSync: true)
      storageError = nil
    } catch {
      logger.fault("Could not open the database: \(error)")
      storageError = error
    }
    do {
      try Tips.configure([.displayFrequency(.daily)])
    } catch {
      logger.error("Could not set up the tips: \(error)")
    }
  }

  var body: some Scene {
    WindowGroup {
      if let storageError {
        ContentUnavailableView(
          "Your recipes could not be opened",
          systemImage: "exclamationmark.triangle",
          description: Text(storageError.localizedDescription)
        )
      } else if !isTesting {
        ContentView()
          .onOpenURL { AppRouter.shared.handleDeepLink($0) }
          .task { await TimerManager.shared.observeAlarms() }
      }
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      guard phase == .active, storageError == nil, !isTesting else { return }
      Task {
        await Storage.handleChangesFromExtension()
        await RecipeInbox.shared.importPending()
      }
    }
  }
}

private let logger = Logger(subsystem: Constants.bundleID, category: "App")
