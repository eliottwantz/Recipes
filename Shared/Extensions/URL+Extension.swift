//
//  URL+Extension.swift
//  Recipes
//
//  Created by Eliott on 21-11-2025.
//

import Foundation

extension URL: @retroactive Identifiable {
  public var id: URL { self }
}

extension URL {
  /// Nil for anything but a link to a web page.
  init?(webPage link: String) {
    guard let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased())
    else { return nil }
    self = url
  }
}
