import SQLiteData
import SwiftUI

/// All the techniques, apart from the recipes, with their own search.
struct TechniquesScreen: View {
  @Dependency(\.defaultDatabase) private var database
  @FetchAll(Technique.order { ($0.name.collate(.nocase), $0.id) }, animation: .default)
  private var techniques
  @FetchAll(Technique.where { _ in false }) private var matches
  @State private var searchText = ""
  @State private var deleted: Technique?
  @State private var errorMessage: String?

  private var query: String { searchText.trimmingCharacters(in: .whitespaces) }
  private var visible: [Technique] { query.isEmpty ? techniques : matches }

  var body: some View {
    @Bindable var appRouter = AppRouter.shared

    NavigationStack(path: $appRouter.techniquePath) {
      ScrollView {
        LazyVStack(spacing: 12) {
          ForEach(visible) { technique in
            NavigationLink(value: AppRouter.Route.technique(technique.id)) {
              TechniqueCard(technique: technique)
            }
            .buttonStyle(.plain)
            .contextMenu {
              Button("Delete", systemImage: "trash", role: .destructive) { deleted = technique }
            }
          }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 24)
        .animation(.smooth, value: visible)
      }
      .background(Color.screenBackground)
      .overlay { emptyState }
      .navigationTitle("Techniques")
      .toolbarTitleDisplayMode(.inlineLarge)
      .searchable(
        text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
        prompt: "Techniques, ingredients, tools")
      .task(id: query) {
        guard !query.isEmpty else { return }
        do {
          try await $matches.load(
            Technique.matching(query).order { ($0.name.collate(.nocase), $0.id) },
            animation: .default)
        } catch is CancellationError {
          // A newer search replaced this one.
        } catch {
          errorMessage = error.localizedDescription
        }
      }
      .routeDestinations()
      .deletesTechnique($deleted)
      .errorAlert("Something went wrong", message: $errorMessage)
    }
  }

  @ViewBuilder private var emptyState: some View {
    if techniques.isEmpty, !$techniques.isLoading {
      ContentUnavailableView {
        Label("No techniques yet", systemImage: "lightbulb")
      } description: {
        Text("Send Muse a video that shows how to do something well, such as crisping salmon skin. It ends up here, apart from your recipes.")
      }
    } else if !query.isEmpty, visible.isEmpty {
      ContentUnavailableView.search(text: query)
    }
  }
}

/// A technique's artwork, name and principle.
struct TechniqueCard: View {
  let technique: Technique
  /// Instead of the principle, such as what it's suggested for.
  var caption: Text?
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    HStack(spacing: 14) {
      // Large text needs the room.
      if !typeSize.isAccessibilitySize {
        RecipeArtwork(photo: nil, recipe: technique.artworkRecipe)
          .frame(width: 58, height: 58)
          .clipShape(.rect(cornerRadius: 16))
      }
      VStack(alignment: .leading, spacing: 3) {
        Text(technique.name)
          .font(.headline)
          .lineLimit(3)
        if let caption = caption ?? technique.summary.map({ Text($0) }) {
          caption
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(2)
        }
      }
      .multilineTextAlignment(.leading)
      Spacer(minLength: 0)
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.bold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
    }
    .padding(12)
    .background(Color.cardBackground, in: .rect(cornerRadius: 22))
    .contentShape(.rect(cornerRadius: 22))
    .accessibilityElement(children: .combine)
  }
}

extension Technique {
  /// Only gives the artwork its emoji and color, which come from the names of foods.
  var artworkRecipe: Recipe {
    Recipe(id: id, name: appliesTo?.commaSeparated.first ?? name, keywords: appliesTo)
  }
}

extension View {
  /// Asks before deleting.
  func deletesTechnique(_ technique: Binding<Technique?>, onDelete: @escaping () -> Void = {})
    -> some View
  {
    modifier(TechniqueDeletion(technique: technique, onDelete: onDelete))
  }
}

private struct TechniqueDeletion: ViewModifier {
  @Binding var technique: Technique?
  let onDelete: () -> Void

  @Dependency(\.defaultDatabase) private var database
  @State private var errorMessage: String?

  func body(content: Content) -> some View {
    content
      .confirmationDialog(
        "Delete \(technique?.name ?? "")?",
        isPresented: Binding { technique != nil } set: { if !$0 { technique = nil } },
        titleVisibility: .visible, presenting: technique
      ) { technique in
        Button("Delete", role: .destructive) { delete(technique) }
      } message: { _ in
        Text("This can't be undone, and removes it from all your devices.")
      }
      .errorAlert("Something went wrong", message: $errorMessage)
  }

  private func delete(_ technique: Technique) {
    Task {
      do {
        onDelete()
        try await database.write { try Technique.find(technique.id).delete().execute($0) }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    TechniquesScreen()
  }
#endif
