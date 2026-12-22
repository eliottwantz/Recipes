import SQLiteData
import SwiftUI

/// Every time the recipe was cooked, newest first.
struct JournalSection: View {
  let recipeId: Recipe.ID
  @FetchAll private var entries: [JournalEntry]

  init(recipeId: Recipe.ID) {
    self.recipeId = recipeId
    _entries = FetchAll(JournalEntry.newestFirst(for: recipeId))
  }

  var body: some View {
    DetailSection("Cooking Journal") {
      if entries.isEmpty {
        Button(action: add) {
          Label("Add how it went", systemImage: "square.and.pencil")
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .foregroundStyle(.tint)
            .background {
              RoundedRectangle(cornerRadius: 20)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .foregroundStyle(.secondary.opacity(0.5))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
      } else {
        VStack(alignment: .leading, spacing: 0) {
          ForEach(entries) { entry in
            if entry.id != entries.first?.id { Divider() }
            Button {
              AppRouter.shared.destination = .journal(entry)
            } label: {
              JournalRow(entry: entry)
                .padding(.vertical, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Color.cardBackground, in: .rect(cornerRadius: 20))
      }
    } actions: {
      if !entries.isEmpty {
        Button(action: add) {
          Label("Add how it went", systemImage: "plus")
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 36, height: 36)
            .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
      }
    }
  }

  private func add() {
    AppRouter.shared.destination = .journal(JournalEntry(id: UUID(), recipeId: recipeId))
  }
}

private struct JournalRow: View {
  let entry: JournalEntry

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        Text(entry.cookedAt, format: .dateTime.day().month(.wide).year())
          .font(.subheadline)
          .foregroundStyle(.secondary)
        if entry.rating > 0 { RatingStars(rating: entry.rating) }
        if !entry.trimmedNote.isEmpty {
          Text(entry.trimmedNote).multilineTextAlignment(.leading)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if !entry.thumbnailData.isEmpty {
        DataImage(entry.thumbnailData)
          .frame(width: 72, height: 72)
          .clipShape(.rect(cornerRadius: 12))
      }
    }
  }
}

/// What the user noted the last time, where it's seen before cooking again.
struct LastTimeCard: View {
  @FetchAll private var entries: [JournalEntry]

  init(recipeId: Recipe.ID) {
    _entries = FetchAll(JournalEntry.newestFirst(for: recipeId))
  }

  var body: some View {
    if let entry = entries.first(where: { !$0.trimmedNote.isEmpty }) {
      VStack(alignment: .leading, spacing: 6) {
        Label("Last time", systemImage: "quote.opening")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.tint)
        Text(entry.trimmedNote)
      }
      .detailCard()
      .accessibilityElement(children: .combine)
    }
  }
}

struct RatingStars: View {
  let rating: Int

  var body: some View {
    HStack(spacing: 2) {
      ForEach(1...5, id: \.self) { star in
        Image(systemName: star <= rating ? "star.fill" : "star")
          .foregroundStyle(star <= rating ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
      }
    }
    .font(.footnote)
    .accessibilityElement()
    .accessibilityLabel("^[\(rating) star](inflect: true)")
  }
}
