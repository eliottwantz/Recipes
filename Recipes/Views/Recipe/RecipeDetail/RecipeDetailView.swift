//
//  RecipeDetailView.swift
//  Recipes
//
//  Created by Eliott on 2025-11-09.
//

import SwiftUI

struct RecipeDetailView: View {
  let recipeDetails: RecipeDetails
  @Binding var scaleFactor: Double

  private var recipe: Recipe { recipeDetails.recipe }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        RecipeHeaderView(recipeDetails: recipeDetails, scaleFactor: scaleFactor)

        if recipe.summary != nil || !tags.isEmpty {
          VStack(alignment: .leading, spacing: 12) {
            if let summary = recipe.summary { Text(summary) }
            if !tags.isEmpty {
              Text(tags.joined(separator: " · "))
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
          }
        }

        if let notes = recipe.notes {
          DetailSection("Notes") { Text(notes).detailCard() }
        }
        if !recipeDetails.ingredients.isEmpty {
          IngredientsSection(recipeDetails: recipeDetails, scaleFactor: $scaleFactor)
        }
        if !recipeDetails.instructions.isEmpty {
          instructions
        }
        PhotosSection(recipeDetails: recipeDetails)
        if let nutrition = recipe.nutrition {
          NutritionSection(nutrition: nutrition)
        }
        if recipe.author != nil || recipe.websiteURL != nil {
          source
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 13)
      .padding(.bottom, 10)
    }
    .darkPrimaryLightSecondaryBackgroundColor()
  }

  private var tags: [String] {
    [recipe.category, recipe.cuisine, recipe.keywords].compactMap(\.self)
      .flatMap { $0.split(separator: ",") }
      .map { $0.trimmingCharacters(in: .whitespaces) }
  }

  private var instructions: some View {
    DetailSection("Instructions") {
      VStack(alignment: .leading, spacing: 20) {
        ForEach(Array(recipeDetails.instructions.enumerated()), id: \.element.id) { index, step in
          if let section = step.section,
            index == 0 || recipeDetails.instructions[index - 1].section != section
          {
            Text(section)
              .font(.headline)
              .accessibilityAddTraits(.isHeader)
          }
          HStack(alignment: .firstTextBaseline) {
            Text("\(index + 1)")
              .font(.body.weight(.semibold))
              .foregroundStyle(Color.accentContrasting)
              .padding(.horizontal, 6)
              .frame(minWidth: 24, minHeight: 24)
              .background(.tint, in: .capsule)
            Text(step.text)
          }
          .detailCard()
        }
      }
    }
  }

  private var source: some View {
    DetailSection("Source") {
      VStack(alignment: .leading, spacing: 12) {
        if let author = recipe.author {
          Label(author, systemImage: "person")
        }
        if let url = recipe.websiteURL {
          Link(destination: url) {
            HStack {
              Label(url.host() ?? url.absoluteString, systemImage: "safari")
                .lineLimit(1)
              Spacer()
              Image(systemName: "arrow.up.right")
                .font(.caption)
            }
          }
        }
      }
      .detailCard()
    }
  }
}

// MARK: - Shared by the sections

struct DetailSection<Content: View, Actions: View>: View {
  private let title: LocalizedStringKey
  private let content: Content
  private let actions: Actions

  init(
    _ title: LocalizedStringKey,
    @ViewBuilder content: () -> Content,
    @ViewBuilder actions: () -> Actions = { EmptyView() }
  ) {
    self.title = title
    self.content = content()
    self.actions = actions()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(title)
          .font(.title3.weight(.semibold))
          .accessibilityAddTraits(.isHeader)
        Spacer()
        actions
      }
      content
    }
  }
}

extension View {
  func detailCard() -> some View {
    frame(maxWidth: .infinity, alignment: .leading)
      .padding()
      .card()
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    @Previewable @State var scaleFactor = 1.0
    NavigationStack {
      RecipeDetailView(recipeDetails: SampleRecipes.risotto, scaleFactor: $scaleFactor)
    }
  }
#endif
