import SwiftUI

/// A recipe's photo, or artwork made from its emoji and a color when it has none.
struct RecipeArtwork: View {
  let photo: Data?
  let recipe: Recipe

  var body: some View {
    if let photo, !photo.isEmpty {
      DataImage(photo)
    } else {
      let colors = Self.palettes[Self.hue(of: recipe).rawValue]
      GeometryReader { geometry in
        let side = min(geometry.size.width, geometry.size.height)
        RadialGradient(
          colors: colors, center: UnitPoint(x: 0.3, y: 0.25), startRadius: 0,
          endRadius: max(geometry.size.width, geometry.size.height) * 1.1
        )
        .overlay {
          Text(RecipeEmoji.emoji(for: recipe))
            .font(.system(size: side * 0.42))
            .shadow(color: .black.opacity(0.25), radius: side * 0.04, y: side * 0.03)
        }
      }
      .accessibilityHidden(true)
    }
  }

  /// In the order of the palettes.
  nonisolated enum Hue: Int, CaseIterable {
    case sand, red, green, yellow, orange, purple, blue, pink
  }

  nonisolated static func hue(of recipe: Recipe) -> Hue {
    Hue(rawValue: RecipeEmoji.paletteIndex(for: recipe.name, count: Hue.allCases.count)) ?? .sand
  }

  /// Light to dark, warm enough to look like food.
  private static let palettes: [[Color]] = [
    [Color(red: 0.98, green: 0.90, blue: 0.74), Color(red: 0.84, green: 0.63, blue: 0.36)],
    [Color(red: 1.00, green: 0.66, blue: 0.55), Color(red: 0.78, green: 0.27, blue: 0.18)],
    [Color(red: 0.87, green: 0.95, blue: 0.73), Color(red: 0.42, green: 0.64, blue: 0.27)],
    [Color(red: 1.00, green: 0.93, blue: 0.66), Color(red: 0.91, green: 0.69, blue: 0.21)],
    [Color(red: 1.00, green: 0.78, blue: 0.62), Color(red: 0.86, green: 0.42, blue: 0.20)],
    [Color(red: 0.93, green: 0.86, blue: 1.00), Color(red: 0.56, green: 0.42, blue: 0.80)],
    [Color(red: 0.80, green: 0.92, blue: 1.00), Color(red: 0.27, green: 0.55, blue: 0.82)],
    [Color(red: 1.00, green: 0.84, blue: 0.88), Color(red: 0.84, green: 0.38, blue: 0.50)],
  ]
}
