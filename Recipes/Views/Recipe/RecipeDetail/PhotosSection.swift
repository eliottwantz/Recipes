import PhotosUI
import SQLiteData
import SwiftUI

/// The recipe's photos, with a menu to add more.
struct PhotosSection: View {
  let recipeDetails: RecipeDetails

  @Dependency(\.defaultDatabase) private var database
  @State private var showsViewer = false
  /// The photo open in the viewer, which it closes back into.
  @State private var viewedPhotoID: RecipePhoto.ID?
  @Namespace private var transition
  @State private var showsPicker = false
  @State private var pickedItems: [PhotosPickerItem] = []
  @State private var showsCamera = false
  @State private var errorMessage: String?

  var body: some View {
    DetailSection("Photos") {
      if recipeDetails.photos.isEmpty {
        addMenu {
          Label("Add photos", systemImage: "camera")
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 22)
            .foregroundStyle(.tint)
            .background {
              RoundedRectangle(cornerRadius: 20)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .foregroundStyle(.secondary.opacity(0.5))
            }
        }
      } else {
        ScrollView(.horizontal) {
          HStack(spacing: 12) {
            ForEach(recipeDetails.photos) { photo in
              Button {
                viewedPhotoID = photo.id
                showsViewer = true
              } label: {
                DataImage(photo.photoData)
                  .frame(width: 200, height: 200)
                  .clipShape(.rect(cornerRadius: 20))
              }
              .buttonStyle(.plain)
              .matchedTransitionSource(id: photo.id, in: transition)
              .accessibilityLabel("Open photo")
            }
          }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
      }
    } actions: {
      if !recipeDetails.photos.isEmpty {
        addMenu {
          Label("Add photos", systemImage: "plus")
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .frame(width: 36, height: 36)
            .glassEffect(.regular.interactive(), in: .circle)
        }
      }
    }
    .fullScreenCover(isPresented: $showsViewer) {
      ImageCarouselView(recipeId: recipeDetails.id, selection: $viewedPhotoID)
        .navigationTransition(.zoom(sourceID: viewedPhotoID, in: transition))
    }
    .fullScreenCover(isPresented: $showsCamera) {
      CameraView { data in
        showsCamera = false
        guard let data else { return }
        Task { await save { await Self.photos(from: data, recipeId: $0) } }
      }
      .ignoresSafeArea()
    }
    .photosPicker(
      isPresented: $showsPicker, selection: $pickedItems, maxSelectionCount: 10, matching: .images
    )
    .onChange(of: pickedItems) { _, items in
      guard !items.isEmpty else { return }
      pickedItems = []
      Task { await save { await RecipePhoto.load(from: items, recipeId: $0) } }
    }
    .errorAlert("The photo could not be saved", message: $errorMessage)
  }

  private func addMenu<Label: View>(@ViewBuilder label: () -> Label) -> some View {
    Menu {
      if UIImagePickerController.isSourceTypeAvailable(.camera) {
        Button("Take Photo", systemImage: "camera") { showsCamera = true }
      }
      Button("Choose from library", systemImage: "photo.on.rectangle") { showsPicker = true }
    } label: {
      label()
    }
    .buttonStyle(.plain)
  }

  @concurrent
  private static func photos(from data: Data, recipeId: Recipe.ID) async -> [RecipePhoto] {
    RecipePhoto(recipeId: recipeId, imageData: data).map { [$0] } ?? []
  }

  private func save(_ load: (Recipe.ID) async -> [RecipePhoto]) async {
    let recipeId = recipeDetails.id
    let photos = await load(recipeId)
    do {
      try await database.write { db in
        let last = try RecipePhoto.where { $0.recipeId.eq(recipeId) }
          .select { $0.position.max() }.fetchOne(db) ?? nil
        for (index, var photo) in photos.enumerated() {
          photo.position = (last ?? -1) + 1 + index
          try RecipePhoto.insert { photo }.execute(db)
        }
      }
    } catch {
      errorMessage = error.localizedDescription
    }
  }
}
