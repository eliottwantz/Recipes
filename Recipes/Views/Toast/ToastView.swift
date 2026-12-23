//
//  ToastView.swift
//  Recipes
//
//  Created by Eliott on 28-12-2025.
//

import SwiftUI

/// A bar with a message, and a button when there's something to do about it.
struct ToastView: View {
  let toast: ToastManager.Toast
  let onDismiss: () -> Void

  @Environment(\.openURL) private var openURL
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    Group {
      switch toast.style {
      case .answer:
        StepText(text: toast.title)
          .font(.title.bold())
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 6)
      case .message(let icon, let isError):
        // The button gets its own row for large text.
        let layout =
          typeSize.isAccessibilitySize
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
          : AnyLayout(HStackLayout(spacing: 12))
        layout {
          message(icon: icon, isError: isError)
          buttons
        }
      }
    }
    .padding(14)
    .glassEffect(.regular, in: .rect(cornerRadius: 26))
    .accessibilityElement(children: .contain)
    .accessibilityAction(.escape, onDismiss)
  }

  private func message(icon: String, isError: Bool) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .font(.subheadline.weight(.bold))
        .foregroundStyle(.black)
        .frame(width: 34, height: 34)
        .background(isError ? AnyShapeStyle(.red) : AnyShapeStyle(.tint), in: .circle)
        // Next to the text, it would leave too little room for the words.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 2) {
        Text(toast.title)
          .font(.subheadline.weight(.semibold))
        if let subtitle = toast.subtitle {
          Text(subtitle)
            .font(.footnote)
            .foregroundStyle(Color.primary.opacity(0.7))
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  @ViewBuilder private var buttons: some View {
    if toast.duration == nil {
      HStack(spacing: 8) {
        if toast.opensSettings {
          Button("Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            onDismiss()
          }
          .font(.subheadline.weight(.semibold))
          .lineLimit(1)
        }
        Button("Close", systemImage: "xmark", action: onDismiss)
          .labelStyle(.iconOnly)
          .font(.footnote.weight(.bold))
      }
      .buttonStyle(.bordered)
      .buttonBorderShape(.capsule)
    }
  }
}

#Preview {
  VStack(spacing: 20) {
    ToastView(
      toast: .init(
        style: .message(icon: "exclamationmark.triangle.fill", isError: true),
        title: "The timer could not be started",
        subtitle: "Allow alarms for this app in the Settings app to use timers.",
        opensSettings: true)
    ) {}
    ToastView(
      toast: .init(
        style: .message(icon: "timer", isError: false),
        title: "No time in this step to start a timer for", duration: .seconds(4))
    ) {}
    ToastView(toast: .init(style: .answer, title: "227 g cremini mushrooms", duration: .seconds(6))) {}
  }
  .padding()
  .preferredColorScheme(.dark)
}
