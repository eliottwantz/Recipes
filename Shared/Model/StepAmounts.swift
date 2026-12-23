import Foundation

extension RecipeDetails {
  /// The text of each step with the amount of every ingredient it adds: "Add the flour (240 g)".
  ///
  /// A wrong amount is worse than none, so an ingredient only gets one where it's first mentioned,
  /// and none at all when the recipe splits it between steps or when the name could mean two of
  /// the ingredients.
  ///
  /// The amounts already written in the steps are scaled too.
  func stepTexts(scaledBy scale: Double = 1, metric: Bool) -> [String] {
    let names = ingredients.map { IngredientName($0.text) }
    let steps = instructions.map { StepWords($0.text) }
    var split = Set(names.indices.filter { names[$0].isDivided })
    var insertions: [Int: (step: Int, position: String.Index)] = [:]
    var edits = steps.map { scale == 1 ? [] : $0.scaledKnownFoods(by: scale) }

    for (stepIndex, step) in steps.enumerated() {
      for mention in step.mentions(of: names) {
        if mention.isPart {
          split.insert(mention.ingredient)
        } else if insertions[mention.ingredient] == nil {
          insertions[mention.ingredient] = (stepIndex, mention.end)
        }
        if scale != 1, let written = mention.written,
          let edit = step.scaled(written, by: scale)
        {
          // The longer one has all of "1 cup plus 2 tbsp".
          edits[stepIndex].removeAll { edit.range.contains($0.range.lowerBound) }
          if !edits[stepIndex].contains(where: { $0.range.overlaps(edit.range) }) {
            edits[stepIndex].append(edit)
          }
        }
      }
    }
    for (ingredient, insertion) in insertions.sorted(by: { $0.key < $1.key })
    where !split.contains(ingredient) {
      guard let amount = names[ingredient].amount(scaledBy: scale, metric: metric) else { continue }
      edits[insertion.step].append(
        StepEdit(range: insertion.position..<insertion.position, text: " (\(amount))"))
    }
    return zip(steps, edits).map { $0.applying($1) }
  }
}

extension RecipeDetails {
  /// The ingredients a step mentions, in the recipe's order.
  func ingredients(usedIn step: RecipeInstruction) -> [RecipeIngredient] {
    let used = StepWords(step.text).uses(of: ingredients.map { IngredientName($0.text) })
    return ingredients.indices.filter(used.contains).map { ingredients[$0] }
  }
}

/// A part of a step to replace.
private struct StepEdit {
  let range: Range<String.Index>
  let text: String
}

/// What an ingredient is called, apart from its amount and preparation.
private struct IngredientName {
  private let ingredient: String
  /// "cloves" in "2 cloves garlic", for amounts that need it to make sense.
  private var countNoun: String?
  let words: [String]
  /// The word a step can shorten the name to: "oil" for "olive oil", but not "olive".
  private var head: String?
  /// Foods whose weight is known are also known by their exact name.
  private let isKnownFood: Bool
  let isDivided: Bool

  init(_ ingredient: String) {
    self.ingredient = ingredient
    let folded = ingredient.lowercased().folding(options: .diacriticInsensitive, locale: nil)
    isDivided = folded.contains(/\b(?:divided|separated|divise|separe|plus (?:more|extra)|en plus)/)

    let parsed = ingredient.parseIngredient()
    let rest = parsed.quantityUnitRange.map { String(ingredient[$0.upperBound...]) } ?? ingredient
    let name = rest.replacing(/\([^)]*\)/, with: " ").prefix { !",;:".contains($0) }
    isKnownFood = FoodMeasure(foodAfterAmount: String(name)) != nil

    var tokens = Word.all(in: String(name))
    if let end = tokens.firstIndex(where: { Self.endsName.contains($0.folded) }) {
      tokens.removeSubrange(end...)
    }
    if let first = tokens.first, Word.countNouns.contains(first.stem) {
      countNoun = first.text
      tokens.removeFirst()
    } else if tokens.count > 1, let last = tokens.last, Word.countNouns.contains(last.stem) {
      countNoun = last.text
      tokens.removeLast()
    }
    let isFrench = String(name).contains(/(?i)\b(?:de|du|des|à|au)\s|\bd['’]/)
    words = tokens.filter { !$0.isConnector && !Word.grammatical.contains($0.folded) }.map(\.stem)
    let meaningful = words.filter { !Word.vague.contains($0) }
    head = isFrench ? meaningful.first : meaningful.last
  }

  /// Whether these words of a step are this ingredient, rather than another that shares a word.
  func isMeant(by mentioned: [String]) -> Bool {
    let meaningful = mentioned.filter { !Word.vague.contains($0) }
    guard let head, !meaningful.isEmpty else { return false }
    if Word.genericHeads.contains(head), meaningful.count < 2, words.count > 1 { return false }
    return meaningful.contains(head) || !isKnownFood
  }

  func amount(scaledBy scale: Double, metric: Bool) -> String? {
    if metric, let amount = ingredient.metricAmount(scaledBy: scale) { return amount.text }
    guard let scaled = ingredient.scaledIngredient(by: scale) else { return nil }
    let amount = scaled.amount.trimmingCharacters(in: .whitespaces)
    return countNoun.map { "\(amount) \($0)" } ?? amount
  }

  private static let endsName: Set = [
    "for", "at", "to", "in", "into", "with", "from", "or", "plus", "cut", "pour", "ou", "avec",
    "dans", "coupe", "coupes", "coupee", "coupees", "en", "sans", "without", "sur", "on",
  ]
}

private struct Word {
  let text: String
  let range: Range<String.Index>
  let folded: String
  let stem: String

  var isConnector: Bool { Self.connectors.contains(folded) }

  static func all(in text: String) -> [Word] {
    text.matches(of: /\p{L}+/).map { match in
      let folded = match.output.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        .replacing("œ", with: "oe")
      return Word(
        text: String(match.output), range: match.range, folded: folded, stem: stem(folded))
    }
  }

  private static func stem(_ word: String) -> String {
    if word.hasSuffix("oes"), word.count > 4 { return String(word.dropLast(2)) }
    if word.hasSuffix("eaux") { return String(word.dropLast()) }
    if word == "leaves" { return "leaf" }
    return word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss")
      ? String(word.dropLast()) : word
  }

  static let connectors: Set = ["of", "the", "a", "de", "d", "du", "des", "la", "le", "les", "l", "au", "aux"]

  /// Words that ingredients contain without being about them, which any step can contain too.
  static let grammatical: Set = [
    "and", "as", "an", "by", "per", "not", "non", "very", "about", "if", "your", "some", "more",
    "needed", "taste", "optional", "et", "un", "une", "par", "tres", "bien", "environ", "si",
    "votre", "gout", "besoin", "plus", "moins", "que", "qui", "ne", "pas", "ce", "se", "son",
    "sa", "ses", "facultatif",
  ]

  static let countNouns: Set = [
    "clove", "slice", "can", "tin", "jar", "packet", "package", "bunch", "handful", "sprig",
    "pinch", "stalk", "head", "piece", "leaf", "gousse", "tranche", "boite", "pot", "sachet",
    "paquet", "botte", "bouquet", "poignee", "brin", "branche", "pincee", "morceau", "feuille",
  ]
  /// Words that describe an ingredient, and so don't name it by themselves.
  static let vague: Set = [
    "white", "red", "green", "black", "yellow", "brown", "dry", "dried", "whole", "ground",
    "grated", "warm", "hot", "cold", "fresh", "freshly", "large", "small", "medium", "room",
    "temperature", "unsalted", "salted", "plain", "purpose", "all", "extra", "virgin", "ripe",
    "chopped", "minced", "sliced", "diced", "crushed", "cooked", "raw", "boneless", "skinless",
    "blanc", "blanche", "rouge", "vert", "verte", "noir", "jaune", "roux", "sec", "seche",
    "chaud", "froid", "rape", "moulu", "frai", "fraiche", "gros", "grosse", "petit", "petite",
    "hache", "entier", "doux", "mou", "fondu", "vierge",
  ]
  /// Alone, these usually mean what's being made: "simmer the sauce" isn't about the fish sauce.
  static let genericHeads: Set = [
    "sauce", "paste", "powder", "seed", "flake", "extract", "juice", "mix", "stock", "zest",
    "pate", "poudre", "graine", "extrait", "jus", "zeste", "water", "eau",
  ]
  /// What a step calls the dish itself.
  static let dishes: Set = ["sauce", "mix", "melange"]
}

/// The words of a step, to find ingredients in.
private struct StepWords {
  struct Mention {
    let ingredient: Int
    let end: String.Index
    /// Whether it's only some of it, such as "half the butter", or the step already says how much,
    /// such as "2 tbsp of the butter" or "the butter (30 g)".
    let isPart: Bool
    /// The amount the step gives, before or after the name.
    var written: Written?
  }

  enum Written {
    case before(Range<String.Index>)
    case inParentheses(Range<String.Index>)
  }

  let text: String
  private let words: [Word]

  init(_ text: String) {
    self.text = text
    words = Word.all(in: text)
  }

  /// The ingredients that are mentioned, all of them when a name could mean several: "onions" for
  /// red and yellow onions, but not for green onions when there are also plain ones.
  func uses(of names: [IngredientName]) -> Set<Int> {
    var uses: Set<Int> = []
    var start = 0
    while start < words.count {
      let found = candidates(at: start, in: names)
      guard let longest = found.first?.end else {
        // Not enough to give it an amount, but enough to list it: "the stock" for chicken stock.
        let word = words[start]
        let named = names.indices.filter { names[$0].words.contains(word.stem) }
        if named.count == 1, !word.isConnector, !Word.vague.contains(word.stem),
          !Word.countNouns.contains(word.stem), !Word.dishes.contains(word.stem)
        {
          uses.insert(named[0])
        }
        start += 1
        continue
      }
      let exact = found.filter { $0.share == 1 }
      if mention(of: found[0].ingredient, start..<longest) != nil {
        uses.formUnion((exact.isEmpty ? found : exact).map(\.ingredient))
      }
      start = longest
    }
    return uses
  }

  /// The ingredients that the words from here could mean, only those matching the most words.
  private func candidates(
    at start: Int, in names: [IngredientName]
  ) -> [(ingredient: Int, end: Int, share: Double)] {
    let found = names.indices.compactMap { index -> (ingredient: Int, end: Int, share: Double)? in
      let name = names[index]
      let end = endOfRun(from: start, in: name.words)
      let run = words[start..<end].filter { !$0.isConnector }.map(\.stem)
      guard !run.isEmpty, name.isMeant(by: run) else { return nil }
      return (index, end, Double(Set(run).count) / Double(Set(name.words).count))
    }
    let longest = found.map(\.end).max()
    return found.filter { $0.end == longest }
  }

  func mentions(of names: [IngredientName]) -> [Mention] {
    var mentions: [Mention] = []
    var start = 0
    while start < words.count {
      let candidates = candidates(at: start, in: names)
      guard let longest = candidates.first?.end else {
        start += 1
        continue
      }
      let share = candidates.map(\.share).max()!
      let best = candidates.filter { $0.share == share }
      if best.count == 1, let mention = mention(of: best[0].ingredient, start..<longest) {
        mentions.append(mention)
      }
      start = longest
    }
    return mentions
  }

  /// Follows the words of a name, through a connector as in "huile d'olive".
  private func endOfRun(from start: Int, in name: [String]) -> Int {
    guard name.contains(words[start].stem) else { return start }
    var end = start
    var index = start
    while index < words.count, index == start || isAdjacent(index - 1, index) {
      if name.contains(words[index].stem) {
        end = index + 1
      } else if !words[index].isConnector {
        break
      }
      index += 1
    }
    return end
  }

  private func mention(of ingredient: Int, _ run: Range<Int>) -> Mention? {
    var end = run.upperBound
    if end < words.count, isAdjacent(end - 1, end) {
      let next = words[end].stem
      if Word.countNouns.contains(next) { end += 1 }
      if Self.otherFoods.contains(next) { return nil }
      if Self.parts.contains(next) {
        return Mention(ingredient: ingredient, end: words[end - 1].range.upperBound, isPart: true)
      }
    }

    // Up to the punctuation before it.
    let before = text[..<words[run.lowerBound].range.lowerBound]
    let clause = before.suffix(while: { !",;:.!?()".contains($0) })
      .lowercased().folding(options: .diacriticInsensitive, locale: nil)
    if clause.contains(/\b(?:mixture|melange)\s+(?:of|de)\s+$/) { return nil }
    let nameEnd = words[end - 1].range.upperBound
    let (amountBefore, isScalable) = self.amountBefore(words[run.lowerBound].range.lowerBound)
    let after = text[nameEnd...].prefixMatch(of: Self.amountAfter)
    let written: Written? =
      if let after {
        .inParentheses(after.1.startIndex..<after.1.endIndex)
      } else if let amountBefore, isScalable {
        .before(amountBefore)
      } else {
        nil
      }
    return Mention(
      ingredient: ingredient, end: nameEnd,
      isPart: clause.contains(Self.partBefore) || amountBefore != nil || after != nil,
      written: written)
  }

  /// Finds "2 tbsp" in "2 tbsp of the butter".
  private func amountBefore(_ name: String.Index) -> (Range<String.Index>?, isScalable: Bool) {
    guard
      let match = Self.writtenAmount.firstMatch(
        in: text, range: NSRange(text.startIndex..<name, in: text)),
      let range = Range(match.range(withName: "amount"), in: text)
    else { return (nil, false) }
    // A number without a unit only counts what directly follows it: "2 large eggs".
    let hasUnit = match.range(withName: "unit").location != NSNotFound
    let between = Range(match.range(withName: "between"), in: text).map { String(text[$0]) } ?? ""
    return (range, hasUnit || Word.all(in: between).allSatisfy { Word.vague.contains($0.stem) })
  }

  // MARK: - Scaling

  func scaledKnownFoods(by scale: Double) -> [StepEdit] {
    text.amountsOfKnownFoods().compactMap { scaled(.before($0), by: scale) }
  }

  func scaled(_ written: Written, by scale: Double) -> StepEdit? {
    switch written {
    case .before(let range):
      guard !isForEach(range),
        let scaled = String(text[range]).scaledIngredient(by: scale)
      else { return nil }
      return StepEdit(range: range, text: scaled.amount + scaled.rest)
    case .inParentheses(let range):
      guard !isForEach(range) else { return nil }
      return String(text[range]).scaledInParentheses(by: scale)
        .map { StepEdit(range: range, text: $0) }
    }
  }

  func applying(_ edits: [StepEdit]) -> String {
    var result = ""
    var position = text.startIndex
    for edit in edits.sorted(by: { $0.range.lowerBound < $1.range.lowerBound }) {
      result += text[position..<edit.range.lowerBound] + edit.text
      position = edit.range.upperBound
    }
    return result + text[position...]
  }

  /// "Top each with 1 tbsp cheese" and "1 cup broth at a time" stay the same for more servings:
  /// there are more of them instead.
  private func isForEach(_ amount: Range<String.Index>) -> Bool {
    let before = text[..<amount.lowerBound].split(separator: /[.;!?]\s+/).last ?? ""
    let after = text[amount.upperBound...].split(separator: /[.;!?]\s+/).first ?? ""
    let forEach =
      /\b(?:at a time|each|every|per|apiece|chaque|chacune?|à la fois|par (?:personne|portion|part))\b/
      .ignoresCase()
    return before.contains(forEach) || after.contains(forEach)
      || before.contains(/\binto\s+$/.ignoresCase())
  }

  private func isAdjacent(_ first: Int, _ second: Int) -> Bool {
    text[words[first].range.upperBound..<words[second].range.lowerBound]
      .allSatisfy { $0.isWhitespace || "-'’".contains($0) }
  }

  /// After an ingredient's name, these make it something else: "tomato sauce", "flour mixture".
  private static let otherFoods: Set = [
    "mixture", "sauce", "paste", "soup", "broth", "stock", "powder", "oil", "butter", "bread",
    "milk", "cream", "dough", "batter", "base", "wash", "syrup", "water",
  ]
  private static let parts: Set = ["yolk", "white", "zest", "juice", "peel", "rind"]

  private static var partBefore: Regex<Substring> {
    /\b(?:half|third|quarter|some|remaining|rest|reserved|more|additional|another|little|bit|few|each|moitie|tiers|quart|reste|restante?s?|peu|jaunes?|blancs?|zeste|jus)(?:\s+(?:of|the|de|du|des|la|le|les|with)\b|\s+d['’]|\s+\p{L}+)?\s*(?:(?:the|la|le|les)\s+)?(?:l['’])?$/
  }
  private static let writtenAmount: NSRegularExpression = {
    let amount = IngredientPattern.amountWithUnit
    // Not a time, a temperature or a length, nor the start of a longer number.
    let count =
      #"\#(Quantity.pattern)(?![\d.,/⁄]*\d|\s*(?:min|sec|h\b|hour|heure|°|º|deg|inch|cm|pouce|%|["”]))"#
    let sameAmount = #"\s*\([^()]*\d[^()]*\)|\s*/\s*\#(amount)"#
    return try! NSRegularExpression(
      pattern: #"(?<![\p{L}\p{N}]|[.,/⁄-])"#
        + #"(?<amount>(?:\#(amount)\s*(?:(?:plus|and|et|\+|&)\s+)?)?(?:(?<unit>\#(amount))|\#(count))"#
        + #"(?:\#(sameAmount))?)"#
        + #"(?<between>(?:\s*(?!(?:and|or|with|to|et|ou|avec)\b)\p{L}+\.?){0,2}?)\s*"#
        + #"(?:(?:of|the|de|du|des|la|le|les)\s+)*(?:[dl]['’])?$"#,
      options: .caseInsensitive)
  }()
  private static var amountAfter: Regex<(Substring, Substring)> {
    /\s*\(([^)]*[\d½⅓⅔¼¾⅛](?!\d|\s*(?:min|sec|h\b|hour|heure|°|deg))[^)]*)\)/
  }
}

extension StringProtocol {
  /// The end of the text, as long as every character matches.
  fileprivate func suffix(while predicate: (Character) -> Bool) -> SubSequence {
    self[(lastIndex { !predicate($0) }.map(index(after:)) ?? startIndex)...]
  }
}
