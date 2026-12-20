//
//  CookingIngredientsView.swift
//  Recipes
//
//  Created by Eliott on 14-12-2025.
//

import SwiftUI

/// The ingredients to check off while cooking.
struct CookingIngredientsView: View {
  let ingredients: [RecipeIngredient]
  let scaleFactor: Double
  @Binding var checkedIDs: Set<RecipeIngredient.ID>
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      List(ingredients) { ingredient in
        let isChecked = checkedIDs.contains(ingredient.id)
        Button {
          checkedIDs.formSymmetricDifference([ingredient.id])
        } label: {
          HStack {
            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
              .font(.title2)
              .foregroundStyle(.accent)
              .accessibilityHidden(true)
            IngredientText(ingredient.text, scaleFactor: scaleFactor)
              .font(.headline)
              .strikethrough(isChecked)
              .opacity(isChecked ? 0.4 : 1)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
      }
      .listStyle(.inset)
      .navigationTitle("Ingredients")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .primaryAction) {
          Button(role: .close) { dismiss() }
        }
      }
    }
  }
}

#if DEBUG
  #Preview {
    @Previewable @State var checkedIDs: Set<RecipeIngredient.ID> = []
    CookingIngredientsView(
      ingredients: SampleRecipes.risotto.ingredients, scaleFactor: 2, checkedIDs: $checkedIDs)
  }
#endif
