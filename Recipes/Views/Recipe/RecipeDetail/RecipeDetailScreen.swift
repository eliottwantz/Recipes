//
//  RecipeDetailScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-11-09.
//

import SQLiteData
import SwiftUI
import SwiftUINavigation

struct RecipeDetailScreen: View {
  @Fetch private var recipeDetails: RecipeDetails?
  @Dependency(\.defaultDatabase) private var database
  @State private var scaleFactor = 1.0
  @State private var confirmsDeletion = false
  @State private var errorMessage: String?

  init(recipeId: Recipe.ID) {
    _recipeDetails = Fetch(wrappedValue: nil, RecipeDetails.Request(id: recipeId))
  }

  var body: some View {
    @Bindable var appRouter = AppRouter.shared

    Group {
      if let recipeDetails {
        RecipeDetailView(recipeDetails: recipeDetails, scaleFactor: $scaleFactor)
          .toolbar { toolbar(for: recipeDetails) }
          .sheet(item: $appRouter.destination.editRecipe) { RecipeEditScreen(recipeDetails: $0) }
          .fullScreenCover(item: $appRouter.destination.cooking) { $session in
            RecipeCookingScreen(
              recipeDetails: recipeDetails,
              scaleFactor: scaleFactor,
              currentStep: $session.currentStep
            )
          }
          .alert("Delete recipe", isPresented: $confirmsDeletion) {
            Button(role: .destructive) { delete(recipeDetails.recipe) }
            Button(role: .cancel) {}
          } message: {
            Text("Select Delete to permanently remove \(recipeDetails.recipe.name).")
          }
      } else if !$recipeDetails.isLoading {
        ContentUnavailableView(
          "Recipe not found",
          systemImage: "text.book.closed",
          description: Text("It may have been deleted on another device.")
        )
      }
    }
    .errorAlert("The recipe could not be deleted", message: $errorMessage)
    .onChange(of: appRouter.destination) { oldValue, newValue in
      if oldValue != nil && newValue == nil { scaleFactor = 1 }
    }
  }

  @ToolbarContentBuilder
  private func toolbar(for recipeDetails: RecipeDetails) -> some ToolbarContent {
    ToolbarItemGroup(placement: .primaryAction) {
      if !recipeDetails.instructions.isEmpty {
        Button("Start cooking", systemImage: "play.circle") {
          AppRouter.shared.openCookingScreen(for: recipeDetails.id)
        }
      }
      Menu("More", systemImage: "ellipsis") {
        Button("Edit Recipe", systemImage: "pencil") {
          AppRouter.shared.destination = .editRecipe(recipeDetails)
        }
        ShareLink(
          item: RecipeExport(contents: .recipe(recipeDetails.recipe)),
          preview: SharePreview(recipeDetails.recipe.name)
        ) {
          Label("Export recipe", systemImage: "square.and.arrow.up")
        }
        Section {
          Button("Delete recipe", systemImage: "trash", role: .destructive) {
            confirmsDeletion = true
          }
        }
      }
    }
  }

  private func delete(_ recipe: Recipe) {
    Task {
      do {
        AppRouter.shared.popToRoot()
        try await database.write { try Recipe.delete(recipe).execute($0) }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    NavigationStack {
      RecipeDetailScreen(recipeId: SampleRecipes.risotto.id)
    }
  }
#endif
