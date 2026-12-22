//
//  AddRecipeScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-11-08.
//

import SQLiteData
import SwiftUI

/// Reviews a new recipe, whether blank or imported, before saving it.
struct AddRecipeScreen: View {
  @State var recipeDetails: RecipeDetails
  /// Called after saving or canceling, for presenters that `dismiss` can't close.
  var onClose: (() -> Void)?

  var body: some View {
    RecipeFormScreen(
      title: "Add a recipe", saveTitle: "Add", recipeDetails: $recipeDetails, onClose: onClose)
  }
}

/// The form with its Close and Save buttons, shared by adding and editing.
struct RecipeFormScreen: View {
  let title: LocalizedStringKey
  let saveTitle: LocalizedStringKey
  @Binding var recipeDetails: RecipeDetails
  var onClose: (() -> Void)?

  @Environment(\.dismiss) private var dismiss
  @Dependency(\.defaultDatabase) private var database
  @State private var isSaving = false
  @State private var errorMessage: String?

  private var canSave: Bool {
    !isSaving
      && !recipeDetails.recipe.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  var body: some View {
    NavigationStack {
      RecipeEditFormView(recipeDetails: $recipeDetails)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close, action: close)
          }
          ToolbarItem(placement: .primaryAction) {
            Button(saveTitle, action: save)
              .buttonStyle(.glassProminent)
              .foregroundStyle(canSave ? Color.accentForeground : .secondary)
              .disabled(!canSave)
          }
        }
        .errorAlert("The recipe could not be saved", message: $errorMessage)
    }
    .interactiveDismissDisabled()
  }

  private func save() {
    isSaving = true
    Task {
      do {
        let details = recipeDetails
        try await database.write { try details.saveEdits(in: $0) }
        close()
      } catch {
        errorMessage = error.localizedDescription
      }
      isSaving = false
    }
  }

  private func close() {
    dismiss()
    onClose?()
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    AddRecipeScreen(recipeDetails: SampleRecipes.risotto)
  }
#endif
