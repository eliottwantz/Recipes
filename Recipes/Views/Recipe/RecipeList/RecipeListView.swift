//
//  RecipeListView.swift
//  Recipes
//
//  Created by Eliott on 2025-11-08.
//

import SQLiteData
import SwiftUI

struct RecipeOrder: Equatable {
  enum Key {
    case name, createdAt
  }

  var key = Key.name
  var isAscending = true
}

struct RecipeListView: View {
  /// Follows the database by itself, so nothing has to reload it.
  @FetchAll private var recipes: [Recipe]
  private let isSearching: Bool
  @Binding private var selection: Set<Recipe.ID>

  @Dependency(\.defaultDatabase) private var database
  @State private var confirmsDeletion = false
  @State private var recipeToDelete: Recipe?
  @State private var recipeToEdit: RecipeDetails?
  @State private var errorMessage: String?

  init(searchText: String, order: RecipeOrder, selection: Binding<Set<Recipe.ID>>) {
    isSearching = !searchText.isEmpty
    _selection = selection
    let query = Recipe.matching(searchText)
    _recipes =
      switch (order.key, order.isAscending) {
      case (.name, true): FetchAll(query.order { $0.name.collate(.nocase).asc() })
      case (.name, false): FetchAll(query.order { $0.name.collate(.nocase).desc() })
      case (.createdAt, true): FetchAll(query.order { $0.createdAt.asc() })
      case (.createdAt, false): FetchAll(query.order { $0.createdAt.desc() })
      }
  }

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
      if recipes.isEmpty, $recipes.loadError == nil {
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
    .onChange(of: $recipes.loadError?.localizedDescription, initial: true) { _, message in
      if let message { errorMessage = message }
    }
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
    NavigationStack {
      RecipeListView(searchText: "", order: RecipeOrder(), selection: $selection)
    }
  }
#endif
