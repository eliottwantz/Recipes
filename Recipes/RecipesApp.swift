//
//  RecipesApp.swift
//  Recipes
//
//  Created by Eliott on 2025-10-08.
//

import IssueReporting
import SwiftUI

@main
struct RecipesApp: App {
  @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
  @Environment(\.scenePhase) private var scenePhase

  init() {
    // Tests run inside the app, but set up their own database.
    guard !isTesting else { return }
    Storage.configure()
    Task.detached {
      await TimerManager.shared.cleanupExpiredTimers()
    }
  }

  var body: some Scene {
    WindowGroup {
      if !isTesting {
        ContentView()
          .onOpenURL { url in
            AppRouter.shared.handleDeepLink(url)
          }
      }
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      guard phase == .active, !isTesting else { return }
      Task { await RecipeInbox.shared.importPending() }
    }
  }
}
