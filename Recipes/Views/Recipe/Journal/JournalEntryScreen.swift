import PhotosUI
import SQLiteData
import SwiftUI

/// Writes down how cooking the recipe went, right after it or later.
struct JournalEntryScreen: View {
  @State var entry: JournalEntry

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @FetchOne private var saved: JournalEntry?
  @State private var showsPicker = false
  @State private var pickedItem: PhotosPickerItem?
  @State private var showsCamera = false
  @State private var isLoadingPhoto = false
  @State private var confirmsDeletion = false
  @State private var errorMessage: String?

  init(entry: JournalEntry) {
    _entry = State(initialValue: entry)
    _saved = FetchOne(JournalEntry.where { $0.id.eq(entry.id) })
  }

  var body: some View {
    NavigationStack {
      Form {
        Section("Rating") {
          RatingPicker(rating: $entry.rating)
        }
        Section("Notes for next time") {
          TextField("Less salt, 5 more minutes…", text: $entry.note, axis: .vertical)
            .lineLimit(3...)
        }
        Section {
          photo
          DatePicker(
            "Cooked on", selection: $entry.cookedAt, in: ...Date.now, displayedComponents: .date)
        }
        if saved != nil {
          Button("Delete Entry", role: .destructive) { confirmsDeletion = true }
            .confirmationDialog(
              "Delete this journal entry?", isPresented: $confirmsDeletion,
              titleVisibility: .visible
            ) {
              Button("Delete Entry", role: .destructive) {
                let id = entry.id
                write { try JournalEntry.find(id).delete().execute($0) }
              }
            }
        }
      }
      .navigationTitle(saved == nil ? "How did it go?" : "Journal Entry")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
        ToolbarItem(placement: .primaryAction) {
          Button("Save") {
            let entry = entry
            write { try JournalEntry.upsert { entry }.execute($0) }
          }
          .buttonStyle(.glassProminent)
          .foregroundStyle(isLoadingPhoto ? .secondary : Color.accentForeground)
          .disabled(isLoadingPhoto)
        }
      }
      .errorAlert("The journal entry could not be saved", message: $errorMessage)
    }
    .photosPicker(isPresented: $showsPicker, selection: $pickedItem, matching: .images)
    .onChange(of: pickedItem) { _, item in
      guard let item else { return }
      pickedItem = nil
      setPhoto { try? await item.loadTransferable(type: Data.self) }
    }
    .fullScreenCover(isPresented: $showsCamera) {
      CameraView { data in
        showsCamera = false
        setPhoto { data }
      }
      .ignoresSafeArea()
    }
  }

  @ViewBuilder private var photo: some View {
    if !entry.photoData.isEmpty {
      DataImage(entry.photoData)
        .frame(height: 220)
        .listRowInsets(EdgeInsets())
      Button("Remove Photo", role: .destructive) {
        entry.photoData = Data()
        entry.thumbnailData = Data()
      }
    } else if isLoadingPhoto {
      ProgressView().frame(maxWidth: .infinity)
    } else {
      if UIImagePickerController.isSourceTypeAvailable(.camera) {
        Button("Take Photo", systemImage: "camera") { showsCamera = true }
      }
      Button("Choose from library", systemImage: "photo.on.rectangle") { showsPicker = true }
    }
  }

  private func setPhoto(_ load: @escaping () async -> Data?) {
    isLoadingPhoto = true
    Task {
      if let data = await load() {
        // Only the photo, since the user can keep writing in the meantime.
        let withPhoto = await Self.adding(data, to: entry)
        entry.photoData = withPhoto.photoData
        entry.thumbnailData = withPhoto.thumbnailData
      }
      isLoadingPhoto = false
    }
  }

  @concurrent
  private static func adding(_ data: Data, to entry: JournalEntry) async -> JournalEntry {
    var entry = entry
    entry.setPhoto(from: data)
    return entry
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

/// Five stars to tap. Tapping the current rating removes it.
private struct RatingPicker: View {
  @Binding var rating: Int

  var body: some View {
    HStack {
      ForEach(1...5, id: \.self) { star in
        Button {
          rating = rating == star ? 0 : star
        } label: {
          Image(systemName: star <= rating ? "star.fill" : "star")
            .font(.system(size: 30))
            .foregroundStyle(star <= rating ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
      }
    }
    .sensoryFeedback(.selection, trigger: rating)
    .accessibilityElement()
    .accessibilityLabel("Rating")
    .accessibilityValue(rating == 0 ? Text("None") : Text("^[\(rating) star](inflect: true)"))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: rating = min(5, rating + 1)
      case .decrement: rating = max(0, rating - 1)
      @unknown default: break
      }
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    JournalEntryScreen(entry: JournalEntry(id: UUID(), recipeId: SampleRecipes.risotto.id))
  }
#endif
