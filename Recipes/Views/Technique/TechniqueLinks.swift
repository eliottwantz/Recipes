import SQLiteData
import SwiftUI

/// On a recipe's page: the techniques linked to it, and those for its ingredients.
struct RecipeTechniquesSection: View {
  let recipeId: Recipe.ID
  @Fetch private var techniques: RecipeTechniques
  @FetchOne(Technique.count()) private var techniqueCount = 0
  @State private var showsLinks = false

  init(recipeId: Recipe.ID) {
    self.recipeId = recipeId
    _techniques = Fetch(
      wrappedValue: RecipeTechniques(), RecipeTechniques.Request(recipeId: recipeId),
      animation: .default)
  }

  var body: some View {
    if techniqueCount > 0 {
      DetailSection("Techniques") {
        if techniques.entries.isEmpty {
          Text("Link the techniques that help with this recipe.")
            .foregroundStyle(.secondary)
            .detailCard()
        }
        ForEach(techniques.entries) { entry in
          NavigationLink(value: AppRouter.Route.technique(entry.technique.id)) {
            TechniqueCard(
              technique: entry.technique,
              caption: entry.isLinked ? nil : entry.tag.map { Text("Suggested for: \($0)") })
          }
          .buttonStyle(.plain)
        }
      } actions: {
        Button("Link techniques", systemImage: "link") { showsLinks = true }
          .labelStyle(.iconOnly)
      }
      .sheet(isPresented: $showsLinks) { LinkTechniquesSheet(recipeId: recipeId) }
    }
  }
}

/// Next to an ingredient, opens the technique for it.
struct TechniqueButton: View {
  let technique: Technique

  var body: some View {
    NavigationLink(value: AppRouter.Route.technique(technique.id)) {
      Image(systemName: "lightbulb")
        .foregroundStyle(.tint)
        // Larger ones would squeeze the ingredient.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(width: 36, height: 44)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Technique: \(technique.name)")
  }
}

/// Chooses the techniques of a recipe.
struct LinkTechniquesSheet: View {
  let recipeId: Recipe.ID
  @FetchAll(Technique.order { ($0.name.collate(.nocase), $0.id) }) private var techniques
  @FetchAll private var linked: [RecipeTechnique]

  init(recipeId: Recipe.ID) {
    self.recipeId = recipeId
    _linked = FetchAll(RecipeTechnique.where { $0.recipeId.eq(recipeId) })
  }

  var body: some View {
    LinkList(
      title: "Link techniques", items: techniques, name: \.name,
      linkedIDs: Set(linked.map(\.techniqueId))
    ) { [recipeId] db, id, isLinked in
      try RecipeTechnique.set(isLinked, recipeId, id, in: db)
    }
  }
}

/// Chooses the recipes of a technique.
struct LinkRecipesSheet: View {
  let techniqueId: Technique.ID
  @FetchAll(Recipe.order { ($0.name.collate(.nocase), $0.id) }) private var recipes
  @FetchAll private var linked: [RecipeTechnique]

  init(techniqueId: Technique.ID) {
    self.techniqueId = techniqueId
    _linked = FetchAll(RecipeTechnique.where { $0.techniqueId.eq(techniqueId) })
  }

  var body: some View {
    LinkList(
      title: "Link recipes", items: recipes, name: \.name, linkedIDs: Set(linked.map(\.recipeId))
    ) { [techniqueId] db, id, isLinked in
      try RecipeTechnique.set(isLinked, id, techniqueId, in: db)
    }
  }
}

extension RecipeTechnique {
  fileprivate static func set(
    _ isLinked: Bool, _ recipeId: Recipe.ID, _ techniqueId: Technique.ID, in db: Database
  ) throws {
    if isLinked {
      try link(recipeId, techniqueId, in: db)
    } else {
      try unlink(recipeId, techniqueId, in: db)
    }
  }
}

/// A searchable list where tapping links or unlinks right away.
private struct LinkList<Item: Identifiable>: View where Item.ID == UUID {
  let title: LocalizedStringKey
  let items: [Item]
  let name: KeyPath<Item, String>
  let linkedIDs: Set<UUID>
  let onChange: @Sendable (Database, UUID, Bool) throws -> Void

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var searchText = ""
  @State private var errorMessage: String?

  private var visible: [Item] {
    let query = searchText.trimmingCharacters(in: .whitespaces)
    return query.isEmpty
      ? items : items.filter { $0[keyPath: name].localizedStandardContains(query) }
  }

  var body: some View {
    NavigationStack {
      List(visible) { item in
        let isLinked = linkedIDs.contains(item.id)
        Button {
          change(item.id, to: !isLinked)
        } label: {
          HStack {
            Text(item[keyPath: name]).foregroundStyle(Color.primary)
            Spacer()
            if isLinked {
              Image(systemName: "checkmark").fontWeight(.semibold).accessibilityHidden(true)
            }
          }
          .contentShape(.rect)
        }
        .accessibilityAddTraits(isLinked ? .isSelected : [])
      }
      .overlay {
        if visible.isEmpty { ContentUnavailableView.search(text: searchText) }
      }
      .searchable(text: $searchText)
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
      .errorAlert("Something went wrong", message: $errorMessage)
    }
  }

  private func change(_ id: UUID, to isLinked: Bool) {
    Task { [onChange] in
      do {
        try await database.write { try onChange($0, id, isLinked) }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}
