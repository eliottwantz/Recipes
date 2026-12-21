//
//  MuseLink.swift
//  Recipes
//

import Foundation
import UIKit

/// Hands a request over to Muse. Muse has no documented way to prefill a message, so the request is
/// copied and the user's Recipes side chat is opened for them to paste it into.
enum MuseLink {
  private static let chatIDKey = "museChatID"
  private static var defaults: UserDefaults? { UserDefaults(suiteName: Constants.appGroupID) }

  /// The Muse side chat dedicated to recipes, shared between the app and the share extension.
  /// Muse gives its `chat_id`, and the app builds the link itself.
  static var chatID: UUID? {
    get { defaults?.string(forKey: chatIDKey).flatMap(UUID.init(uuidString:)) }
    set { defaults?.set(newValue?.uuidString.lowercased(), forKey: chatIDKey) }
  }

  static func chatURL(_ id: UUID) -> URL {
    URL(string: "https://muse.ai/thread/\(id.uuidString.lowercased())")!
  }

  static var destination: URL { chatID.map(chatURL) ?? URL(string: "https://muse.ai/chat")! }

  /// The first chat ID in what was pasted, so a whole message from Muse works too.
  static func chatID(in text: String) -> UUID? {
    let uuid = /[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}/
    return text.firstMatch(of: uuid).flatMap { UUID(uuidString: String($0.output)) }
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
