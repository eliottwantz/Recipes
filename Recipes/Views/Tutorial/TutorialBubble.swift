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
          if !skipIsBelow {
            Spacer()
            skipButton(for: tutorial)
          }
        }
        Text(lesson.message).font(.subheadline)
        if lesson == .fillIn { fillInButton(for: tutorial) }
        if skipIsBelow {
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

  private func fillInButton(for tutorial: Tutorial) -> some View {
    Button {
      Task { await tutorial.fillIn() }
    } label: {
      // The words need the room at large text sizes.
      Label {
        Text("Fill it in for me")
      } icon: {
        if !typeSize.isAccessibilitySize { Image(systemName: "wand.and.sparkles") }
      }
        .font(.headline)
        .foregroundStyle(Color.tutorial)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.white, in: .capsule)
        .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .disabled(tutorial.isFillingIn)
    .padding(.top, 8)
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
  /// Draws attention to a control during the lessons about it. It's disabled during the others.
  /// - Parameter isTarget: False for others like it, which stay disabled.
  func tutorialTarget(
    _ lessons: Tutorial.Lesson..., cornerRadius: CGFloat, isTarget: Bool = true
  ) -> some View {
    modifier(TutorialTarget(lessons: isTarget ? lessons : [], cornerRadius: cornerRadius))
  }

  /// For toolbar buttons, which can't have an outline.
  @ViewBuilder func tutorialProminent(_ isTaught: Bool) -> some View {
    if isTaught {
      buttonStyle(.glassProminent).tint(.tutorial)
    } else {
      self
    }
  }

  /// For the controls that no lesson is about.
  func disabledInTutorial() -> some View {
    modifier(DisabledInTutorial())
  }
}

private struct TutorialTarget: ViewModifier {
  let lessons: [Tutorial.Lesson]
  let cornerRadius: CGFloat
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  func body(content: Content) -> some View {
    let isTarget = tutorial.map { lessons.contains($0.lesson) }
    content
      .disabled(isTarget == false)
      .overlay {
        if isTarget == true {
          RoundedRectangle(cornerRadius: cornerRadius + 5)
            .strokeBorder(Color.tutorialHighlight, lineWidth: 3)
            .padding(-5)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
        }
      }
  }
}

private struct DisabledInTutorial: ViewModifier {
  @Environment(Tutorial.self) private var tutorial: Tutorial?

  func body(content: Content) -> some View {
    content.disabled(tutorial != nil)
  }
}

extension Color {
  /// Unlike anything else in the app, so that it's clear what belongs to the tutorial.
  static let tutorial = Color(red: 0.11, green: 0.36, blue: 0.72)
  /// Light enough to stand out on black.
  static let tutorialHighlight = tutorial.mix(with: .white, by: 0.25)
}
