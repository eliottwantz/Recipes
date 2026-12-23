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

  var isQuestion: Bool {
    if case .amount = self { true } else { false }
  }

  /// "How much of", without what.
  static func isUnfinishedQuestion(_ phrase: String) -> Bool {
    let words = words(in: phrase)
    return words.joined(separator: " ").contains(/\b(?:how (?:much|many)|combien|quantite)\b/)
      && words.drop { !["much", "many", "combien", "quantite"].contains($0) }.dropFirst()
        .allSatisfy(questionWords.contains)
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
  /// "How much…", when the user paused before saying what.
  private var unfinishedQuestion: String?

  /// Reads what was said since the last command, once the user paused.
  /// - Parameter isFinal: Whether the transcript won't be corrected anymore, and the next one starts
  ///   over. Until then a question may end in half a word, such as "how much butt".
  mutating func command(in transcript: String, isFinal: Bool) -> (VoiceCommand, phrase: String)? {
    let words = transcript.split(whereSeparator: \.isWhitespace)
    let phrase = words.dropFirst(handledWords).joined(separator: " ")
    if isFinal { handledWords = 0 }
    guard !phrase.isEmpty else { return nil }

    guard isFinal else {
      guard let command = VoiceCommand(phrase), !command.isQuestion else { return nil }
      handledWords = words.count
      return (command, phrase)
    }
    let question = unfinishedQuestion.map { $0 + " " + phrase }
    unfinishedQuestion = nil
    if let command = VoiceCommand(phrase) { return (command, phrase) }
    if VoiceCommand.isUnfinishedQuestion(phrase) {
      unfinishedQuestion = phrase
    } else if let question, let command = VoiceCommand(question) {
      return (command, question)
    }
    return nil
  }
}
