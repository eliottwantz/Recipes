import Foundation

/// What can be said while cooking, in English or French.
enum VoiceCommand: Equatable {
  case next, back, repeatStep, startTimer
  /// Stops reading aloud.
  case quiet
  /// "How much butter?"
  case amount(of: String)

  /// Understands a whole phrase. Everything around the command has to be a filler, such as "okay,
  /// next step please", so that "next week" in a conversation doesn't change the step.
  init?(_ phrase: String) {
    let words = Self.words(in: phrase)
    if let food = Self.foodAskedAbout(in: words) {
      self = .amount(of: food)
      return
    }
    let meaningful = words.filter { !Self.fillers.contains($0) }
    if meaningful.contains(where: Self.timers.contains) {
      let others = meaningful.filter { !Self.timers.contains($0) }
      guard !others.isEmpty, others.allSatisfy(Self.starts.contains) else { return nil }
      self = .startTimer
      return
    }
    // "Go back" and "next, next" are single commands too.
    guard let word = meaningful.first, Set(meaningful).count == 1,
      let command = Self.commands[word]
    else { return nil }
    self = command
  }

  /// Lowercase and without accents, since those depend on how it was heard.
  static func words(in text: String) -> [String] {
    text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
      .replacing("œ", with: "oe")
      .split { !$0.isLetter && !$0.isNumber }.map(String.init)
  }

  private static func foodAskedAbout(in words: [String]) -> String? {
    let text = words.joined(separator: " ")
    let question =
      /\b(?:how (?:much|many)|combien|quantite)\b(?: (?:of|de|d|du|des))?(?<rest>.*)$/
    guard let match = text.firstMatch(of: question) else { return nil }
    let food = match.rest.split(separator: " ").map(String.init)
      .filter { !questionWords.contains($0) }
    // "How much time is left?" isn't about an ingredient.
    guard !food.isEmpty, food.count <= 4, Set(food).isDisjoint(with: ["time", "longer", "temps", "minutes"])
    else { return nil }
    return food.joined(separator: " ")
  }

  private static let commands: [String: VoiceCommand] = [
    "next": .next, "continue": .next, "suivant": .next, "suivante": .next, "continuer": .next,
    "back": .back, "previous": .back, "precedent": .back, "precedente": .back, "retour": .back,
    "arriere": .back,
    "repeat": .repeatStep, "again": .repeatStep, "repete": .repeatStep, "repeter": .repeatStep,
    "repetez": .repeatStep, "relis": .repeatStep, "encore": .repeatStep,
    "stop": .quiet, "quiet": .quiet, "silence": .quiet, "arrete": .quiet, "arretez": .quiet,
  ]
  private static let timers: Set = [
    "timer", "timers", "minuteur", "minuterie", "chrono", "chronometre",
  ]
  private static let starts: Set = [
    "start", "set", "begin", "launch", "lance", "lancer", "lancez", "demarre", "demarrer",
    "demarrez", "mets", "met", "mettre", "commence",
  ]
  private static let fillers: Set = [
    "ok", "okay", "hey", "um", "uh", "so", "and", "now", "then", "please", "thanks", "go", "to",
    "the", "a", "an", "one", "step", "it", "that", "this", "can", "could", "you", "read", "me",
    "be", "s", "us", "let", "my", "for",
    "euh", "alors", "et", "maintenant", "puis", "merci", "va", "vas", "aller", "allez", "y", "la",
    "le", "l", "les", "un", "une", "etape", "il", "te", "vous", "plait", "peux", "tu", "pouvez",
    "en", "passe", "passer", "moi", "ca", "lire", "reviens", "revenir",
  ]
  private static let questionWords: Set = [
    "of", "the", "do", "does", "did", "i", "we", "you", "need", "needed", "needs", "is", "are",
    "there", "it", "should", "add", "put", "in", "for", "this", "recipe", "a", "to", "use", "again",
    "please", "was",
    "de", "d", "du", "des", "la", "le", "les", "l", "il", "en", "faut", "me", "nous", "on", "je",
    "dois", "doit", "mettre", "mets", "ajouter", "y", "a", "t", "pour", "cette", "recette",
    "besoin", "ai", "deja", "est", "ce", "que", "qu", "dans",
  ]
}

/// Finds commands in a transcript that keeps growing and being corrected.
struct VoiceCommandListener {
  private var handledWords = 0

  /// Reads what was said since the last time, once the user paused.
  /// - Parameter isFinal: Whether the next transcript starts over.
  mutating func phraseEnded(_ transcript: String, isFinal: Bool) -> String? {
    let words = transcript.split(whereSeparator: \.isWhitespace)
    let phrase = words.dropFirst(handledWords).joined(separator: " ")
    handledWords = isFinal ? 0 : words.count
    return phrase.isEmpty ? nil : phrase
  }
}
