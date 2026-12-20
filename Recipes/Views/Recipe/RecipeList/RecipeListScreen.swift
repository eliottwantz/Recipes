//
//  RecipeListScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-11-08.
//

import SQLiteData
import SwiftUI
import SwiftUINavigation

struct RecipeListScreen: View {
  @Dependency(\.defaultDatabase) private var database

  @State private var searchText = ""
  @State private var order = RecipeOrder()

  @State private var editMode = EditMode.inactive
  @State private var selection = Set<Recipe.ID>()
  @State private var confirmsDeletion = false
  @State private var errorMessage: String?

  var body: some View {
    @Bindable var appRouter = AppRouter.shared

    NavigationStack(path: $appRouter.path) {
      RecipeListView(searchText: searchText, order: order, selection: $selection)
        .navigationDestination(for: AppRouter.Route.self) { route in
          switch route {
          case .recipe(let id): RecipeDetailScreen(recipeId: id)
          }
        }
        .navigationTitle("All recipes")
        .toolbarTitleDisplayMode(.inlineLarge)
        .searchable(text: $searchText)
        .environment(\.editMode, $editMode)
        .toolbar {
          ToolbarItemGroup(placement: .primaryAction) {
            if editMode == .active {
              selectionButtons
            } else {
              optionsMenu
            }
          }
        }
        .safeAreaBar(edge: .bottom, alignment: .trailing) { addButton }
        .sheet(item: $appRouter.destination.addRecipe) { AddRecipeScreen(recipeDetails: $0) }
        .sheet(isPresented: $appRouter.destination.ingredientFinder) { IngredientFinderScreen() }
        .sheet(isPresented: $appRouter.destination.settings) { SettingsScreen() }
        .errorAlert("The recipes could not be deleted", message: $errorMessage)
    }
  }

  private var addButton: some View {
    Button("Add a recipe", systemImage: "plus") {
      AppRouter.shared.destination = .addRecipe(.empty)
    }
    .buttonStyle(.toolbar)
    .padding(.trailing)
    .padding(.bottom, 8)
  }

  // MARK: - Options

  private var optionsMenu: some View {
    Menu("Options", systemImage: "ellipsis") {
      Section("Sorting") {
        sortButton("Name", key: .name)
        sortButton("Date added", key: .createdAt)
      }
      Section {
        Button("Find by ingredients", systemImage: "fork.knife") {
          AppRouter.shared.destination = .ingredientFinder
        }
        Button("Select recipes", systemImage: "checkmark.circle") {
          selection.removeAll()
          withAnimation { editMode = .active }
        }
      }
      Section {
        Button("Settings", systemImage: "gear") {
          AppRouter.shared.destination = .settings
        }
      }
    }
  }

  /// Choosing the current order again reverses it.
  private func sortButton(_ title: LocalizedStringKey, key: RecipeOrder.Key) -> some View {
    Button {
      if order.key == key { order.isAscending.toggle() }
      order.key = key
    } label: {
      if order.key == key {
        Label(title, systemImage: order.isAscending ? "chevron.up" : "chevron.down")
      } else {
        Text(title)
      }
    }
  }

  // MARK: - Selection

  @ViewBuilder private var selectionButtons: some View {
    Button(role: .destructive) { confirmsDeletion = true }
      .disabled(selection.isEmpty)
      .tint(.red)
      .confirmationDialog(
        "Select Delete to permanently remove \(selection.count) recipes.",
        isPresented: $confirmsDeletion,
        titleVisibility: .visible
      ) {
        Button(role: .destructive, action: deleteSelection)
      }

    Button("Done", systemImage: "checkmark") {
      withAnimation { editMode = .inactive }
    }
    .buttonStyle(.glassProminent)
  }

  private func deleteSelection() {
    let ids = Array(selection)
    Task {
      do {
        try await database.write { db in
          try Recipe.where { $0.id.in(ids) }.delete().execute(db)
        }
        selection.removeAll()
        withAnimation { editMode = .inactive }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    RecipeListScreen()
  }
#endif
