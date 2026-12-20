//
//  ShareReviewView.swift
//  RecipeShareExtension
//
//  Created by Eliott on 2025-10-25.
//

import SwiftUI
import UniformTypeIdentifiers

struct ShareExtensionScreen: View {
  let context: NSExtensionContext
  let openURL: (URL) -> Void

  enum Phase: Equatable {
    case importing
    case imported(RecipeDetails)
    /// The page has no recipe data the app can read by itself.
    case needsMuse(URL)
    case error(String)
  }
  @State private var phase: Phase = .importing

  private let importer = RecipeImporter()

  init(
    context: NSExtensionContext, storage: Result<Void, any Error>,
    openURL: @escaping (URL) -> Void
  ) {
    self.context = context
    self.openURL = openURL
    if case .failure(let error) = storage {
      _phase = State(initialValue: .error(error.localizedDescription))
    }
  }

  var body: some View {
    Group {
      switch phase {
      case .importing:
        VStack {
          Text("Extracting recipe from web page...")
          ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
          loadInitialShare(from: context)
        }
      case .imported(let extractedRecipeDetail):
        AddRecipeScreen(recipeDetails: extractedRecipeDetail) {
          Storage.noteChangesFromExtension()
          context.completeRequest(returningItems: nil)
        }
      case .needsMuse(let url):
        NavigationStack {
          ContentUnavailableView {
            Label("Ask Muse", systemImage: "sparkles")
          } description: {
            Text(
              "This page has no recipe data to import. Muse can extract it: the request is copied, so just paste and send it."
            )
          } actions: {
            Button("Copy and open Muse") {
              MuseLink.copyRequest(for: url)
              openURL(MuseLink.destination)
              context.completeRequest(returningItems: nil)
            }
            .buttonStyle(.glassProminent)
          }
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("Cancel", systemImage: "xmark") {
                cancel()
              }
            }
          }
        }
      case .error(let message):
        NavigationStack {
          ContentUnavailableView(
            "Extraction Failed",
            systemImage: "exclamationmark.circle.fill",
            description: Text(message)
          )
          .toolbar {
            ToolbarItem(placement: .cancellationAction) {
              Button("Cancel", systemImage: "xmark") {
                cancel()
              }
            }
          }
        }
      }
    }
    .tint(Color.accent)
  }

  private func loadInitialShare(from context: NSExtensionContext) {
    guard phase == .importing else { return }
    Task { await loadSharedContent(from: context) }
  }

  private func loadSharedContent(from context: NSExtensionContext) async {
    do {
      let shared = try await resolveSharedPage(from: context)
      if let url = shared.url, MuseLink.needsMuse(url) {
        phase = .needsMuse(url)
        return
      }
      do {
        let html: String
        if let sharedHTML = shared.html {
          html = sharedHTML
        } else if let url = shared.url {
          html = try await importer.html(from: url)
        } else {
          throw ShareImportFailure.missingHTML
        }
        phase = .imported(try await importer.recipe(inHTML: html, sourceURL: shared.url))
      } catch {
        guard let url = shared.url else { throw error }
        phase = .needsMuse(url)
      }
    } catch {
      phase = .error(error.localizedDescription)
    }
  }

  private func resolveSharedPage(from context: NSExtensionContext) async throws -> SharedPage {
    let providers = context.inputItems
      .compactMap { $0 as? NSExtensionItem }
      .flatMap { $0.attachments ?? [] }

    // Safari provides the loaded page, other apps a link, and some only text containing a link.
    if let page = try await firstItem(of: .propertyList, in: providers, as: SharedPage.init(item:)) {
      return page
    }
    let link = try await firstItem(of: .url, in: providers) { item in
      (item as? URL).flatMap { $0.scheme?.hasPrefix("http") == true ? $0 : nil }
    }
    if let link { return SharedPage(html: nil, url: link) }
    let linkInText = try await firstItem(of: .plainText, in: providers) { item in
      (item as? String).flatMap(Self.firstLink(in:))
    }
    if let linkInText { return SharedPage(html: nil, url: linkInText) }
    throw ShareImportFailure.invalidURL
  }

  nonisolated private static func firstLink(in text: String) -> URL? {
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    return detector?
      .matches(in: text, range: NSRange(text.startIndex..., in: text))
      .compactMap(\.url)
      .first { $0.scheme?.hasPrefix("http") == true }
  }

  private func firstItem<Value: Sendable>(
    of type: UTType,
    in providers: [NSItemProvider],
    as convert: @escaping @Sendable (any NSSecureCoding) -> Value?
  ) async throws -> Value? {
    for provider in providers where provider.hasItemConformingToTypeIdentifier(type.identifier) {
      let value: Value? = try await withCheckedThrowingContinuation { continuation in
        provider.loadItem(forTypeIdentifier: type.identifier) { item, error in
          if let error {
            continuation.resume(throwing: ShareImportFailure.itemProvider(error))
          } else if let item {
            continuation.resume(returning: convert(item))
          } else {
            continuation.resume(throwing: ShareImportFailure.emptyPayload)
          }
        }
      }
      if let value { return value }
    }
    return nil
  }

  private func cancel() {
    let error = NSError(
      domain: NSCocoaErrorDomain,
      code: CocoaError.userCancelled.rawValue,
      userInfo: nil
    )
    context.cancelRequest(withError: error)
  }

  private enum ShareImportFailure: LocalizedError {
    case missingHTML
    case emptyPayload
    case itemProvider(Error)
    case invalidURL

    var errorDescription: String? {
      switch self {
      case .missingHTML:
        return String(localized: "Please share again after the page finishes loading.")
      case .emptyPayload:
        return String(localized: "The shared item did not include any content.")
      case .itemProvider(let error):
        if let localized = error as? LocalizedError,
          let description = localized.errorDescription
        {
          return description
        }
        return String(localized: "Failed to read the shared content.")
      case .invalidURL:
        return String(localized: "The shared item does not contain a link.")
      }
    }
  }

}

private struct SharedPage: Sendable {
  let html: String?
  let url: URL?
}

extension SharedPage {
  /// Reads the result of `SharePreprocessor.js`.
  fileprivate init?(item: Any) {
    guard let results = item as? NSDictionary,
      let page = results[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any],
      let html = page["html"] as? String
    else { return nil }
    self.init(html: html, url: (page["url"] as? String).flatMap(URL.init(string:)))
  }
}
