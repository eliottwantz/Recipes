import SwiftUI

/// What to do now, while the tutorial runs. Nothing otherwise.
struct TutorialBubble: View {
  @Environment(Tutorial.self) private var tutorial: Tutorial?
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    if let tutorial {
      let lesson = tutorial.lesson
      VStack(alignment: .leading, spacing: 4) {
        // Next to the title, unless large text needs the room.
        let skipIsBelow = typeSize.isAccessibilitySize
        HStack(alignment: .firstTextBaseline) {
          Text(lesson.title).font(.headline)
          if lesson.canBeSkipped, !skipIsBelow {
            Spacer()
            skipButton(for: tutorial)
          }
        }
        Text(lesson.message).font(.subheadline)
        if lesson.canBeSkipped, skipIsBelow {
          skipButton(for: tutorial).padding(.top, 4)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .id(lesson)
      .transition(.blurReplace)
      .foregroundStyle(.white)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .background(Color.tutorial, in: .rect(cornerRadius: 22))
      .padding(.horizontal, 16)
      .accessibilityElement(children: .contain)
      .onChange(of: lesson, initial: true) { _, lesson in
        let text = String(localized: lesson.title) + ". " + String(localized: lesson.message)
        AccessibilityNotification.Announcement(text).post()
      }
    }
  }

  private func skipButton(for tutorial: Tutorial) -> some View {
    Button("Skip", action: tutorial.skipLesson)
      .font(.subheadline.weight(.semibold))
      .underline()
      .buttonStyle(.plain)
      .lineLimit(1)
      .contentShape(.rect)
  }
}

extension View {
  /// Draws attention to a control during the lessons about it.
  func tutorialHighlight(_ lessons: Tutorial.Lesson..., cornerRadius: CGFloat) -> some View {
    modifier(TutorialHighlight(lessons: lessons, cornerRadius: cornerRadius))
  }
}

private struct TutorialHighlight: ViewModifier {
  let lessons: [Tutorial.Lesson]
  let cornerRadius: CGFloat
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  func body(content: Content) -> some View {
    content.overlay {
      if let tutorial, lessons.contains(tutorial.lesson) {
        RoundedRectangle(cornerRadius: cornerRadius + 5)
          .strokeBorder(Color.tutorial.mix(with: .white, by: 0.25), lineWidth: 3)
          .padding(-5)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
          .transition(.opacity)
      }
    }
  }
}

extension Color {
  /// Unlike anything else in the app, so that it's clear what belongs to the tutorial.
  static let tutorial = Color(red: 0.11, green: 0.36, blue: 0.72)
}
