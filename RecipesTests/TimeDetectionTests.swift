import Testing

@testable import Recipes

struct TimeDetectionTests {
  @Test(arguments: [
    ("Cook for 5 minutes", [300]),
    ("Cook for 5 more minutes", [300]),
    ("Cuire 5 à 7 autres minutes", [300]),
    ("Cook for 5-7 minutes", [300]),
    ("Cook for 5–7 minutes", [300]),
    ("Bake 1 hour and 30 minutes", [5400]),
    ("Bake 1 1/2 hours", [5400]),
    ("Bake 1.5 hours", [5400]),
    ("Bake for 1 hour and a half", [5400]),
    ("Rest for half an hour", [1800]),
    ("Give it a 30-minute rest", [1800]),
    ("Boil for twenty-three minutes", [1380]),
    ("Boil for twenty five minutes", [1500]),
    ("Simmer 2 hours 5 to 7 minutes", [7500]),
    ("Steep 2 mins 30 secs", [150]),
    ("Sear 5 minutes, then simmer 10 minutes", [300, 600]),
    ("Cuire 1 h 30 à 180°C", [5400]),
    ("Cuire 1h30", [5400]),
    ("Laisser reposer 1 heure et demie", [5400]),
    ("Laisser reposer une demi-heure", [1800]),
    ("Mélanger 30 secondes", [30]),
    ("Cuire vingt-cinq minutes", [1500]),
    ("Stir often", []),
    ("Marinate for 24 hours", []),
    ("Add 0 minutes", []),
  ])
  func detects(text: String, seconds: [Int]) {
    #expect(text.detectTimes().map(\.totalSeconds) == seconds)
  }
}
