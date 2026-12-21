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
            .foregroundStyle(Color.accentForeground)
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
    for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
      if let page = SharedPage(propertyList: try await load(.propertyList, from: provider)) {
        return page
      }
    }
    for provider in providers where provider.canLoadObject(ofClass: URL.self) {
      let link = try await loadObject(URL.self, from: provider)
      if link.scheme?.hasPrefix("http") == true { return SharedPage(html: nil, url: link) }
    }
    for provider in providers where provider.canLoadObject(ofClass: String.self) {
      let text = try await loadObject(String.self, from: provider)
      if let link = Self.firstLink(in: text) { return SharedPage(html: nil, url: link) }
    }
    throw ShareImportFailure.invalidURL
  }

  nonisolated private static func firstLink(in text: String) -> URL? {
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    return detector?
      .matches(in: text, range: NSRange(text.startIndex..., in: text))
      .compactMap(\.url)
      .first { $0.scheme?.hasPrefix("http") == true }
  }

  private func load(_ type: UTType, from provider: NSItemProvider) async throws -> Data {
    try await withCheckedThrowingContinuation { continuation in
      _ = provider.loadDataRepresentation(for: type) { data, error in
        continuation.resume(with: Self.result(data, error))
      }
    }
  }

  private func loadObject<Object: _ObjectiveCBridgeable & Sendable>(
    _ type: Object.Type, from provider: NSItemProvider
  ) async throws -> Object where Object._ObjectiveCType: NSItemProviderReading {
    try await withCheckedThrowingContinuation { continuation in
      _ = provider.loadObject(ofClass: type) { object, error in
        continuation.resume(with: Self.result(object, error))
      }
    }
  }

  nonisolated private static func result<Value>(_ value: Value?, _ error: (any Error)?)
    -> Result<Value, ShareImportFailure>
  {
    if let value { .success(value) }
    else if let error { .failure(.itemProvider(error)) }
    else { .failure(.emptyPayload) }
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
  fileprivate init?(propertyList data: Data) {
    // The page can arrive as an archived dictionary or as a plain property list.
    let archived = try? NSKeyedUnarchiver.unarchivedObject(
      ofClasses: [NSDictionary.self, NSString.self, NSArray.self, NSNumber.self], from: data)
    let plain = try? PropertyListSerialization.propertyList(from: data, format: nil)
    guard
      let results = (archived ?? plain) as? [String: Any],
      let page = results[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any],
      let html = page["html"] as? String
    else { return nil }
    self.init(html: html, url: (page["url"] as? String).flatMap(URL.init(string:)))
  }
}
