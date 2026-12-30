import SQLiteData
import SwiftUI

/// A technique: its principle, what to watch for, what to do and what to avoid.
struct TechniqueDetailScreen: View {
  @Fetch private var details: TechniqueDetails?
  @FetchAll private var recipes: [Recipe]
  @Environment(\.dismiss) private var dismiss
  @State private var deleted: [Technique] = []
  @State private var showsLinks = false
  @State private var shownSource: TechniqueSource?

  init(techniqueId: Technique.ID) {
    _details = Fetch(wrappedValue: nil, TechniqueDetails.Request(id: techniqueId))
    _recipes = FetchAll(
      Recipe.where {
        $0.id.in(RecipeTechnique.where { $0.techniqueId.eq(techniqueId) }.select(\.recipeId))
      }
      .order { ($0.name, $0.id) }, animation: .default)
  }

  var body: some View {
    Group {
      if let details {
        ScrollView { content(details) }
          .background(Color.screenBackground)
          .toolbar {
            ToolbarItem(placement: .primaryAction) {
              Menu("More", systemImage: "ellipsis") {
                Button("Edit", systemImage: "pencil") {
                  AppRouter.shared.destination = .technique(details)
                }
                Button("Link recipes", systemImage: "link") { showsLinks = true }
                Section {
                  Button("Delete", systemImage: "trash", role: .destructive) {
                    deleted = [details.technique]
                  }
                }
              }
            }
          }
          .sheet(isPresented: $showsLinks) { LinkRecipesSheet(techniqueId: details.id) }
          .sheet(item: $shownSource) { TechniqueSourceSheet(source: $0) }
          .deletesTechniques($deleted) { dismiss() }
      } else if !$details.isLoading {
        ContentUnavailableView(
          "Technique not found", systemImage: "lightbulb",
          description: Text("It may have been deleted on another device."))
      }
    }
    .navigationBarTitleDisplayMode(.inline)
    .toolbarVisibility(.hidden, for: .tabBar)
  }

  private func content(_ details: TechniqueDetails) -> some View {
    let technique = details.technique
    let sources = sources(details)
    return VStack(alignment: .leading, spacing: 26) {
      VStack(alignment: .leading, spacing: 8) {
        Text(technique.name)
          .font(.largeTitle.bold())
          .accessibilityAddTraits(.isHeader)
        if let summary = technique.summary {
          TechniqueText(summary).font(.title3).foregroundStyle(.secondary)
        }
      }

      TechniqueContent(
        steps: details.items(.step).map(\.text), mistakes: details.items(.mistake).map(\.text),
        parameters: details.items(.parameter).map { .init(name: $0.label ?? "", value: $0.text) })

      if let tools = technique.tools?.commaSeparated, !tools.isEmpty {
        DetailSection("Tools") { TagList(tags: tools) }
      }
      if !recipes.isEmpty {
        DetailSection("Recipes") {
          ForEach(recipes) { recipe in
            NavigationLink(value: AppRouter.Route.recipe(recipe.id)) { RecipeRow(recipe: recipe) }
              .buttonStyle(.plain)
          }
        }
      }
      if !sources.isEmpty {
        DetailSection("Sources") {
          VStack(alignment: .leading, spacing: 12) {
            ForEach(sources, id: \.source.id) { source, hasOwnSteps in
              if source.id != sources.first?.source.id { Divider() }
              TechniqueSourceRow(
                source: source, onShowSteps: hasOwnSteps ? { shownSource = source } : nil)
            }
          }
          .detailCard()
        }
      }
      let tags =
        (technique.appliesTo?.commaSeparated ?? []) + (technique.keywords?.commaSeparated ?? [])
      if !tags.isEmpty {
        DetailSection("Tags") { TagList(tags: tags) }
      }
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 24)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Those with something to show: a photo can have neither a link nor an author. The steps on this
  /// page are the first source's until they're edited, so only other ones are worth showing.
  private func sources(_ details: TechniqueDetails)
    -> [(source: TechniqueSource, hasOwnSteps: Bool)]
  {
    let steps = details.items(.step).map(\.text)
    return details.sources.compactMap { source in
      let hasOwnSteps = SchemaTechnique(json: source.content).map { $0.steps != steps } ?? false
      guard source.author != nil || source.websiteURL != nil || hasOwnSteps else { return nil }
      return (source, hasOwnSteps)
    }
  }
}

private struct RecipeRow: View {
  let recipe: Recipe
  @FetchOne private var thumbnail: Data?

  init(recipe: Recipe) {
    self.recipe = recipe
    _thumbnail = .thumbnail(of: recipe.id)
  }

  var body: some View {
    HStack(spacing: 14) {
      RecipeArtwork(photo: thumbnail, recipe: recipe)
        .frame(width: 48, height: 48)
        .clipShape(.rect(cornerRadius: 14))
      Text(recipe.name).font(.headline).multilineTextAlignment(.leading)
      Spacer(minLength: 0)
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.bold))
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
    }
    .padding(12)
    .background(Color.cardBackground, in: .rect(cornerRadius: 22))
    .contentShape(.rect(cornerRadius: 22))
  }
}

/// What a technique says, merged from its sources or as one of them put it.
private struct TechniqueContent: View {
  let steps: [String]
  let mistakes: [String]
  let parameters: [SchemaTechnique.Parameter]

  var body: some View {
    if !parameters.isEmpty {
      DetailSection("Key points") {
        VStack(alignment: .leading, spacing: 12) {
          ForEach(Array(parameters.enumerated()), id: \.offset) { index, parameter in
            if index > 0 { Divider() }
            VStack(alignment: .leading, spacing: 2) {
              if !parameter.name.isEmpty {
                Text(parameter.name).font(.subheadline).foregroundStyle(.secondary)
              }
              TechniqueText(parameter.value).fontWeight(.semibold)
            }
            .accessibilityElement(children: .combine)
          }
        }
        .detailCard()
      }
    }
    if !steps.isEmpty {
      DetailSection("Steps") {
        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
          HStack(alignment: .firstTextBaseline, spacing: 12) {
            StepNumber(index + 1)
            TechniqueText(step)
          }
          .detailCard()
        }
      }
    }
    if !mistakes.isEmpty {
      DetailSection("Avoid") {
        VStack(alignment: .leading, spacing: 12) {
          ForEach(Array(mistakes.enumerated()), id: \.offset) { _, mistake in
            Label {
              TechniqueText(mistake)
            } icon: {
              Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
            }
          }
        }
        .detailCard()
      }
    }
  }
}

/// With its amounts colored and its temperatures as chosen in the settings, like a recipe's steps.
private struct TechniqueText: View {
  let text: String
  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault

  init(_ text: String) { self.text = text }

  var body: some View {
    StepText(text: text.showingBothTemperatures(fahrenheitFirst: fahrenheitFirst))
  }
}

private struct TechniqueSourceRow: View {
  let source: TechniqueSource
  let onShowSteps: (() -> Void)?

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let author = source.author { Label(author, systemImage: "person") }
      if let url = source.websiteURL { SourceLink(url: url) }
      if let onShowSteps {
        Button("See its own steps", systemImage: "list.number", action: onShowSteps)
          .multilineTextAlignment(.leading)
      }
    }
  }
}

/// A technique as one of its sources teaches it.
private struct TechniqueSourceSheet: View {
  let source: TechniqueSource
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        if let content = SchemaTechnique(json: source.content) {
          VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 8) {
              Text(content.name ?? "").font(.title.bold()).accessibilityAddTraits(.isHeader)
              if let summary = content.description {
                TechniqueText(summary).foregroundStyle(.secondary)
              }
            }
            TechniqueContent(
              steps: content.steps, mistakes: content.mistakes, parameters: content.parameters)
          }
          .padding(.horizontal, 16)
          .padding(.bottom, 24)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
      .background(Color.screenBackground)
      .navigationTitle(source.author ?? source.websiteURL?.host() ?? "")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    NavigationStack {
      TechniqueDetailScreen(techniqueId: TechniqueDetails(SampleTechniques.mushrooms).id)
    }
  }
#endif
