import AVFoundation
import Foundation
import Testing

@testable import Recipes

struct VoiceTests {
  @Test(arguments: [
    ("Next", VoiceCommand.next), ("Okay, next step please.", .next), ("next next", .next),
    ("Go back", .back), ("Previous step", .back), ("Repeat that", .repeatStep),
    ("Can you read it again?", .repeatStep), ("Stop.", .quiet),
    ("Start the timer", .startTimer), ("Set a timer please", .startTimer),
    ("How much butter?", .amount(of: "butter")), ("How many eggs do I need?", .amount(of: "eggs")),
    ("Okay, how much of the olive oil?", .amount(of: "olive oil")),
    ("Suivant", .next), ("Étape suivante, s'il te plaît", .next), ("Reviens en arrière", .back),
    ("Étape précédente", .back), ("Répète", .repeatStep), ("Lance le minuteur", .startTimer),
    ("Démarre la minuterie", .startTimer), ("Combien de beurre ?", .amount(of: "beurre")),
    ("Combien il faut de farine ?", .amount(of: "farine")),
    ("Combien d'œufs ?", .amount(of: "oeufs")), ("Arrête", .quiet),
  ])
  func understands(phrase: String, command: VoiceCommand) {
    #expect(VoiceCommand(phrase) == command)
  }

  /// Conversations in the kitchen.
  @Test(arguments: [
    "See you next week", "I'll be back in a minute", "Don't stop the timer", "Stop the timer",
    "Where is the timer?", "How much time is left?", "How much?", "La semaine suivante", "Okay",
    "Combien de temps ?", "",
  ])
  func ignoresTheRest(phrase: String) {
    #expect(VoiceCommand(phrase) == nil)
  }

  @Test func readsEachPhraseOnce() {
    var listener = VoiceCommandListener()
    func hear(_ transcript: String, isFinal: Bool = false) -> VoiceCommand? {
      listener.command(in: transcript, isFinal: isFinal)?.0
    }
    #expect(hear("Next") == .next)
    #expect(hear("Next") == nil)
    #expect(hear("Next how much butter") == nil)
    #expect(hear("Next, how much butter?", isFinal: true) == .amount(of: "butter"))
    #expect(hear("Back", isFinal: true) == .back)
  }

  @Test func waitsForTheWholeQuestion() {
    var listener = VoiceCommandListener()
    func hear(_ transcript: String, isFinal: Bool = false) -> VoiceCommand? {
      listener.command(in: transcript, isFinal: isFinal)?.0
    }
    // What the recognizer really gives.
    #expect(hear("Combien de b") == nil)
    #expect(hear("Combien de beur") == nil)
    #expect(hear("Combien de beurre", isFinal: true) == .amount(of: "beurre"))
    // With a pause in the middle.
    #expect(hear("Combien de", isFinal: true) == nil)
    #expect(hear("beurre", isFinal: true) == .amount(of: "beurre"))
    #expect(hear("How much", isFinal: true) == nil)
    #expect(hear("next", isFinal: true) == .next)
    #expect(hear("butter", isFinal: true) == nil)
  }

  @Test(arguments: [
    ("beurre", ["30 ml de beurre"]), ("bœufs", ["720-960 ml de bouillon de bœuf"]),
    ("gruyère", ["142 g de gruyère râpé", "28-57 g de gruyère, pour le dessus"]),
    ("ail", ["3 gousses d'ail"]),
  ])
  func findsFrenchAmounts(food: String, expected: [String]) throws {
    var recipe = RecipeDetails.empty
    recipe.ingredients = [
      "2 tbsp (30 ml) d'huile d'olive", "2 tbsp (30 ml) de beurre", "3 gousses d'ail",
      "3-4 cups (720-960 ml) de bouillon de bœuf", "5 oz (142 g) de gruyère râpé",
      "1-2 oz (28-57 g) de gruyère, pour le dessus",
    ].enumerated().map {
      RecipeIngredient(id: UUID(), recipeId: recipe.id, position: $0, text: $1)
    }
    let command = try #require(VoiceCommand("Combien de \(food) ?"))
    guard case .amount(let asked) = command else { Issue.record("\(command)"); return }
    #expect(
      recipe.ingredients(matching: asked).map { $0.answer(scaledBy: 1, metric: true) }
        .map { $0.replacing("\u{A0}", with: " ") } == expected)
  }

  @Test(arguments: [
    ("2 tbsp (30 ml) de beurre", "beurre"), ("2 tbsp (30 ml) d'huile d'olive", "huile d'olive"),
    ("3 gousses d'ail", "gousses d'ail"), ("2 cups of milk", "milk"),
    ("8 oz mushrooms, sliced", "mushrooms"), ("Oignons verts", "Oignons verts"),
  ])
  func namesIngredients(text: String, name: String) {
    #expect(text.ingredientName == name)
  }

  @Test func findsTheAmount() {
    let risotto = SampleRecipes.risotto
    func amounts(_ food: String, scale: Double = 1) -> [String] {
      risotto.ingredients(matching: food)
        .map { $0.answer(scaledBy: scale, metric: true) }
        .map { $0.replacing("\u{A0}", with: " ") }
    }
    #expect(amounts("butter") == ["28 g butter"])
    #expect(amounts("butter", scale: 2) == ["57 g butter"])
    #expect(amounts("mushroom") == ["227 g cremini mushrooms, sliced"])
    #expect(amounts("chocolate").isEmpty)
    #expect(SampleRecipes.shakshuka.ingredients(matching: "egg").map(\.text) == ["4 eggs"])
  }

  /// The voice would read "720-960" as one number.
  @Test(arguments: [
    ("720-960 ml de bouillon", "fr", "720 à 960 millilitres de bouillon"),
    ("720\u{2013}960\u{A0}ml broth", "en", "720 to 960 milliliters broth"),
    ("1-2 oz (28-57 g)", "en", "1 to 2 ounces (28 to 57 grams)"),
    ("1/2 - 3/4 cup", "en", "1/2 to 3/4 cups"), ("1-1/2 tsp", "en", "1 1/2 teaspoons"),
    ("a 9-inch pan", "en", "a 9-inch pan"),
  ])
  func readsRanges(text: String, language: String, expected: String) {
    #expect(text.spoken(in: language) == expected)
  }

  @Test func readsTextsNaturally() {
    #expect(
      "Bake 340 g at 350°F\u{A0}/ 180°C for 10 min.".spoken(in: "en")
        == "Bake 340 grams at 350°F for 10 minutes.")
    #expect("Add 1 tbsp oil and 2 tsp salt".spoken(in: "en") == "Add 1 tablespoon oil and 2 teaspoons salt")
    #expect("Add 1.1 kg".spoken(in: "en") == "Add 1.1 kilograms")
    #expect("2 c. à s. d'huile et 5 g de sel".spoken(in: "fr") == "2 cuillères à soupe d'huile et 5 grammes de sel")
    #expect(SampleRecipes.risotto.spokenLanguage == "en")
  }
}

@MainActor struct StepSpeakerTests {
  /// Otherwise the microphone turns off, while voice control still seems to be on.
  @Test func readingKeepsTheMicrophone() throws {
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.playAndRecord)
    let speaker = StepSpeaker()
    speaker.sharesAudioSession = true
    speaker.speak("Simmer.", in: "en")
    #expect(session.category == .playAndRecord)
    speaker.stop()
  }
}
