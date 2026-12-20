import Dependencies
import Foundation
import SQLiteData

/// Finds the recipe in a web page, and downloads its photo.
struct RecipeImporter: Sendable {
  @concurrent
  func recipe(inHTML html: String, sourceURL: URL?) async throws -> RecipeDetails {
    guard var source = Self.schemaRecipe(inHTML: html) else { throw ImportError.noRecipe }
    guard source.name != nil else { throw ImportError.noName }
    source.url = sourceURL?.absoluteString ?? source.url
    // These describe the page, not the user's copy.
    source.id = nil
    source.dateCreated = nil
    return await details(for: source)
  }

  /// Converts the recipe and downloads its photo. A missing photo doesn't fail the import.
  @concurrent
  func details(for source: SchemaRecipe, id: UUID? = nil) async -> RecipeDetails {
    var details = RecipeDetails(source, id: id)
    let embedded = source.images.filter { $0.hasPrefix("data:") }
    for image in embedded.isEmpty ? Array(source.images.prefix(1)) : embedded {
      guard
        let data = await imageData(from: image, relativeTo: source.url),
        let photo = RecipePhoto(
          id: details.id.derived("photo", details.photos.count), recipeId: details.id,
          position: details.photos.count, imageData: data)
      else { continue }
      details.photos.append(photo)
    }
    return details
  }

  func html(from url: URL) async throws -> String {
    let (data, response) = try await data(from: url)
    guard response.mimeType?.contains("html") != false else { throw ImportError.notAWebPage }
    let encoding = response.textEncodingName.map {
      String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
          CFStringConvertIANACharSetNameToEncoding($0 as CFString)))
    }
    guard
      let html = String(data: data, encoding: .utf8)
        ?? encoding.flatMap({ String(data: data, encoding: $0) })
        ?? String(data: data, encoding: .isoLatin1)
    else { throw ImportError.notAWebPage }
    return html
  }

  private func imageData(from link: String, relativeTo page: String?) async -> Data? {
    if link.hasPrefix("data:") {
      return link.firstIndex(of: ",").flatMap { Data(base64Encoded: String(link[link.index(after: $0)...])) }
    }
    guard let url = URL(string: link, relativeTo: page.flatMap(URL.init(string:))) else { return nil }
    return try? await data(from: url).0
  }

  private func data(from url: URL) async throws -> (Data, URLResponse) {
    @Dependency(\.urlSession) var session
    guard ["http", "https"].contains(url.scheme?.lowercased()) else {
      throw ImportError.notAWebPage
    }
    let (data, response) = try await session.data(
      for: URLRequest(url: url, timeoutInterval: 20))
    guard let statusCode = (response as? HTTPURLResponse)?.statusCode, 200...299 ~= statusCode
    else { throw ImportError.unavailable }
    return (data, response)
  }

  // MARK: - Parsing

  static func schemaRecipe(inHTML html: String) -> SchemaRecipe? {
    let scripts = html.matches(
      of: #/(?is)<script[^>]*type\s*=\s*["']?application/ld\+json["']?[^>]*>(.*?)</script>/#)
    for script in scripts {
      if let json = json(from: String(script.1)), let recipe = recipeObject(in: json) {
        return SchemaRecipe(recipe)
      }
    }
    return nil
  }

  private static func json(from text: String) -> JSONValue? {
    func decode(_ text: String) -> JSONValue? {
      try? JSONDecoder().decode(JSONValue.self, from: Data(text.utf8))
    }
    if let json = decode(text) { return json }

    // Only repair what isn't valid: wrapped in comments, with raw line breaks inside texts, or
    // with the quotes themselves escaped.
    var repaired = text.replacing(#/<!--|-->|<!\[CDATA\[|\]\]>/#, with: "")
    repaired = String(
      String.UnicodeScalarView(repaired.unicodeScalars.map { $0.value < 0x20 ? " " : $0 }))
    return decode(repaired) ?? decode(repaired.replacing("&quot;", with: "\""))
  }

  private static func recipeObject(in json: JSONValue) -> JSONValue? {
    if let types = json["@type"]?.elements.compactMap(\.string),
      types.contains(where: { $0.split(whereSeparator: { "/:#".contains($0) }).last == "Recipe" })
    {
      return json
    }
    if case .array(let values) = json { return values.lazy.compactMap(recipeObject).first }
    return ["@graph", "mainEntity", "mainEntityOfPage"].lazy
      .compactMap { json[$0] }
      .compactMap(recipeObject)
      .first
  }

  enum ImportError: LocalizedError {
    case unavailable
    case notAWebPage
    case noRecipe
    case noName

    var errorDescription: String? {
      switch self {
      case .unavailable: String(localized: "The page could not be loaded.")
      case .notAWebPage: String(localized: "This link isn't a web page.")
      case .noRecipe: String(localized: "This page has no recipe data.")
      case .noName: String(localized: "The recipe on this page has no name.")
      }
    }
  }
}
