//
//  RecipeEditScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-11-11.
//

import SwiftUI
import WebKit

/// Edits a saved recipe, with the page it came from in a sheet to compare against.
struct RecipeEditScreen: View {
  private static let collapsedDetent = PresentationDetent.fraction(0.1)

  @State var recipeDetails: RecipeDetails
  @State private var website: URL?
  @State private var selectedDetent = collapsedDetent
  @State private var websitePage = WebPage()

  var body: some View {
    RecipeFormScreen(
      title: "Edit Recipe", saveTitle: "Update", recipeDetails: $recipeDetails
    )
    // Keeps the end of the form above the collapsed website sheet.
    .safeAreaPadding(.bottom, website == nil ? 0 : 70)
    .sheet(item: $website) { _ in
      Group {
        if selectedDetent == Self.collapsedDetent {
          Label("Original Website", systemImage: "safari.fill")
        } else {
          WebView(websitePage)
        }
      }
      .interactiveDismissDisabled()
      .presentationBackgroundInteraction(.enabled)
      .presentationDetents([Self.collapsedDetent, .medium, .large], selection: $selectedDetent)
    }
    .onAppear {
      guard let url = recipeDetails.recipe.websiteURL else { return }
      website = url
      websitePage.load(url)
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    RecipeEditScreen(recipeDetails: SampleRecipes.risotto)
  }
#endif
