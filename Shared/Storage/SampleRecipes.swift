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

    static let shakshuka = RecipeDetails(
      SchemaRecipe(
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000003"),
        name: "Weeknight Shakshuka",
        description: "Eggs gently poached in a spiced tomato and pepper sauce.",
        category: "Breakfast",
        cuisine: "Middle Eastern",
        keywords: "vegetarian, one-pan",
        servings: 2,
        prepMinutes: 10,
        cookMinutes: 15,
        ingredients: [
          "2 tbsp olive oil",
          "1 onion, diced",
          "1 red bell pepper, diced",
          "2 cloves garlic, minced",
          "1 tsp ground cumin",
          "1 tsp smoked paprika",
          "1 can crushed tomatoes",
          "4 eggs",
          "1/4 cup crumbled feta",
          "Fresh parsley, chopped",
        ],
        steps: [
          .init(text: "Soften onion and pepper in olive oil for 5 minutes."),
          .init(text: "Stir in garlic, cumin, and paprika, and cook for 1 minute."),
          .init(text: "Add tomatoes and simmer for 5 minutes, until slightly thickened."),
          .init(text: "Make 4 wells, crack in the eggs, cover, and cook for 6 minutes."),
          .init(text: "Top with feta and parsley, and serve with bread."),
        ]
      ))

    static let curry = RecipeDetails(
      SchemaRecipe(
        id: UUID(uuidString: "00000000-0000-4000-8000-000000000004"),
        name: "Thai Green Curry",
        description: "A fragrant coconut curry with chicken and crisp vegetables.",
        category: "Main course",
        cuisine: "Thai",
        keywords: "spicy, coconut",
        servings: 4,
        prepMinutes: 15,
        cookMinutes: 25,
        ingredients: [
          "1 tbsp vegetable oil",
          "3 tbsp green curry paste",
          "1 can coconut milk",
          "1 lb chicken thighs, sliced",
          "1 red bell pepper, sliced",
          "1 cup green beans, trimmed",
          "1 tbsp fish sauce",
          "1 tsp brown sugar",
          "1 handful Thai basil",
          "Jasmine rice, to serve",
        ],
        steps: [
          .init(section: "Curry", text: "Fry curry paste in oil for 1 minute, until fragrant."),
          .init(section: "Curry", text: "Stir in coconut milk and bring to a gentle simmer."),
          .init(section: "Curry", text: "Add chicken and simmer for 10 minutes."),
          .init(
            section: "Curry",
            text: "Add pepper and green beans, and cook for 5 more minutes."),
          .init(
            section: "To serve",
            text: "Season with fish sauce and sugar, stir in basil, and serve over rice."),
        ],
        nutrition: Nutrition(
          calories: 540, fatContent: 32, carbohydrateContent: 38, proteinContent: 30,
          sodiumContent: 820)
      ))

    static let all = [bruschetta, risotto, shakshuka, curry]

    static func insert(in db: Database) throws {
      for recipe in all { try recipe.save(in: db) }
    }

    /// Adds the sample recipes that aren't in the database, and leaves the others as they are.
    static func insertMissing(in db: Database) throws {
      for recipe in all where try Recipe.find(recipe.id).fetchCount(db) == 0 {
        try recipe.save(in: db)
      }
    }

    /// Earlier builds added the sample recipes before the sync engine was watching, so it never
    /// sent them, and iCloud rejected the photos added to them. Rewriting their rows unchanged
    /// makes the sync engine record and send them.
    static func sendUnsent(in db: Database) throws {
      for recipe in all {
        guard try Recipe.find(recipe.id).fetchCount(db) == 1,
          try SyncMetadata.find(recipe.recipe.syncMetadataID).fetchCount(db) == 0
        else { continue }
        let id = recipe.id
        try Recipe.find(id).update { $0.name = $0.name }.execute(db)
        try RecipeIngredient.where { $0.recipeId.eq(id) }.update { $0.text = $0.text }.execute(db)
        try RecipeInstruction.where { $0.recipeId.eq(id) }.update { $0.text = $0.text }.execute(db)
        try RecipePhoto.where { $0.recipeId.eq(id) }.update { $0.position = $0.position }
          .execute(db)
      }
    }
  }
#endif
