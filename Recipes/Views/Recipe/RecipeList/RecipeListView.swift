//
//  RecipeListView.swift
//  Recipes
//
//  Created by Eliott on 2025-11-08.
//

import SQLiteData
import SwiftUI

struct RecipeListView: View {
  let recipes: [Recipe]
  let isSearching: Bool
  @Binding var selection: Set<Recipe.ID>

  @Dependency(\.defaultDatabase) private var database
  @State private var confirmsDeletion = false
  @State private var recipeToDelete: Recipe?
  @State private var recipeToEdit: RecipeDetails?
  @State private var errorMessage: String?

  var body: some View {
    List(selection: $selection) {
      ForEach(recipes) { recipe in
        RecipeRow(recipe: recipe)
          .overlay { NavigationLink(value: AppRouter.Route.recipe(recipe.id)) { EmptyView() }.opacity(0) }
          .contextMenu {
            Button("Edit recipe", systemImage: "pencil") { edit(recipe) }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) {
              recipeToDelete = recipe
              confirmsDeletion = true
            }
            .tint(nil)
          }
          .listRowInsets(.init(top: 10, leading: 12, bottom: 10, trailing: 0))
          .transition(.move(edge: .leading).combined(with: .opacity))
      }
    }
    .listStyle(.plain)
    .animation(.spring(response: 0.35, dampingFraction: 0.55), value: recipes)
    .overlay {
      if recipes.isEmpty {
        if isSearching {
          ContentUnavailableView.search
        } else {
          ContentUnavailableView(
            "No Recipes Yet",
            systemImage: "text.book.closed",
            description: Text("Add a new recipe to start building your collection.")
          )
        }
      }
    }
    .alert("Delete recipe", isPresented: $confirmsDeletion, presenting: recipeToDelete) { recipe in
      Button("Cancel", role: .cancel) {}
      Button("Confirm", role: .destructive) { delete(recipe) }
    } message: { recipe in
      Text("Delete \(recipe.name). This action cannot be undone.")
    }
    .sheet(item: $recipeToEdit) { RecipeEditScreen(recipeDetails: $0) }
    .errorAlert("Something went wrong", message: $errorMessage)
  }

  private func delete(_ recipe: Recipe) {
    Task {
      do {
        try await database.write { try Recipe.delete(recipe).execute($0) }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }

  private func edit(_ recipe: Recipe) {
    Task {
      do {
        recipeToEdit = try await database.read { try RecipeDetails.Request(id: recipe.id).fetch($0) }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    @Previewable @State var selection = Set<Recipe.ID>()
    @Previewable @FetchAll var recipes: [Recipe]
    NavigationStack {
      RecipeListView(recipes: recipes, isSearching: false, selection: $selection)
    }
  }
#endif
