import Foundation
import Testing
import UIKit

@testable import Recipes

struct RecipeImporterTests {
  private func page(_ json: String, type: String = "application/ld+json") -> String {
    "<html><script>var a = 1</script><script type=\"\(type)\">\(json)</script></html>"
  }

  @Test(arguments: [
    #"{"@type": "Recipe", "name": "Soup"}"#,
    #"[{"@type": "WebPage"}, {"@type": ["Recipe", "Article"], "name": "Soup"}]"#,
    #"{"@graph": [{"@type": "Person"}, {"@type": "http://schema.org/Recipe", "name": "Soup"}]}"#,
    #"{"@type": "WebPage", "mainEntity": {"@type": "Recipe", "name": "Soup"}}"#,
    "<!-- {\"@type\": \"Recipe\", \"name\": \"Soup\"} -->",
    #"{&quot;@type&quot;: &quot;Recipe&quot;, &quot;name&quot;: &quot;Soup&quot;}"#,
    "{\"@type\": \"Recipe\", \"name\": \"Soup\", \"description\": \"two\nlines\"}",
  ])
  func findsTheRecipe(json: String) {
    #expect(RecipeImporter.schemaRecipe(inHTML: page(json))?.name == "Soup")
  }

  @Test func keepsEscapedQuotes() {
    let recipe = RecipeImporter.schemaRecipe(
      inHTML: page(#"{"@type": "Recipe", "name": "The &quot;best&quot; \u0022soup\u0022"}"#))
    #expect(recipe?.name == #"The "best" "soup""#)
  }

  @Test func ignoresPagesWithoutARecipe() {
    #expect(RecipeImporter.schemaRecipe(inHTML: page(#"{"@type": "RecipeBook"}"#)) == nil)
    #expect(RecipeImporter.schemaRecipe(inHTML: "<html></html>") == nil)
  }

  @Test func givesTheSameRowsForTheSameRecipe() async {
    let id = UUID()
    let source = SchemaRecipe(name: "Soup", ingredients: ["Water"], steps: [.init(text: "Boil.")])
    let first = await RecipeImporter().details(for: source, id: id)
    let second = await RecipeImporter().details(for: source, id: id)
    #expect(first.ingredients.map(\.id) == second.ingredients.map(\.id))
    #expect(first.instructions.map(\.id) == second.instructions.map(\.id))
    #expect(first.ingredients[0].id != first.instructions[0].id)
  }

  @Test func shrinksEmbeddedPhotos() async throws {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let size = CGSize(width: 3000, height: 1500)
    let png = UIGraphicsImageRenderer(size: size, format: format).pngData {
      UIColor.red.setFill()
      $0.fill(CGRect(origin: .zero, size: size))
    }
    let source = SchemaRecipe(
      name: "Soup", images: ["data:image/png;base64," + png.base64EncodedString()])
    let photo = try #require(await RecipeImporter().details(for: source).photos.first)
    #expect(UIImage(data: photo.photoData)?.size == CGSize(width: 2048, height: 1024))
    #expect(UIImage(data: photo.thumbnailData)?.size == CGSize(width: 400, height: 200))
  }
}
