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
    #expect(listener.phraseEnded("Next", isFinal: false) == "Next")
    #expect(listener.phraseEnded("Next", isFinal: false) == nil)
    #expect(listener.phraseEnded("Next how much butter", isFinal: false) == "how much butter")
    #expect(listener.phraseEnded("Next, how much butter?", isFinal: true) == nil)
    #expect(listener.phraseEnded("Back", isFinal: true) == "Back")
  }

  @Test func findsTheAmount() {
    let risotto = SampleRecipes.risotto
    func amounts(_ food: String, scale: Double = 1) -> [String] {
      risotto.amounts(of: food, scaledBy: scale, metric: true)
        .map { $0.replacing("\u{A0}", with: " ") }
    }
    #expect(amounts("butter") == ["28 g butter"])
    #expect(amounts("butter", scale: 2) == ["57 g butter"])
    #expect(amounts("mushroom") == ["227 g cremini mushrooms, sliced"])
    #expect(amounts("chocolate").isEmpty)
    #expect(SampleRecipes.shakshuka.amounts(of: "egg", scaledBy: 1, metric: true) == ["4 eggs"])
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
