//
//  RecipesApp.swift
//  Recipes
//
//  Created by Eliott on 2025-10-08.
//

import SwiftUI

@main
struct RecipesApp: App {
  @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
  @Environment(\.scenePhase) private var scenePhase

  init() {
    Storage.configure()
    Task.detached {
      await TimerManager.shared.cleanupExpiredTimers()
    }
  }

  var body: some Scene {
    WindowGroup {
      ContentView()
        .onOpenURL { url in
          AppRouter.shared.handleDeepLink(url)
        }
    }
    .onChange(of: scenePhase, initial: true) { _, phase in
      guard phase == .active else { return }
      Task { await RecipeInbox.shared.importPending() }
    }
  }
}
