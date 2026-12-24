import SQLiteData
import SwiftUI

/// The running timers, each a way back to the step that started it.
struct CookingNowSection: View {
  let timers: [CookingTimer]

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Cooking now")
        .font(.title3.weight(.bold))
        .padding(.horizontal, 16)
        .accessibilityAddTraits(.isHeader)
      ForEach(timers.prefix(3)) { timer in
        CookingNowCard(timer: timer)
      }
    }
  }
}

private struct CookingNowCard: View {
  let timer: CookingTimer
  @FetchOne private var recipe: Recipe?
  @FetchOne private var thumbnail: Data?

  init(timer: CookingTimer) {
    self.timer = timer
    _recipe = FetchOne(wrappedValue: nil, Recipe.where { $0.id.eq(timer.recipeId) })
    _thumbnail = .thumbnail(of: timer.recipeId)
  }

  var body: some View {
    Button {
      AppRouter.shared.navigateToRecipe(timer.recipeId, cookingStep: timer.instructionStep ?? 0)
    } label: {
      HStack(spacing: 14) {
        Group {
          if let recipe {
            RecipeArtwork(photo: thumbnail, recipe: recipe)
          } else {
            Color.secondary.opacity(0.2)
          }
        }
        .frame(width: 58, height: 58)
        .clipShape(.rect(cornerRadius: 16))

        VStack(alignment: .leading, spacing: 2) {
          Text(timer.recipeName)
            .font(.headline)
            .lineLimit(1)
          if let step = timer.instructionStep {
            Text("Step \(step + 1)")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
          }
        }
        Spacer(minLength: 8)
        TimelineView(.periodic(from: .now, by: 1)) { context in
          Group {
            if timer.hasEnded(at: context.date) {
              Label("Done", systemImage: "bell.fill")
                .labelStyle(.titleAndIcon)
                .foregroundStyle(.red)
            } else {
              TimerTime(timer: timer)
                .foregroundStyle(timer.isPaused ? Color.secondary : Color.primary)
            }
          }
          .font(.title2.weight(.semibold).monospacedDigit())
          .lineLimit(1)
          .fixedSize()
        }
        Image(systemName: "play.fill")
          .font(.subheadline.weight(.bold))
          .foregroundStyle(Color.accentForeground)
          .frame(width: 36, height: 36)
          .background(.tint, in: .circle)
          .accessibilityHidden(true)
      }
      .padding(10)
      .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 24))
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 16)
    .accessibilityHint("Opens the step in cooking mode")
  }
}
