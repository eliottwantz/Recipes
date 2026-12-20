//
//  ContentView.swift
//  Recipes
//
//  Created by Eliott on 2025-10-08.
//

import SwiftUI

struct ContentView: View {
  var body: some View {
    @Bindable var appRouter = AppRouter.shared

    TabView(selection: $appRouter.selectedTab) {
      Tab("Recipes", systemImage: "book.pages", value: .recipeList) { RecipeListScreen() }
      Tab("Settings", systemImage: "gear", value: .settings) { SettingsScreen() }
    }
    .toastPresenter()
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    ContentView()
  }
#endif
