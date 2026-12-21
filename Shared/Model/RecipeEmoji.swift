import Foundation

/// The emoji and colors that stand for a recipe without a photo, guessed from its words.
enum RecipeEmoji {
  static let fallback = "🍽️"

  /// The emoji of the first entry that the recipe's name mentions, then its other details.
  static func emoji(for recipe: Recipe) -> String {
    let texts = [recipe.name, recipe.category, recipe.cuisine, recipe.keywords].compactMap(\.self)
    for text in texts {
      let words = words(in: text)
      if let entry = table.first(where: { $0.keys.contains(where: words.contains) }) {
        return entry.emoji
      }
    }
    return fallback
  }

  /// A palette index that stays the same for a name across launches, unlike `hashValue`.
  static func paletteIndex(for name: String, count: Int) -> Int {
    guard count > 0 else { return 0 }
    let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
    return sum % count
  }

  /// Folded words, with their singular when they end in "s" or "x".
  private static func words(in text: String) -> Set<String> {
    var words = Set<String>()
    for word in text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
      .split(whereSeparator: { !$0.isLetter })
    {
      let word = String(word)
      words.insert(word)
      if word.count > 3, word.hasSuffix("s") || word.hasSuffix("x") { words.insert(String(word.dropLast())) }
      if word.hasSuffix("ies") { words.insert(word.dropLast(3) + "y") }
    }
    return words
  }

  /// Checked in order, so dishes come before the ingredients they contain.
  private static let table: [(keys: [String], emoji: String)] = [
    (["pancake", "crepe", "waffle", "gaufre", "blini"], "🥞"),
    (["pizza", "calzone"], "🍕"),
    (["burger", "hamburger"], "🍔"),
    (["taco", "burrito", "quesadilla", "fajita", "enchilada"], "🌮"),
    (["sushi", "maki", "onigiri"], "🍣"),
    (["ramen", "pho", "noodle", "nouille", "udon", "soba"], "🍜"),
    (["curry", "dal", "dahl", "korma", "masala"], "🍛"),
    (["risotto", "rice", "riz", "paella", "pilaf", "biryani"], "🍚"),
    (
      [
        "pasta", "pate", "spaghetti", "lasagna", "lasagne", "penne", "tagliatelle", "gnocchi",
        "macaroni", "carbonara", "ravioli", "linguine",
      ], "🍝"
    ),
    (["soup", "soupe", "potage", "veloute", "stew", "ragout", "chili", "bouillon", "gaspacho", "gazpacho"], "🍲"),
    (["salad", "salade", "bowl", "taboule", "tabbouleh"], "🥗"),
    (["sandwich", "toast", "bruschetta", "croque", "tartine", "wrap"], "🥪"),
    (["bread", "pain", "loaf", "focaccia", "baguette", "brioche", "bagel"], "🍞"),
    (["croissant", "viennoiserie", "breakfast", "brunch"], "🥐"),
    (["cookie", "biscuit", "sable", "shortbread"], "🍪"),
    (["cake", "gateau", "brownie", "muffin", "cupcake", "cheesecake", "madeleine"], "🍰"),
    (["tart", "tarte", "pie", "quiche", "clafoutis", "crumble"], "🥧"),
    (["sorbet", "glace", "gelato"], "🍨"),
    (["chocolate", "chocolat", "mousse"], "🍫"),
    (["egg", "oeuf", "omelette", "omelet", "shakshuka", "frittata"], "🍳"),
    (["chicken", "poulet", "turkey", "dinde", "volaille"], "🍗"),
    (["beef", "boeuf", "steak", "pork", "porc", "lamb", "agneau", "veal", "veau"], "🥩"),
    (["fish", "poisson", "salmon", "saumon", "tuna", "thon", "cod", "cabillaud"], "🐟"),
    (["shrimp", "crevette", "prawn", "lobster", "homard"], "🍤"),
    (["mushroom", "champignon"], "🍄"),
    (["tomato", "tomate"], "🍅"),
    (["potato", "patate", "fries", "frite", "gratin"], "🥔"),
    (["smoothie", "juice", "jus", "cocktail", "drink", "boisson", "lemonade", "limonade"], "🥤"),
    (["lemon", "citron"], "🍋"),
    (["strawberry", "fraise"], "🍓"),
    (["apple", "pomme"], "🍎"),
    (["banana", "banane"], "🍌"),
    (["vegetable", "legume", "vegan", "veggie", "vegetarien", "vegetarian"], "🥦"),
    (["dessert", "sweet", "sucre"], "🧁"),
  ]
}
