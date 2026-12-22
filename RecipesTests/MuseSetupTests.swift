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
