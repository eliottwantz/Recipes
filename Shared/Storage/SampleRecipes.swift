#if DEBUG
  import Foundation
  import SQLiteData

  /// Content for the simulator, previews and tests.
  enum SampleRecipes {
    static let bruschetta = RecipeDetails(
      SchemaRecipe(
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000001"),
        name: "Heirloom Tomato Bruschetta",
        description: "Crisp toast topped with garlicky summer tomatoes.",
        category: "Appetizer",
        cuisine: "Italian",
        keywords: "summer, vegetarian",
        servings: 6,
        prepMinutes: 15,
        cookMinutes: 5,
        ingredients: [
          "1 baguette",
          "2 cups diced heirloom tomatoes",
          "2 cloves garlic, minced",
          "6 fresh basil leaves, chopped",
          "2 tbsp extra-virgin olive oil",
          "Salt and pepper to taste",
        ],
        steps: [
          .init(text: "Slice baguette and toast for 5 minutes, until golden."),
          .init(text: "Toss tomatoes, garlic, basil, and olive oil with salt and pepper."),
          .init(text: "Spoon tomato mixture over warm baguette slices and serve immediately."),
        ]
      ))

    static let risotto = RecipeDetails(
      SchemaRecipe(
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000002"),
        name: "Creamy Mushroom Risotto",
        author: "Ada Example",
        url: "https://example.com/risotto",
        category: "Main course",
        cuisine: "Italian",
        servings: 4,
        prepMinutes: 10,
        cookMinutes: 35,
        ingredients: [
          "4 cups vegetable broth",
          "1 cup arborio rice",
          "8 oz cremini mushrooms, sliced",
          "1 shallot, minced",
          "2 cloves garlic, minced",
          "1/2 cup dry white wine",
          "1/2 cup grated parmesan",
          "2 tbsp butter",
          "2 tbsp olive oil",
          "Salt and pepper to taste",
        ],
        steps: [
          .init(section: "Mushrooms", text: "Sauté mushrooms in olive oil for 8 to 10 minutes."),
          .init(section: "Risotto", text: "Warm broth in a saucepan over low heat."),
          .init(
            section: "Risotto",
            text: "Cook shallot and garlic in butter until fragrant, then stir in rice."),
          .init(
            section: "Risotto",
            text: "Deglaze with wine, then add broth one ladle at a time for about 20 minutes."),
          .init(
            section: "Risotto",
            text: "Fold in mushrooms and parmesan once rice is creamy. Season and serve hot."),
        ],
        nutrition: Nutrition(
          calories: 420, fatContent: 16, carbohydrateContent: 52, proteinContent: 12,
          sodiumContent: 640)
      ))

    static func insert(in db: Database) throws {
      for recipe in [bruschetta, risotto] { try recipe.save(in: db) }
    }
  }
#endif
