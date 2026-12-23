//
//  View+Toast.swift
//  Recipes
//
//  Created by Eliott on 28-12-2025.
//

import SwiftUI

extension View {
  /// Shows the toasts from `ToastManager` at the bottom of the view.
  func toastPresenter() -> some View {
    modifier(ToastPresenterModifier())
  }
}

private struct ToastPresenterModifier: ViewModifier {
  private let toastManager = ToastManager.shared
  @State private var dragOffset: CGFloat = 0

  func body(content: Content) -> some View {
    content
      .overlay(alignment: .bottom) {
        if let toast = toastManager.currentToast {
          ToastView(toast: toast, onDismiss: toastManager.dismiss)
            .padding(.horizontal, 16)
            .offset(y: dragOffset)
            .gesture(
              DragGesture()
                .onChanged { dragOffset = max($0.translation.height, 0) }
                .onEnded { drag in
                  if drag.translation.height > 30 {
                    toastManager.dismiss()
                  } else {
                    withAnimation(.snappy) { dragOffset = 0 }
                  }
                }
            )
            .id(toast.id)
            .onAppear { dragOffset = 0 }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(.snappy, value: toastManager.currentToast)
  }
}
