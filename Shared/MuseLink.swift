//
//  MuseLink.swift
//  Recipes
//

import Foundation
import UIKit

/// Hands a request over to Muse. Muse has no documented way to prefill a message, so the request is
/// copied and the user's extraction thread is opened for them to paste it into.
enum MuseLink {
  private static let threadKey = "museThreadURL"
  private static var defaults: UserDefaults? { UserDefaults(suiteName: Constants.appGroupID) }

  /// The Muse thread dedicated to recipes, shared between the app and the share extension.
  static var thread: URL? {
    get { defaults?.url(forKey: threadKey) }
    set { defaults?.set(newValue, forKey: threadKey) }
  }

  static var destination: URL { thread ?? URL(string: "https://muse.ai/chat")! }

  static func validThread(_ text: String) -> URL? {
    guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
      url.scheme == "https", let host = url.host(), host == "muse.ai" || host == "www.muse.ai"
    else { return nil }
    return url
  }

  static func copyRequest(for link: URL) {
    UIPasteboard.general.string = String(
      localized: "Extract this recipe and add it to my Recipes app: \(link.absoluteString)")
  }

  static func copyRequest(forIngredients ingredients: String) {
    UIPasteboard.general.string = String(
      localized:
        """
        I have these ingredients: \(ingredients)

        Find 3 to 5 recipes online that use most of them, with links. Then add the ones I choose \
        to my Recipes app.
        """)
  }

  /// Video and social sites never embed recipe data, so there is no point downloading the page.
  static func needsMuse(_ url: URL) -> Bool {
    guard let host = url.host()?.lowercased() else { return false }
    return ["youtube.com", "youtu.be", "instagram.com", "tiktok.com"]
      .contains { host == $0 || host.hasSuffix(".\($0)") }
  }
}
