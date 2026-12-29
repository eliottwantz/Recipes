#if DEBUG
  import SQLiteData
  import SwiftUI

  /// Gives a preview its own database with the sample recipes.
  struct SampleData: PreviewModifier {
    static func makeSharedContext() throws {
      try prepareDependencies {
        let database = try Storage.openDatabase()
        try database.write { db in
          try SampleRecipes.insert(in: db)
          try SampleTechniques.insertMissing(in: db)
        }
        $0.defaultDatabase = database
      }
    }

    func body(content: Content, context: Void) -> some View { content }
  }

  extension PreviewTrait where T == Preview.ViewTraits {
    @MainActor static var sampleData: Self { .modifier(SampleData()) }
  }
#endif
