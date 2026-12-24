import SQLiteData
import SwiftUI
import TipKit

/// Opens the comparison, for recipes the user has changed.
struct OriginalLink: View {
  let recipeDetails: RecipeDetails
  @FetchOne private var original: RecipeOriginal?
  @State private var showsComparison = false

  init(recipeDetails: RecipeDetails) {
    self.recipeDetails = recipeDetails
    _original = FetchOne(RecipeOriginal.request(for: recipeDetails.id))
  }

  var body: some View {
    if let version = original?.version {
      TipView(CompareTip(), arrowEdge: .bottom)
      Button {
        CompareTip().invalidate(reason: .actionPerformed)
        showsComparison = true
      } label: {
        HStack {
          Label("Your version", systemImage: "pencil.and.list.clipboard")
            .fontWeight(.semibold)
          Spacer()
          Text("Compare")
            .foregroundStyle(.tint)
        }
        .detailCard()
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityHint("Compares it with the original recipe")
      .sheet(isPresented: $showsComparison) {
        CompareScreen(recipeDetails: recipeDetails, original: version)
      }
    }
  }
}

/// The user's version of a recipe against the original.
private struct CompareScreen: View {
  private enum Shown: Hashable {
    case changes, original, mine
  }

  let recipeDetails: RecipeDetails
  let original: RecipeVersion

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var shown = Shown.changes
  @State private var confirmsRestoring = false
  @State private var confirmsForgetting = false
  @State private var errorMessage: String?

  private var mine: RecipeVersion { RecipeVersion(recipeDetails) }

  var body: some View {
    NavigationStack {
      List {
        Section {
          Picker("Show", selection: $shown.animation(.snappy)) {
            Text("Changes").tag(Shown.changes)
            Text("Original").tag(Shown.original)
            Text("Mine").tag(Shown.mine)
          }
          .pickerStyle(.segmented)
          .listRowInsets(EdgeInsets())
          .listRowBackground(Color.clear)
        }
        section("Recipe", \.summaryLines)
        section("Ingredients", \.ingredients)
        section("Steps", \.stepLines)
        Section {
          Button("Restore Original", role: .destructive) { confirmsRestoring = true }
            .confirmationDialog(
              "Replace your version with the original?", isPresented: $confirmsRestoring,
              titleVisibility: .visible
            ) {
              Button("Restore Original", role: .destructive, action: restore)
            } message: {
              Text("Your changes are lost. Notes, photos and the journal stay.")
            }
          Button("Forget Original") { confirmsForgetting = true }
            .confirmationDialog(
              "Forget the original?", isPresented: $confirmsForgetting, titleVisibility: .visible
            ) {
              Button("Forget Original", role: .destructive, action: forget)
            } message: {
              Text("Your version stays, and becomes the one later changes are compared with.")
            }
        }
      }
      .navigationTitle("Your Version")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
      .errorAlert("Something went wrong", message: $errorMessage)
    }
  }

  @ViewBuilder
  private func section(_ title: LocalizedStringKey, _ lines: KeyPath<RecipeVersion, [String]>)
    -> some View
  {
    let compared = DiffLine.compare(original[keyPath: lines], mine[keyPath: lines])
      .filter { shown != .original || $0.change != .added }
      .filter { shown != .mine || $0.change != .removed }
    // Unchanged lines would hide the few that did change.
    let visible = shown == .changes ? compared.filter { $0.change != .same } : compared
    if !visible.isEmpty {
      Section(title) {
        ForEach(visible) { DiffRow(line: $0, marksChange: shown == .changes) }
      }
    }
  }

  private func restore() {
    let restored = recipeDetails.restoring(original)
    write { db in
      try restored.save(in: db)
      try RecipeOriginal.forget(for: restored.id, in: db)
    }
  }

  private func forget() {
    let id = recipeDetails.id
    write { try RecipeOriginal.forget(for: id, in: $0) }
  }

  private func write(_ change: @escaping @Sendable (Database) throws -> Void) {
    Task {
      do {
        try await database.write { try change($0) }
        dismiss()
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

private struct DiffRow: View {
  let line: DiffLine
  let marksChange: Bool

  var body: some View {
    if marksChange {
      let isAdded = line.change == .added
      Label {
        Text(line.text)
          .strikethrough(!isAdded)
          .foregroundStyle(isAdded ? .primary : .secondary)
      } icon: {
        Image(systemName: isAdded ? "plus.circle.fill" : "minus.circle.fill")
          .foregroundStyle(isAdded ? .green : .red)
          .accessibilityLabel(isAdded ? Text("Added") : Text("Removed"))
      }
    } else {
      Text(line.text)
    }
  }
}

extension RecipeVersion {
  fileprivate var summaryLines: [String] {
    var lines = [name]
    if servings > 0 { lines.append(String(localized: "Servings: \(servings)")) }
    if let yield { lines.append(String(localized: "Makes: \(yield)")) }
    if prepTimeMinutes > 0 {
      lines.append(String(localized: "Preparation: \(prepTimeMinutes.formattedAsMinutes)"))
    }
    if cookTimeMinutes > 0 {
      lines.append(String(localized: "Cooking: \(cookTimeMinutes.formattedAsMinutes)"))
    }
    return lines
  }

  fileprivate var stepLines: [String] {
    steps.map { step in step.section.map { "\($0): \(step.text)" } ?? step.text }
  }
}
