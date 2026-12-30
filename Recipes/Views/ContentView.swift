//
//  ContentView.swift
//  Recipes
//
//  Created by Eliott on 2025-10-08.
//

import SQLiteData
import SwiftUI
import SwiftUINavigation

struct ContentView: View {
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    @Bindable var appRouter = AppRouter.shared

    TabView(selection: $appRouter.tab) {
      Tab("Library", systemImage: "book.pages", value: .library) {
        LibraryScreen()
      }
      Tab("Techniques", systemImage: "lightbulb", value: .techniques) {
        TechniquesScreen()
      }
      Tab("Cook with…", systemImage: "basket", value: .cookWith) {
        IngredientFinderScreen()
      }
    }
    .tabBarMinimizeBehavior(.onScrollDown)
    // Presented here only, so that recipes open in several tabs don't present them twice.
    .sheet(item: $appRouter.destination.addRecipe) { AddRecipeScreen(recipeDetails: $0) }
    .sheet(item: $appRouter.destination.editRecipe) { RecipeEditScreen(recipeDetails: $0) }
    .sheet(item: $appRouter.destination.technique) { TechniqueFormScreen(details: $0) }
    .sheet(item: $appRouter.destination.journal) { JournalEntryScreen(entry: $0) }
    .sheet(
      isPresented: $appRouter.destination.settings, onDismiss: { appRouter.settingsDidClose() }
    ) {
      SettingsScreen()
    }
    .fullScreenCover(
      item: $appRouter.destination.cooking,
      onDismiss: { appRouter.cookingScreenDidClose() }
    ) { $session in
      CookingContainer(session: $session)
    }
    .fullScreenCover(isPresented: $appRouter.destination.mealCooking) { MealCookingScreen() }
    .fullScreenCover(item: $appRouter.tutorial, onDismiss: { appRouter.tutorialDidClose() }) {
      TutorialScreen(tutorial: $0, colorScheme: colorScheme)
    }
    .onAppear { appRouter.startOnboardingIfNeeded() }
  }
}

/// Loads the recipe being cooked, and follows its changes from other devices.
private struct CookingContainer: View {
  @Binding var session: AppRouter.CookingSession
  @Fetch private var recipeDetails: RecipeDetails?

  init(session: Binding<AppRouter.CookingSession>) {
    _session = session
    _recipeDetails = Fetch(wrappedValue: nil, RecipeDetails.Request(id: session.wrappedValue.id))
  }

  var body: some View {
    if let recipeDetails {
      RecipeCookingScreen(
        recipeDetails: recipeDetails, scaleFactor: session.scaleFactor,
        currentStep: $session.currentStep)
    } else if $recipeDetails.isLoading {
      Color.black.ignoresSafeArea()
    } else {
      NavigationStack {
        ContentUnavailableView(
          "Recipe not found",
          systemImage: "book.pages",
          description: Text("It may have been deleted on another device.")
        )
        .background(.black)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { AppRouter.shared.closeCookingScreen() }
          }
        }
      }
      .preferredColorScheme(.dark)
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    ContentView()
  }
#endif
