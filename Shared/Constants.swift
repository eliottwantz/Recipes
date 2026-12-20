//
//  Constants.swift
//  Recipes
//
//  Created by Eliott on 22-12-2025.
//

import Foundation

/// Values that differ between the development and production apps come from the xcconfig files
/// in Configuration, through each target's Info.plist.
nonisolated enum Constants {
  /// Names the logs and the keychain service. The same in both environments.
  static let bundleID = "com.develiott.Recipes"
  static let appGroupID = infoPlistValue("APP_GROUP_ID")
  static let urlScheme = infoPlistValue("APP_URL_SCHEME")

  /// Only available in the app itself, not in its extensions.
  static let apiURL = (Bundle.main.infoDictionary?["RECIPES_API_URL"] as? String)
    .flatMap(URL.init(string:))

  private static func infoPlistValue(_ key: String) -> String {
    guard let value = Bundle.main.infoDictionary?[key] as? String else {
      fatalError("\(key) is missing from Info.plist")
    }
    return value
  }
}
