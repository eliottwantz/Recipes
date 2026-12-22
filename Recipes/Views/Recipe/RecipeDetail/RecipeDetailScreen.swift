//
//  RecipeDetailScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-11-09.
//

import SQLiteData
import SwiftUI

struct RecipeDetailScreen: View {
  @Fetch private var recipeDetails: RecipeDetails?
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var scaleFactor = 1.0
  @State private var confirmsDeletion = false
  @State private var showsPanSize = false
  @State private var errorMessage: String?

  init(recipeId: Recipe.ID) {
    _recipeDetails = Fetch(wrappedValue: nil, RecipeDetails.Request(id: recipeId))
  }

  var body: some View {
    Group {
      if let recipeDetails {
        RecipeDetailView(recipeDetails: recipeDetails, scaleFactor: $scaleFactor)
          .toolbar { toolbar(for: recipeDetails) }
          .sheet(isPresented: $showsPanSize) {
            PanSizeSheet(recipeDetails: recipeDetails, scaleFactor: $scaleFactor)
          }
          .confirmationDialog(
            "Delete \(recipeDetails.recipe.name)?", isPresented: $confirmsDeletion,
            titleVisibility: .visible
          ) {
            Button("Delete", role: .destructive) { delete(recipeDetails.recipe) }
          } message: {
            Text("This can't be undone, and removes it from all your devices.")
          }
      } else if !$recipeDetails.isLoading {
        ContentUnavailableView(
          "Recipe not found",
          systemImage: "book.pages",
          description: Text("It may have been deleted on another device.")
        )
      }
    }
    .toolbarVisibility(.hidden, for: .tabBar)
    .errorAlert("The recipe could not be deleted", message: $errorMessage)
  }

  @ToolbarContentBuilder
  private func toolbar(for recipeDetails: RecipeDetails) -> some ToolbarContent {
    ToolbarItem(placement: .primaryAction) {
      Menu("More", systemImage: "ellipsis") {
        Button("Edit", systemImage: "pencil") {
          AppRouter.shared.destination = .editRecipe(recipeDetails)
        }
        if !recipeDetails.ingredients.isEmpty {
          Button("Change Pan Size", systemImage: "circle.dashed") { showsPanSize = true }
        }
        ShareLink(
          item: RecipeExport(contents: .recipe(recipeDetails.recipe)),
          preview: SharePreview(recipeDetails.recipe.name)
        ) {
          Label("Export", systemImage: "square.and.arrow.up")
        }
        Section {
          Button("Delete", systemImage: "trash", role: .destructive) {
            confirmsDeletion = true
          }
        }
      }
    }
  }

  private func delete(_ recipe: Recipe) {
    Task {
      do {
        dismiss()
        try await database.write { try Recipe.delete([recipe.id], in: $0) }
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
