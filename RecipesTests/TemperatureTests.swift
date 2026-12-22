import Testing

@testable import Recipes

struct TemperatureTests {
  @Test(arguments: [
    ("Bake at 350°F for 20 minutes.", "Bake at 350°F / 180°C for 20 minutes."),
    ("Bake at 400F.", "Bake at 400°F / 200°C."),
    ("Bake at 425 degrees F", "Bake at 425°F / 220°C"),
    ("Bake at 375 degrees Fahrenheit", "Bake at 375°F / 190°C"),
    ("Preheat the oven to 350 degrees.", "Preheat the oven to 350°F / 180°C."),
    ("Cuire 1 h 30 à 180 °C", "Cuire 1 h 30 à 350 °F / 180 °C"),
    ("Préchauffer le four à 200°", "Préchauffer le four à 400°F / 200°C"),
    ("Enfourner à 180 degrés Celsius", "Enfourner à 350°F / 180°C"),
    ("Bake at 350-375°F", "Bake at 350-375°F / 180-190°C"),
    ("Cuire de 180 à 200 °C", "Cuire de 350 à 400 °F / 180 à 200 °C"),
    ("Roast to 165°F inside", "Roast to 165°F / 74°C inside"),
    ("Heat the syrup to 118°C", "Heat the syrup to 244°F / 118°C"),
    ("Freeze at -18°C", "Freeze at 0°F / -18°C"),
    ("Bake (350°F), then rest", "Bake (350°F / 180°C), then rest"),
  ])
  func addsTheOtherScale(text: String, expected: String) {
    #expect(normalized(text.showingBothTemperatures(fahrenheitFirst: true)) == expected)
  }

  @Test(arguments: [
    ("Bake at 350°F (175°C).", "Bake at 175°C / 350°F."),
    ("Bake at 180C/350F/gas 4", "Bake at 180°C / 350°F/gas 4"),
    ("Bake at 350 degrees F (175 degrees C)", "Bake at 175°C / 350°F"),
    ("Bake at 180°C or 350°F", "Bake at 180°C / 350°F"),
    ("Bake at 180C/160C fan", "Bake at 180°C / 350°F/160°C / 325°F fan"),
    ("Start at 450°F, then 350°F", "Start at 230°C / 450°F, then 180°C / 350°F"),
  ])
  func keepsTheNumbersOfBothScales(text: String, expected: String) {
    #expect(normalized(text.showingBothTemperatures(fahrenheitFirst: false)) == expected)
  }

  @Test(arguments: [
    "Rotate the pan 180 degrees", "Turn 360 degrees", "Add 250 g flour", "Use 2 C flour",
    "Lower the oven by 25°F", "Baisser le four de 20 °C", "Cook for 20 minutes", "",
  ])
  func leavesTheRestAlone(text: String) {
    #expect(text.showingBothTemperatures(fahrenheitFirst: true) == text)
  }

  @Test func stillFindsTheTimes() {
    let text = "Bake 1 h 30 at 180°C, then 10 minutes at 200°C"
      .showingBothTemperatures(fahrenheitFirst: true)
    #expect(text.detectTimes().map(\.totalSeconds) == [5400, 600])
  }

  private func normalized(_ text: String) -> String {
    text.replacing("\u{A0}", with: " ")
  }
}
