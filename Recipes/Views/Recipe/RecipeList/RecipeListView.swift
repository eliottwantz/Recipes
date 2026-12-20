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
          .overlay { NavigationLink(value: recipe.id) { EmptyView() }.opacity(0) }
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

private struct RecipeRow: View {
  let recipe: Recipe
  /// Loaded per row, so only for the recipes on screen.
  @FetchOne private var thumbnail: Data?

  init(recipe: Recipe) {
    self.recipe = recipe
    _thumbnail = FetchOne(
      wrappedValue: nil,
      RecipePhoto.where { $0.recipeId.eq(recipe.id) }
        .order { ($0.position, $0.id) }
        .limit(1)
        .select(\.thumbnailData)
    )
  }

  var body: some View {
    HStack(spacing: 16) {
      DataImage(thumbnail)
        .frame(width: 100, height: 100)
        .clipShape(.rect(cornerRadius: 12))

      VStack(alignment: .leading) {
        Text(recipe.name)
          .font(.headline)
          .lineLimit(2)

        if recipe.servings > 0 || recipe.totalTimeMinutes > 0 {
          HStack(spacing: 8) {
            if recipe.servings > 0 {
              fact("\(recipe.servings)", systemImage: "person.2.fill")
                .accessibilityLabel("\(recipe.servings) servings")
            }
            if recipe.totalTimeMinutes > 0 {
              fact(recipe.totalTimeMinutes.formattedAsMinutes, systemImage: "clock.fill")
            }
          }
          .foregroundStyle(.secondary)
          .padding(.vertical, 4)
          .padding(.horizontal, 8)
          .background(.gray.opacity(0.3), in: .capsule)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func fact(_ text: String, systemImage: String) -> some View {
    HStack(spacing: 4) {
      Image(systemName: systemImage)
        .font(.footnote)
        .accessibilityHidden(true)
      Text(text)
        .font(.subheadline.weight(.medium))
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
