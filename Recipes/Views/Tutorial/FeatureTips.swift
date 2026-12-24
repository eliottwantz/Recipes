import SwiftUI
import TipKit

// Features that only make sense after a while, so the tutorial leaves them out. TipKit shows each
// until it's closed or used, and at most one new one a day.

/// Once there's something to find.
struct CookWithTip: Tip {
  @Parameter static var recipeCount: Int = 0

  var title: Text { Text("Cook with what you have") }
  var message: Text? { Text("Say or type your ingredients, and see which of your recipes use them.") }
  var image: Image? { Image(systemName: "basket") }
  var actions: [Action] { Action(id: "try") { Text("Try it") } }
  var rules: [Rule] { #Rule(Self.$recipeCount) { $0 >= 5 } }
}

/// Once the user has cooked two different recipes.
struct CookTogetherTip: Tip {
  @Parameter static var cookedRecipeCount: Int = 0

  var title: Text { Text("Cook several dishes") }
  var message: Text? { Text("Choose what’s for dinner, and get one timeline so everything is ready together.") }
  var image: Image? { Image(systemName: "fork.knife") }
  var actions: [Action] { Action(id: "try") { Text("Choose dishes") } }
  var rules: [Rule] { #Rule(Self.$cookedRecipeCount) { $0 >= 2 } }

  private static let cookedKey = "cookedRecipeIDs"

  static func noteCooked(_ id: Recipe.ID, defaults: UserDefaults = .standard) {
    var ids = defaults.stringArray(forKey: cookedKey) ?? []
    guard ids.count < 2, !ids.contains(id.uuidString) else { return }
    ids.append(id.uuidString)
    defaults.set(ids, forKey: cookedKey)
    cookedRecipeCount = ids.count
  }
}

/// Next to the link it's about, which only shows for recipes the user has changed.
struct CompareTip: Tip {
  var title: Text { Text("The original is safe") }
  var message: Text? { Text("See what you changed at any time, and go back if you prefer the original.") }
  var image: Image? { Image(systemName: "clock.arrow.circlepath") }
}

/// The third time the user cooks without any of the hands-free options.
struct FaceGesturesTip: Tip {
  static let cookedByHand = Event(id: "cookedByHand")

  var title: Text { Text("Cook without touching the screen") }
  var message: Text? { Text("Turn on Face Gestures, then wink to change step.") }
  var image: Image? { Image(systemName: "face.smiling") }
  var rules: [Rule] { #Rule(Self.cookedByHand) { $0.donations.count >= 2 } }
}
