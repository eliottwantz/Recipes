import SQLiteData
import SwiftUI
import TipKit

/// All the recipes, as a grid of photos that can be searched, filtered, sorted and selected.
struct LibraryScreen: View {
  @Dependency(\.defaultDatabase) private var database
  /// Follows the database by itself, so nothing has to reload it.
  @FetchAll(Recipe.all, animation: .default) private var recipes
  /// The recipes whose name, ingredients, category, cuisine or keywords match the search.
  @FetchAll(Recipe.where { _ in false }) private var matches
  @State private var searchText = ""

  @AppStorage("librarySort") private var sort = LibrarySort.name
  @AppStorage("librarySortAscending") private var isAscending = true
  @State private var filter = LibraryFilter.all

  @State private var isSelecting = false
  /// Whether the recipes are being selected to cook them together.
  @State private var isChoosingMeal = false
  @State private var selection = Set<Recipe.ID>()
  @State private var recipesToDelete: [Recipe.ID] = []
  @State private var tips = TipGroup(.firstAvailable) {
    CookWithTip()
    CookTogetherTip()
  }
  @State private var errorMessage: String?
  @Environment(\.dynamicTypeSize) private var typeSize

  private let timerManager = TimerManager.shared

  private var query: String { searchText.trimmingCharacters(in: .whitespaces) }

  private var visibleRecipes: [Recipe] {
    let found = query.isEmpty ? recipes : matches
    let filtered = found.filter(filter.includes)
    let sorted: [Recipe] =
      switch sort {
      case .name: filtered.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
      case .createdAt: filtered.sorted { $0.createdAt < $1.createdAt }
      }
    return isAscending ? sorted : sorted.reversed()
  }

  var body: some View {
    @Bindable var appRouter = AppRouter.shared

    NavigationStack(path: $appRouter.path) {
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          if !timerManager.timers.isEmpty, !isSelecting, query.isEmpty {
            CookingNowSection(timers: timerManager.timers)
          }
          if let plan = MealPlanner.shared.plan, !isSelecting, query.isEmpty {
            MealCard(plan: plan)
          }
          if !isSelecting, query.isEmpty { tip }
          if recipes.count > 3 {
            FilterChips(recipes: recipes, filter: $filter)
          }
          grid
        }
        .padding(.bottom, 24)
      }
      .background(Color.screenBackground)
      .overlay { emptyState }
      .navigationTitle(isSelecting && isChoosingMeal ? "Choose dishes" : "Recipes")
      .toolbarTitleDisplayMode(.inlineLarge)
      .searchable(
        text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
        prompt: "Recipes, ingredients, cuisines"
      )
      .task(id: query) {
        guard !query.isEmpty else { return }
        do {
          try await $matches.load(Recipe.matching(query), animation: .default)
        } catch is CancellationError {
          // A newer search replaced this one.
        } catch {
          errorMessage = error.localizedDescription
        }
      }
      .navigationDestination(for: AppRouter.Route.self) { route in
        switch route {
        case .recipe(let id): RecipeDetailScreen(recipeId: id)
        case .meal: MealPlanScreen()
        }
      }
      .toolbar { toolbar }
      .addFromLink(isPresented: $appRouter.showsLinkPrompt)
      .onChange(of: recipes.count, initial: true) { CookWithTip.recipeCount = recipes.count }
      .onChange(of: appRouter.tab) { _, tab in
        if tab == .cookWith { CookWithTip().invalidate(reason: .actionPerformed) }
      }
      .confirmationDialog(
        deletionTitle, isPresented: isConfirmingDeletion, titleVisibility: .visible
      ) {
        Button("Delete", role: .destructive) { delete(recipesToDelete) }
      } message: {
        Text("This can't be undone, and removes them from all your devices.")
      }
      .errorAlert("Something went wrong", message: $errorMessage)
      .onChange(of: $recipes.loadError?.localizedDescription, initial: true) { _, message in
        if let message { errorMessage = message }
      }
    }
  }

  // MARK: - Tips

  @ViewBuilder private var tip: some View {
    if let tip = tips.currentTip as? CookWithTip {
      TipView(tip) { _ in AppRouter.shared.tab = .cookWith }
        .padding(.horizontal, 16)
    } else if let tip = tips.currentTip as? CookTogetherTip, recipes.count >= 2 {
      TipView(tip) { _ in startSelecting(forMeal: true) }
        .padding(.horizontal, 16)
    }
  }

  // MARK: - Grid

  private var grid: some View {
    // One card per row at accessibility sizes, so names and facts aren't cut short.
    let width: CGFloat = typeSize.isAccessibilitySize ? 300 : 158
    return LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 12)], spacing: 12) {
      ForEach(visibleRecipes) { recipe in
        if isSelecting {
          Button {
            selection.formSymmetricDifference([recipe.id])
          } label: {
            RecipeCard(recipe: recipe, isSelected: selection.contains(recipe.id))
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(selection.contains(recipe.id) ? .isSelected : [])
        } else {
          NavigationLink(value: AppRouter.Route.recipe(recipe.id)) {
            RecipeCard(recipe: recipe)
          }
          .buttonStyle(.plain)
          .contextMenu {
            Button("Edit", systemImage: "pencil") { edit(recipe) }
            Button("Delete", systemImage: "trash", role: .destructive) {
              recipesToDelete = [recipe.id]
            }
          }
        }
      }
    }
    .padding(.horizontal, 16)
    .animation(.smooth, value: visibleRecipes)
  }

  @ViewBuilder private var emptyState: some View {
    if recipes.isEmpty, $recipes.loadError == nil, !$recipes.isLoading {
      ContentUnavailableView {
        Label("No recipes yet", systemImage: "book.pages")
      } description: {
        Text("Share a recipe page from Safari, paste a link, or write your own.")
      } actions: {
        Button("Add from a link", systemImage: "link") {
          AppRouter.shared.showsLinkPrompt = true
        }
          .buttonStyle(.glassProminent)
          .foregroundStyle(Color.accentForeground)
        Button("Write a recipe", systemImage: "square.and.pencil") {
          AppRouter.shared.destination = .addRecipe(.empty)
        }
        Button("Play the tutorial", systemImage: "graduationcap") {
          AppRouter.shared.playTutorial()
        }
      }
    } else if !query.isEmpty, visibleRecipes.isEmpty {
      ContentUnavailableView.search(text: query)
    } else if !recipes.isEmpty, visibleRecipes.isEmpty {
      ContentUnavailableView {
        Label("No matching recipes", systemImage: "line.3.horizontal.decrease")
      } actions: {
        Button("Show all recipes") { withAnimation { filter = .all } }
      }
    }
  }

  // MARK: - Toolbar

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    if isSelecting, isChoosingMeal {
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Cancel", systemImage: "xmark") {
          withAnimation { isSelecting = false }
        }
        Button("Cook several dishes", systemImage: "checkmark", action: cookTogether)
          .buttonStyle(.glassProminent)
          .foregroundStyle(Color.accentForeground)
          .disabled(selection.count < 2)
      }
    } else if isSelecting {
      ToolbarItemGroup(placement: .primaryAction) {
        Button("Delete", systemImage: "trash", role: .destructive) {
          recipesToDelete = Array(selection)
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
        Menu("Add a recipe", systemImage: "plus") {
          Button("Add from a link", systemImage: "link") {
          AppRouter.shared.showsLinkPrompt = true
        }
          Button("Write a recipe", systemImage: "square.and.pencil") {
            AppRouter.shared.destination = .addRecipe(.empty)
          }
        }
      }
      ToolbarSpacer(.fixed, placement: .primaryAction)
      ToolbarItem(placement: .primaryAction) {
        Menu("More", systemImage: "ellipsis") {
          Section("Sort by") {
            sortButton("Name", sort: .name)
            sortButton("Date added", sort: .createdAt)
          }
          Section {
            Button("Cook several dishes", systemImage: "fork.knife") { startSelecting(forMeal: true) }
              .disabled(recipes.count < 2)
            Button("Select recipes", systemImage: "checkmark.circle") {
              startSelecting(forMeal: false)
            }
            .disabled(recipes.isEmpty)
            Button("Settings", systemImage: "gear") {
              AppRouter.shared.destination = .settings
            }
          }
        }
      }
    }
  }

  /// Choosing the current order again reverses it.
  private func sortButton(_ title: LocalizedStringKey, sort: LibrarySort) -> some View {
    Button {
      if self.sort == sort { isAscending.toggle() } else { isAscending = sort == .name }
      self.sort = sort
    } label: {
      if self.sort == sort {
        Label(title, systemImage: isAscending ? "chevron.up" : "chevron.down")
      } else {
        Text(title)
      }
    }
  }

  // MARK: - Actions

  private func startSelecting(forMeal: Bool) {
    selection.removeAll()
    isChoosingMeal = forMeal
    if forMeal { CookTogetherTip().invalidate(reason: .actionPerformed) }
    withAnimation { isSelecting = true }
  }

  /// Plans the selected recipes to be ready as soon as they can all be.
  private func cookTogether() {
    let ids = recipes.map(\.id).filter(selection.contains)
    Task {
      do {
        let details = try await database.read { db in
          try ids.compactMap { try RecipeDetails.Request(id: $0).fetch(db) }
        }
        MealPlanner.shared.start(
          ids, readyAt: MealPlan.readyDate(adding: MealPlan.minutes(for: details)))
        withAnimation { isSelecting = false }
        AppRouter.shared.openMeal()
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }

  private var deletionTitle: Text {
    Text("Delete \(recipesToDelete.count) recipes?")
  }

  private var isConfirmingDeletion: Binding<Bool> {
    Binding { !recipesToDelete.isEmpty } set: { if !$0 { recipesToDelete = [] } }
  }

  private func delete(_ ids: [Recipe.ID]) {
    Task {
      do {
        try await database.write { try Recipe.delete(ids, in: $0) }
        selection.subtract(ids)
        if isSelecting { withAnimation { isSelecting = false } }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }

  private func edit(_ recipe: Recipe) {
    Task {
      do {
        let details = try await database.read { try RecipeDetails.Request(id: recipe.id).fetch($0) }
        if let details { AppRouter.shared.destination = .editRecipe(details) }
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

enum LibrarySort: String {
  case name, createdAt
}

enum LibraryFilter: Hashable {
  case all
  case quick
  /// A category or cuisine.
  case tag(String)

  func includes(_ recipe: Recipe) -> Bool {
    switch self {
    case .all: true
    case .quick: (1...30).contains(recipe.totalTimeMinutes)
    case .tag(let tag): Self.tags(of: recipe).contains(tag)
    }
  }

  /// The recipe's categories and cuisine, which schema.org separates with commas.
  static func tags(of recipe: Recipe) -> [String] {
    [recipe.category, recipe.cuisine].compactMap(\.self)
      .flatMap { $0.split(separator: ",") }
      .map { $0.trimmingCharacters(in: .whitespaces).capitalized }
      .filter { !$0.isEmpty }
  }
}

extension Recipe {
  static func delete(_ ids: [Recipe.ID], in db: Database) throws {
    try Recipe.where { $0.id.in(ids) }.delete().execute(db)
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    LibraryScreen()
  }
#endif
