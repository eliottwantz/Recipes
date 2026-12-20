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

  private var importManager = RecipeImportManager()

  init(context: NSExtensionContext, openURL: @escaping (URL) -> Void) {
    self.context = context
    self.openURL = openURL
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
        RecipeImportScreen(recipeDetails: extractedRecipeDetail) {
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
          html = try await importManager.fetchHTML(from: url)
        } else {
          throw ShareImportFailure.missingHTML
        }
        phase = .imported(try await importManager.extractRecipe(from: html, sourceURL: shared.url))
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
    for provider in providers
    where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
      let item = try await loadItem(
        forTypeIdentifier: UTType.propertyList.identifier, from: provider)
      if let page = SharedPage(item: item) { return page }
    }
    for provider in providers
    where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
      let item = try await loadItem(forTypeIdentifier: UTType.url.identifier, from: provider)
      if let url = item as? URL, url.scheme?.hasPrefix("http") == true {
        return SharedPage(html: nil, url: url)
      }
    }
    for provider in providers
    where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
      let item = try await loadItem(forTypeIdentifier: UTType.plainText.identifier, from: provider)
      if let text = item as? String, let url = Self.firstLink(in: text) {
        return SharedPage(html: nil, url: url)
      }
    }
    throw ShareImportFailure.invalidURL
  }

  private static func firstLink(in text: String) -> URL? {
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    return detector?
      .matches(in: text, range: NSRange(text.startIndex..., in: text))
      .compactMap(\.url)
      .first { $0.scheme?.hasPrefix("http") == true }
  }

  private func loadItem(
    forTypeIdentifier typeIdentifier: String,
    from provider: NSItemProvider
  ) async throws -> Any {
    try await withCheckedThrowingContinuation { continuation in
      provider.loadItem(forTypeIdentifier: typeIdentifier, options: nil) { item, error in
        if let error {
          continuation.resume(throwing: ShareImportFailure.itemProvider(error))
        } else if let item {
          continuation.resume(returning: item)
        } else {
          continuation.resume(throwing: ShareImportFailure.emptyPayload)
        }
      }
    }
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
        return
          "Please share again after the page finishes loading."
      case .emptyPayload:
        return "The shared item did not include any content."
      case .itemProvider(let error):
        if let localized = error as? LocalizedError,
          let description = localized.errorDescription
        {
          return description
        }
        return "Failed to read the shared content."
      case .invalidURL:
        return "The shared item does not contain a link."
      }
    }
  }

}

private struct SharedPage {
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
