//
//  Constants.swift
//  Recipes
//
//  Created by Eliott on 22-12-2025.
//

import Foundation

nonisolated enum Constants {
  static let appGroupID = "group.com.develiott.Recipes"
  static let bundleID = "com.develiott.Recipes"
  static let urlScheme = "recipes"

  /// Only available in the app itself, not in its extensions.
  static let apiURL = (Bundle.main.infoDictionary?["RECIPES_API_URL"] as? String)
    .flatMap(URL.init(string:))
}
