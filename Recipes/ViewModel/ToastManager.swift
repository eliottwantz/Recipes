//
//  ToastManager.swift
//  Recipes
//
//  Created by Eliott on 28-12-2025.
//

import SwiftUI

/// The message shown for a moment above the cooking buttons. Only for what has no better place:
/// what the user just did shows where they did it.
@MainActor @Observable
final class ToastManager {
  static let shared = ToastManager()

  struct Toast: Identifiable, Equatable {
    enum Style: Equatable {
      case message(icon: String, isError: Bool)
      /// Large, to read from across the kitchen.
      case answer
    }

    let id = UUID()
    let style: Style
    let title: String
    var subtitle: String?
    /// Whether it offers to open the app's settings.
    var opensSettings = false
    /// Until dismissed when nil.
    var duration: Duration?
  }

  private(set) var currentToast: Toast?
  private var dismissTask: Task<Void, Never>?

  private init() {}

  /// Replaces the current toast.
  func show(_ toast: Toast) {
    dismissTask?.cancel()
    currentToast = toast
    AccessibilityNotification.Announcement([toast.title, toast.subtitle].compactMap(\.self).joined(separator: ". "))
      .post()
    guard let duration = toast.duration else { return }
    dismissTask = Task {
      try? await Task.sleep(for: duration)
      guard !Task.isCancelled else { return }
      dismiss()
    }
  }

  /// Stays until the user has read it, since they may be looking at the stove.
  func show(_ error: any Error, title: String) {
    show(
      Toast(
        style: .message(icon: "exclamationmark.triangle.fill", isError: true), title: title,
        subtitle: error.localizedDescription, opensSettings: error is TimerError))
  }

  func dismiss() {
    dismissTask?.cancel()
    dismissTask = nil
    currentToast = nil
  }
}
