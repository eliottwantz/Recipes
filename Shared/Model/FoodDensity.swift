//
//  FoodDensity.swift
//  Recipes
//

import Foundation

/// How to measure a food: liquids by volume, the rest on a scale.
enum FoodMeasure: Equatable {
  case liquid(gramsPerCup: Double)
  /// Pieces of vegetables and fruit leave gaps that depend on how they're cut, so nobody measures
  /// a weight of them in a jug.
  case solid(gramsPerCup: Double, isInPieces: Bool = false)

  var isLiquid: Bool {
    if case .liquid = self { true } else { false }
  }

  var isInPieces: Bool {
    if case .solid(_, isInPieces: true) = self { true } else { false }
  }

  var gramsPerMilliliter: Double {
    switch self {
    case .liquid(let gramsPerCup), .solid(let gramsPerCup, _): gramsPerCup / 240
    }
  }

  /// Recognizes the food an amount is followed by, such as "all-purpose flour, sifted" or
  /// "de sucre roux". Returns `nil` for foods without a dependable weight, rather than guessing.
  init?(foodAfterAmount text: String) {
    var words = Self.words(in: text)
    if let cut = words.firstIndex(where: Self.endsName.contains) { words.removeSubrange(cut...) }
    words.removeAll(where: Self.fillers.contains)
    while let last = words.last, Self.preparations.contains(last) { words.removeLast() }
    guard !words.isEmpty else { return nil }

    // The food comes last in English ("coconut milk") and first in French ("lait de coco"). The
    // longest name wins, so that "peanut butter" isn't butter.
    for length in stride(from: min(words.count, Self.longestName), to: 0, by: -1) {
      let measure =
        Self.english[words.suffix(length).joined(separator: " ")]
        ?? Self.french[words.prefix(length).joined(separator: " ")]
      if let measure {
        guard measure != .unknown else { return nil }
        self = measure
        return
      }
    }
    // Alone it's the spice, but "red pepper" is a vegetable.
    guard words == ["pepper"] else { return nil }
    self = .solid(gramsPerCup: 110)
  }

  // MARK: - Names

  /// For names that would otherwise match a food they don't weigh the same as.
  private static let unknown = FoodMeasure.solid(gramsPerCup: 0)

  /// Lowercase words without accents or plurals, up to the first punctuation.
  private static func words(in text: String) -> [String] {
    let name = text.prefix { !",;:.()[]!\n".contains($0) }
    return name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
      .replacing("œ", with: "oe")
      .split { !$0.isLetter && !$0.isNumber }
      .map { $0.count > 3 && $0.hasSuffix("s") ? String($0.dropLast()) : String($0) }
  }

  private static let endsName: Set = [
    "for", "at", "to", "in", "into", "with", "from", "over", "until", "and", "or", "plus", "then",
    "on", "if", "per", "each", "while", "et", "ou", "pour", "dan", "dans", "avec", "puis", "sur",
    "jusqu",
  ]
  private static let fillers: Set = [
    "of", "the", "a", "d", "de", "du", "des", "la", "le", "les", "l", "au", "aux",
  ]
  private static let preparations: Set = [
    "melted", "softened", "chopped", "diced", "minced", "grated", "shredded", "divided", "packed",
    "sifted", "optional", "cubed", "sliced", "crumbled", "drained", "rinsed", "toasted",
  ]

  private static let english = table([
    // Flours and starches
    "flour": 120, "whole wheat flour": 113, "almond flour": 96, "coconut flour": 128,
    "rice flour": 142, "cake flour": 115, "rye flour": 106, "cornstarch": 115, "corn starch": 115,
    "potato starch": 160, "tapioca starch": 115, "cornmeal": 138, "semolina": 163, "polenta": 160,
    "breadcrumbs": 112, "bread crumbs": 112, "panko": 50, "panko breadcrumbs": 50,
    "panko bread crumbs": 50,
    // Sugars
    "sugar": 200, "brown sugar": 213, "powdered sugar": 115, "icing sugar": 115,
    "confectioners sugar": 115, "confectioner s sugar": 115, "honey": 336, "syrup": 320,
    "maple syrup": 312, "molasses": 340, "agave": 336, "agave nectar": 336, "jam": 320,
    // Baking
    "baking powder": 192, "baking soda": 240, "yeast": 150, "cream of tartar": 144,
    "cocoa": 84, "cocoa powder": 84, "espresso powder": 90, "chocolate chips": 170,
    "chocolate chunks": 170, "gelatin": 150,
    // Dairy
    "butter": 227, "margarine": 227, "shortening": 190, "ghee": 205, "sour cream": 230,
    "creme fraiche": 230, "ice cream": 140, "whipped cream": 60, "yogurt": 245, "yoghurt": 245,
    "condensed milk": 306, "powdered milk": 120, "dry milk": 120, "milk powder": 120,
    "cheese": 113, "cream cheese": 230, "cottage cheese": 225, "goat cheese": 120,
    "ricotta": 245, "ricotta cheese": 245, "mascarpone": 230, "parmesan": 100,
    "parmesan cheese": 100, "parmigiano reggiano": 100, "pecorino": 100, "cheddar": 113,
    "mozzarella": 113, "gruyere": 113, "feta": 150, "feta cheese": 150, "egg whites": 243,
    // Spreads and sauces
    "peanut butter": 258, "almond butter": 255, "cashew butter": 255, "cocoa butter": 218,
    "apple butter": 280, "tahini": 240, "mayonnaise": 225, "mayo": 225, "ketchup": 272,
    "mustard": 250, "dry mustard": 105, "mustard powder": 105, "ground mustard": 105,
    "tomato paste": 262, "tomato sauce": 245, "tomato puree": 250, "crushed tomatoes": 245,
    "curry paste": 240, "miso": 275, "miso paste": 275, "pesto": 225, "salsa": 260,
    "applesauce": 245, "pumpkin puree": 245, "hummus": 245,
    // Grains, beans and nuts
    "rice": 198, "cooked rice": 160, "wild rice": 160, "cauliflower rice": 0, "quinoa": 170,
    "cooked quinoa": 185, "couscous": 175, "bulgur": 150, "oats": 90, "oatmeal": 90,
    "lentils": 190, "chickpeas": 165, "beans": 180, "vanilla beans": 0,
    "coffee beans": 85, "peas": 140, "split peas": 200, "corn": 150,
    "corn kernels": 150, "almonds": 140, "sliced almonds": 90, "slivered almonds": 115,
    "walnuts": 115, "pecans": 110, "cashews": 135, "peanuts": 145, "hazelnuts": 135,
    "pistachios": 125, "pine nuts": 135, "sesame seeds": 144, "chia seeds": 170,
    "poppy seeds": 140, "sunflower seeds": 140, "pumpkin seeds": 130, "flax seeds": 160,
    "flaxseed": 160, "shredded coconut": 85, "coconut flakes": 60, "raisins": 150,
    "dried cranberries": 120,
    "sun dried tomatoes": 110, "dried mushrooms": 0, "garlic": 136, "ginger": 90, "zest": 96,
    // Salt and spices. Coarse salts vary too much from one brand to the next.
    "salt": 288, "kosher salt": 0, "coarse salt": 0, "flaky salt": 0, "flaky sea salt": 0,
    "coarse sea salt": 0, "rock salt": 0, "celery salt": 230, "garlic salt": 230,
    "black pepper": 110, "white pepper": 115, "ground pepper": 110, "cayenne": 86,
    "cayenne pepper": 86, "red pepper flakes": 86, "chili flakes": 86, "cinnamon": 125,
    "cumin": 100, "cumin seeds": 100, "paprika": 110, "turmeric": 145, "nutmeg": 106,
    "chili powder": 130, "curry powder": 100, "ground coriander": 86, "garam masala": 100,
    "allspice": 90, "cardamom": 96, "ground cloves": 100, "garlic powder": 150,
    "onion powder": 115, "dried oregano": 48, "dried thyme": 48, "dried basil": 34,
  ], pieces: [
    "onion": 150, "carrot": 130, "celery": 110, "bell pepper": 150, "tomatoes": 180,
    "tomato": 180, "cherry tomatoes": 150, "grape tomatoes": 150, "mushrooms": 75, "spinach": 30,
    "frozen spinach": 155, "cooked spinach": 180, "broccoli": 90, "broccoli florets": 90,
    "green beans": 110, "bean sprouts": 100, "blueberries": 145, "strawberries": 150,
    "raspberries": 125, "cranberries": 100,
  ], liquids: [
    "water": 240, "milk": 245, "buttermilk": 245, "cream": 238, "half": 242, "oil": 218,
    "broth": 240, "stock": 240, "juice": 248, "vinegar": 240, "wine": 238, "beer": 240,
    "cider": 245, "coffee": 240, "espresso": 240, "rum": 228, "brandy": 228, "whiskey": 228,
    "vodka": 228, "sake": 238, "mirin": 260, "extract": 211, "soy sauce": 280, "tamari": 280,
    "fish sauce": 288, "worcestershire sauce": 275, "worcestershire": 275, "hot sauce": 245,
    "oyster sauce": 300,
  ])

  private static let french = table([
    "farine": 120, "farine d'amande": 96, "poudre d'amande": 96, "farine de riz": 142,
    "farine complète": 113, "farine de coco": 128, "farine de maïs": 138, "fécule": 115,
    "maïzena": 115, "semoule": 170, "chapelure": 112, "sucre": 200, "sucre glace": 115,
    "sucre en poudre": 200, "sucre roux": 213, "sucre brun": 213, "cassonade": 213,
    "miel": 336, "sirop": 320, "mélasse": 340, "confiture": 320, "levure": 150,
    "levure chimique": 192, "poudre à pâte": 192, "bicarbonate": 240, "crème de tartre": 144,
    "cacao": 84, "pépites de chocolat": 170, "beurre": 227, "beurre de cacahuète": 258,
    "beurre d'arachide": 258, "beurre d'amande": 255, "beurre de cacao": 218,
    "crème fraîche": 230, "crème sure": 230, "crème glacée": 140, "crème fouettée": 60,
    "yaourt": 245, "yogourt": 245, "lait concentré sucré": 306, "lait condensé": 306,
    "lait en poudre": 120, "fromage râpé": 113, "fromage frais": 230, "fromage à la crème": 230,
    "parmesan": 100, "mozzarella": 113, "gruyère": 113, "emmental": 113, "feta": 150,
    "ricotta": 245, "mascarpone": 230, "moutarde": 250, "mayonnaise": 225, "ketchup": 272,
    "concentré de tomate": 262, "pâte de tomate": 262, "sauce tomate": 245, "pâte de curry": 240,
    "riz": 198, "riz cuit": 160, "quinoa": 170, "couscous": 175, "boulgour": 150,
    "flocons d'avoine": 90, "avoine": 90, "lentilles": 190, "pois chiches": 165,
    "petits pois": 140, "maïs": 150, "amandes": 140,
    "amandes effilées": 90, "noix": 115, "noix de pécan": 110, "noix de cajou": 135,
    "noix de coco": 85, "noix de muscade": 106, "noisettes": 135, "raisins secs": 150,
    "graines de sésame": 144, "graines de chia": 170, "tomates séchées": 110,
    "champignons séchés": 0, "ail": 136, "gingembre": 90,
    "sel": 288, "gros sel": 0, "fleur de sel": 0, "sel casher": 0, "poivre": 110,
    "cannelle": 125, "cumin": 100, "paprika": 110, "curcuma": 145, "muscade": 106,
    "piment de Cayenne": 86, "ail en poudre": 150,
  ], pieces: [
    "oignon": 150, "carotte": 130, "céleri": 110, "tomates": 180, "tomates cerises": 150,
    "champignons": 75, "épinards": 30, "haricots verts": 110, "bleuets": 145, "myrtilles": 145,
    "fraises": 150, "framboises": 125,
  ], liquids: [
    "eau": 240, "lait": 245, "lait concentré": 256, "crème": 238, "babeurre": 245, "huile": 218,
    "bouillon": 240, "jus": 248, "vinaigre": 240, "vin": 238, "bière": 240, "cidre": 245,
    "café": 240, "rhum": 228, "extrait": 211, "sauce soja": 280, "sauce soya": 280,
    "sauce de poisson": 288, "sauce nuoc mam": 288, "sauce Worcestershire": 275,
    "sauce aux huîtres": 300,
  ])

  private static let longestName = 4

  private static func table(
    _ solids: KeyValuePairs<String, Double>, pieces: KeyValuePairs<String, Double>,
    liquids: KeyValuePairs<String, Double>
  ) -> [String: FoodMeasure] {
    func key(_ name: String) -> String {
      words(in: name).filter { !fillers.contains($0) }.joined(separator: " ")
    }
    let measures =
      solids.map { (key($0.key), FoodMeasure.solid(gramsPerCup: $0.value)) }
      + pieces.map { (key($0.key), FoodMeasure.solid(gramsPerCup: $0.value, isInPieces: true)) }
      + liquids.map { (key($0.key), FoodMeasure.liquid(gramsPerCup: $0.value)) }
    return Dictionary(measures) { first, _ in first }
  }
}
