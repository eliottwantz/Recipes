import SwiftUI

/// The recipe's name over its photo, followed by its servings and times.
struct RecipeHeaderView: View {
  let recipeDetails: RecipeDetails
  let scaleFactor: Double

  private var recipe: Recipe { recipeDetails.recipe }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      title
      if recipe.servings > 0 || recipe.yield != nil || recipe.totalTimeMinutes > 0 {
        facts
      }
    }
  }

  @ViewBuilder private var title: some View {
    if let photo = recipeDetails.photos.first {
      DataImage(photo.photoData)
        .frame(minHeight: 220)
        .overlay(.black.opacity(0.35))
        .overlay(alignment: .topLeading) {
          Text(recipe.name)
            .font(.title.bold())
            .foregroundStyle(.white)
            .shadow(radius: 2)
            .padding(16)
        }
        .clipShape(.rect(cornerRadius: 20))
    } else {
      Text(recipe.name)
        .font(.largeTitle.bold())
    }
  }

  private var facts: some View {
    HStack(spacing: 12) {
      if recipe.servings > 0 || recipe.yield != nil {
        VStack(spacing: 2) {
          Image(systemName: "person.2.fill")
            .foregroundStyle(.secondary)
            .accessibilityLabel("Servings")
          // The yield is free text, so it only matches the original amounts.
          if let yield = recipe.yield, scaleFactor == 1 || recipe.servings == 0 {
            Text(yield)
          } else {
            Text("\(Int((Double(recipe.servings) * scaleFactor).rounded()))")
          }
        }
        .font(.body.weight(.semibold))
        .multilineTextAlignment(.center)
        .frame(maxHeight: .infinity)
        .padding(.horizontal, 22)
        .padding(.vertical, 11)
        .card(cornerRadius: 40)
      }
      if recipe.totalTimeMinutes > 0 {
        HStack(spacing: 40) {
          time("Prep", minutes: recipe.prepTimeMinutes)
          time("Cook", minutes: recipe.cookTimeMinutes)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.vertical, 11)
        .card(cornerRadius: 40)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  private func time(_ title: LocalizedStringKey, minutes: Int) -> some View {
    VStack(spacing: 2) {
      HStack(spacing: 6) {
        Text(title)
          .font(.caption.weight(.semibold))
          .textCase(.uppercase)
        Image(systemName: "clock.fill")
          .accessibilityHidden(true)
      }
      .foregroundStyle(.secondary)
      Text(minutes.formattedAsMinutes)
        .font(.body.weight(.semibold))
    }
    .multilineTextAlignment(.center)
    .accessibilityElement(children: .combine)
  }
}
