//
//  Color+Extension.swift
//  Recipes
//
//  Created by Eliott on 2025-10-18.
//

import SwiftUI
import UIKit

extension Color {
  /// Behind scrolling content: grey in light mode, so cards stand out, and black in dark mode.
  static let screenBackground = Color(
    uiColor: UIColor { $0.userInterfaceStyle == .dark ? .systemBackground : .secondarySystemBackground })

  /// Cards on `screenBackground`.
  static let cardBackground = Color(
    uiColor: UIColor { $0.userInterfaceStyle == .dark ? .secondarySystemBackground : .systemBackground })
}
