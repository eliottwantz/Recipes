//
//  Button+Style.swift
//  Recipes
//
//  Created by Eliott on 2025-11-14.
//

import SwiftUI

struct ToolbarButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .labelStyle(.iconOnly)
      .font(.title2)
      .tint(.primary)
      .foregroundColor(
        configuration.role == .destructive ? Color.red : nil
      )
      .frame(width: 48, height: 48)
      .contentShape(.circle)
      .glassEffect(.regular.interactive(), in: .circle)
  }
}

extension ButtonStyle where Self == ToolbarButtonStyle {
  static var toolbar: ToolbarButtonStyle { ToolbarButtonStyle() }
}
