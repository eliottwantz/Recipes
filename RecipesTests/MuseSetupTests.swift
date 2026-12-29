import Foundation
import Testing

@testable import Recipes

struct MuseSetupTests {
  @Test func pointsMuseAtThisAppsServer() {
    let prompt = MuseSetup.prompt(server: URL(string: "https://dev.recipes.develiott.com")!, language: "German")

    #expect(prompt.contains("Endpoint: https://dev.recipes.develiott.com/mcp"))
    #expect(prompt.contains("host `dev.recipes.develiott.com`"))
    #expect(prompt.contains("Write the recipe in German"))
  }

  @Test func namesTheIPhonesLanguageInEnglish() {
    #expect(!MuseSetup.recipeLanguage.isEmpty)
    #expect(Locale(identifier: "en").localizedString(forLanguageCode: "fr") == "French")
  }

  @Test(arguments: [
    ("fr_FR", "metric units"), ("fr_CA", "metric units"), ("en_GB", "metric units"),
    ("en_US", "US customary units"), ("en_US@measure=metric", "metric units"),
  ])
  func asksForTheUnitsOfTheLocale(identifier: String, units: String) {
    let prompt = MuseSetup.prompt(
      server: URL(string: "https://recipes.develiott.com")!, language: "English",
      measurementSystem: Locale(identifier: identifier).measurementSystem)

    #expect(prompt.contains("Use \(units)"))
  }

  @Test(arguments: ["French", "English"])
  func techniquesAreInFrenchAndMetricWhateverTheIPhone(language: String) {
    let prompt = MuseSetup.prompt(
      server: URL(string: "https://recipes.develiott.com")!, language: language,
      measurementSystem: .us)

    #expect(prompt.contains("Write the recipe in \(language)"))
    #expect(prompt.contains("Write techniques in French"))
    #expect(prompt.contains("Use only metric units (g, kg, ml, l, cm, °C) in techniques"))
  }

  @Test func classifiesBeforeExtracting() throws {
    let prompt = MuseSetup.prompt(server: URL(string: "https://recipes.develiott.com")!)

    let classification = try #require(prompt.range(of: "Classification"))
    let extraction = try #require(prompt.range(of: "Extraction:"))
    #expect(classification.lowerBound < extraction.lowerBound)
    for kind in ["- Recipe:", "- Technique:", "- Hybrid:"] { #expect(prompt.contains(kind)) }
    #expect(prompt.contains("two tools, `create_recipe` and `create_technique`"))
    // The examples have to be topics the server accepts.
    #expect("cuire-saumon-poele".slug == "cuire-saumon-poele")
    #expect("monter-blanc-oeuf".slug == "monter-blanc-oeuf")
  }

  /// A sheet is only a technique of its own when it doesn't come with its recipe.
  @Test func tellsWhereATechniqueSheetGoes() {
    let prompt = MuseSetup.prompt(server: URL(string: "https://recipes.develiott.com")!)

    for rule in [
      "Classify each source, including each photo in a batch",
      // The sheet alone: one technique, without a made-up link or author.
      "Sent on its own, it's a technique: send it with `create_technique`",
      "A technique from a photo has no `url`: leave it out",
      "include `author` only when it's printed on the sheet",
      // The sheet with its recipe: a section, and no technique.
      "fold it into that recipe as a named section",
      "don't send it as a technique too",
      "treat it as sent on its own and say so in your reply",
    ] { #expect(prompt.contains(rule)) }
  }

  @Test func asksMuseForTheChatID() {
    let prompt = MuseSetup.prompt(server: URL(string: "https://recipes.develiott.com")!, language: "French")

    #expect(prompt.contains("chat ID"))
    #expect(!prompt.contains("https://muse.ai/"))
  }

  @Test func findsTheChatIDInWhatWasPasted() {
    let id = UUID(uuidString: "cf98d13b-8249-4fd6-bdc5-26e5fe880708")

    #expect(MuseLink.chatID(in: "cf98d13b-8249-4fd6-bdc5-26e5fe880708") == id)
    #expect(MuseLink.chatID(in: "Side chat created.\n\nCF98D13B-8249-4FD6-BDC5-26E5FE880708\n") == id)
    #expect(MuseLink.chatID(in: "https://muse.ai/chat") == nil)
  }
}
