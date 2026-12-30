import SQLiteData
import SwiftUI

/// Writes a new technique, or edits a saved one.
struct TechniqueFormScreen: View {
  /// What was there when editing started.
  private let original: TechniqueDetails
  @State private var details: TechniqueDetails

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var isSaving = false
  @State private var errorMessage: String?
  @FocusState private var keyboardFocused: Bool

  init(details: TechniqueDetails) {
    original = details
    _details = State(initialValue: details)
  }

  private var canSave: Bool { !isSaving && details.technique.name.trimmedOrNil != nil }

  var body: some View {
    NavigationStack {
      form
        .navigationTitle(original.isNew ? "New technique" : "Edit")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) {
            Button(role: .close) { dismiss() }
          }
          ToolbarItem(placement: .primaryAction) {
            Button(original.isNew ? "Add" : "Update", action: save)
              .buttonStyle(.glassProminent)
              .foregroundStyle(canSave ? Color.accentForeground : .secondary)
              .disabled(!canSave)
          }
          ToolbarItemGroup(placement: .keyboard) {
            Spacer()
            Button("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down") {
              keyboardFocused = false
            }
            .labelStyle(.iconOnly)
          }
        }
        .errorAlert("The technique could not be saved", message: $errorMessage)
    }
    .interactiveDismissDisabled()
  }

  private var form: some View {
    Form {
      Section {
        field("Name", $details.technique.name)
          .font(.headline)
        field("Why it works", Binding($details.technique.summary))
      }
      // In the order of the technique's page.
      itemsSection("Key points", .parameter, add: "Add Key Point") { $item in
        VStack(alignment: .leading, spacing: 6) {
          field("Temperature", Binding($item.label))
            .font(.subheadline)
            .foregroundStyle(.secondary)
          field("50 °C", $item.text)
        }
      }
      itemsSection("Steps", .step, add: "Add Step") { $item in
        field("What to do", $item.text)
      }
      itemsSection("Avoid", .mistake, add: "Add Mistake") { $item in
        field("What not to do", $item.text)
      }
      Section("Tools") {
        field("Frying pan, spatula", Binding($details.technique.tools))
      }
      Section {
        field("Salmon, trout", Binding($details.technique.appliesTo))
      } header: {
        Text("Works for")
      } footer: {
        Text("Separate them with commas. The technique is suggested for recipes that use them.")
      }
      Section("Keywords") {
        field("Searing, fish", Binding($details.technique.keywords))
      }
      sourcesSection
    }
    .environment(\.editMode, .constant(.active))
    .scrollDismissesKeyboard(.immediately)
  }

  private func field(_ prompt: LocalizedStringKey, _ text: Binding<String>) -> some View {
    TextField(prompt, text: text, axis: .vertical)
      .focused($keyboardFocused)
  }

  private func itemsSection(
    _ title: LocalizedStringKey, _ kind: TechniqueItem.Kind, add: LocalizedStringKey,
    @ViewBuilder row: @escaping (Binding<TechniqueItem>) -> some View
  ) -> some View {
    Section(title) {
      ForEach($details[kind], content: row)
        .onDelete { details[kind].remove(atOffsets: $0) }
        .onMove { details[kind].move(fromOffsets: $0, toOffset: $1) }
      Button(add) {
        details[kind].append(
          TechniqueItem(id: UUID(), techniqueId: details.id, kind: kind.rawValue))
      }
    }
  }

  private var sourcesSection: some View {
    Section("Sources") {
      ForEach($details.sources) { $source in
        VStack(alignment: .leading, spacing: 6) {
          field("Author", Binding($source.author))
          TextField("Website", text: Binding($source.url))
            .focused($keyboardFocused)
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .foregroundStyle(.tint)
        }
      }
      .onDelete { details.sources.remove(atOffsets: $0) }
      Button("Add Source") {
        details.sources.append(TechniqueSource(id: UUID(), techniqueId: details.id))
      }
    }
  }

  private func save() {
    isSaving = true
    Task {
      do {
        try await database.write { [details, original] in
          try details.saveEdits(from: original, in: $0)
        }
        dismiss()
      } catch {
        errorMessage = error.localizedDescription
      }
      isSaving = false
    }
  }
}

#if DEBUG
  #Preview("New", traits: .sampleData) {
    TechniqueFormScreen(details: .empty)
  }

  #Preview("Existing", traits: .sampleData) {
    TechniqueFormScreen(details: TechniqueDetails(SampleTechniques.mushrooms))
  }
#endif
