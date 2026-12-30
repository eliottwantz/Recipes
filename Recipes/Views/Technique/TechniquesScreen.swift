import SQLiteData
import SwiftUI

/// All the techniques, apart from the recipes, with their own search.
struct TechniquesScreen: View {
  @Dependency(\.defaultDatabase) private var database
  @FetchAll(Technique.order { ($0.name.collate(.nocase), $0.id) }, animation: .default)
  private var techniques
  @FetchAll(Technique.where { _ in false }) private var matches
  @State private var searchText = ""
  @State private var isSelecting = false
  @State private var selection = Set<Technique.ID>()
  @State private var deleted: [Technique] = []
  @State private var errorMessage: String?

  private var query: String { searchText.trimmingCharacters(in: .whitespaces) }
  private var visible: [Technique] { query.isEmpty ? techniques : matches }

  var body: some View {
    @Bindable var appRouter = AppRouter.shared

    NavigationStack(path: $appRouter.techniquePath) {
      ScrollView {
        LazyVStack(spacing: 12) {
          ForEach(visible) { technique in
            if isSelecting {
              let isSelected = selection.contains(technique.id)
              Button {
                selection.formSymmetricDifference([technique.id])
              } label: {
                TechniqueCard(technique: technique, isSelected: isSelected)
              }
              .buttonStyle(.plain)
              .accessibilityAddTraits(isSelected ? .isSelected : [])
            } else {
              NavigationLink(value: AppRouter.Route.technique(technique.id)) {
                TechniqueCard(technique: technique)
              }
              .buttonStyle(.plain)
              .contextMenu {
                Button("Edit", systemImage: "pencil") { edit(technique) }
                Button("Delete", systemImage: "trash", role: .destructive) {
                  deleted = [technique]
                }
              }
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
      .toolbar { toolbar }
      .deletesTechniques($deleted) { withAnimation { isSelecting = false } }
      .errorAlert("Something went wrong", message: $errorMessage)
    }
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    if isSelecting {
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Delete", systemImage: "trash", role: .destructive) {
          deleted = techniques.filter { selection.contains($0.id) }
        }
        .disabled(selection.isEmpty)
        Button("Done", systemImage: "checkmark") {
          withAnimation { isSelecting = false }
        }
        .buttonStyle(.glassProminent)
        .foregroundStyle(Color.accentForeground)
      }
    } else {
      ToolbarItem(placement: .primaryAction) {
        Button("Write a technique", systemImage: "plus", action: write)
      }
      ToolbarSpacer(.fixed, placement: .primaryAction)
      ToolbarItem(placement: .primaryAction) {
        Menu("More", systemImage: "ellipsis") {
          Button("Select techniques", systemImage: "checkmark.circle") {
            selection.removeAll()
            withAnimation { isSelecting = true }
          }
          .disabled(techniques.isEmpty)
        }
      }
    }
  }

  private func write() { AppRouter.shared.destination = .technique(.empty) }

  private func edit(_ technique: Technique) {
    Task {
      do {
        let details = try await database.read {
          try TechniqueDetails.Request(id: technique.id).fetch($0)
        }
        if let details { AppRouter.shared.destination = .technique(details) }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }

  @ViewBuilder private var emptyState: some View {
    if techniques.isEmpty, !$techniques.isLoading {
      ContentUnavailableView {
        Label("No techniques yet", systemImage: "lightbulb")
      } description: {
        Text("Send Muse a video that shows how to do something well, such as crisping salmon skin. It ends up here, apart from your recipes.")
      } actions: {
        Button("Write a technique", systemImage: "square.and.pencil", action: write)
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
  /// `nil` when they aren't being selected.
  var isSelected: Bool?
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
      Group {
        if let isSelected {
          Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
        } else {
          Image(systemName: "chevron.right")
            .font(.footnote.weight(.bold))
            .foregroundStyle(.tertiary)
        }
      }
      .accessibilityHidden(true)
    }
    .padding(12)
    .background(Color.cardBackground, in: .rect(cornerRadius: 22))
    .overlay {
      if isSelected == true {
        RoundedRectangle(cornerRadius: 22).strokeBorder(.tint, lineWidth: 3)
      }
    }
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
  /// Asks before deleting them, and calls `onDelete` once confirmed.
  func deletesTechniques(_ techniques: Binding<[Technique]>, onDelete: @escaping () -> Void)
    -> some View
  {
    modifier(TechniqueDeletion(techniques: techniques, onDelete: onDelete))
  }
}

private struct TechniqueDeletion: ViewModifier {
  @Binding var techniques: [Technique]
  let onDelete: () -> Void

  @Dependency(\.defaultDatabase) private var database
  @State private var errorMessage: String?

  func body(content: Content) -> some View {
    content
      .confirmationDialog(
        title, isPresented: Binding { !techniques.isEmpty } set: { if !$0 { techniques = [] } },
        titleVisibility: .visible, presenting: techniques
      ) { techniques in
        Button("Delete", role: .destructive) { delete(techniques.map(\.id)) }
      } message: { techniques in
        if techniques.count == 1 {
          Text("This can't be undone, and removes it from all your devices.")
        } else {
          Text("This can't be undone, and removes them from all your devices.")
        }
      }
      .errorAlert("Something went wrong", message: $errorMessage)
  }

  private var title: Text {
    if techniques.count == 1, let technique = techniques.first {
      Text("Delete \(technique.name)?")
    } else {
      Text("Delete \(techniques.count) techniques?")
    }
  }

  private func delete(_ ids: [Technique.ID]) {
    Task {
      do {
        onDelete()
        try await database.write { try Technique.where { $0.id.in(ids) }.delete().execute($0) }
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
