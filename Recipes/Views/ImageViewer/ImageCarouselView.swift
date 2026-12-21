import CoreTransferable
import SQLiteData
import SwiftUI
import UniformTypeIdentifiers

/// A recipe's photos full screen, like in Photos: swipe between them, pinch or double tap to
/// zoom, tap to hide the bars, and swipe down to close.
struct ImageCarouselView: View {
  @FetchAll private var photos: [RecipePhoto]
  @Binding var selection: RecipePhoto.ID?

  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var showsChrome = true
  @State private var isZoomed = false
  @State private var confirmsDelete = false
  @State private var errorMessage: String?

  /// The space between photos while swiping, as in Photos.
  private static let gap: CGFloat = 20

  init(recipeId: Recipe.ID, selection: Binding<RecipePhoto.ID?>) {
    _photos = FetchAll(
      RecipePhoto.where { $0.recipeId.eq(recipeId) }.order { ($0.position, $0.id) },
      animation: .default,
    )
    _selection = selection
  }

  private var currentIndex: Int? { photos.firstIndex { $0.id == selection } }
  private var currentPhoto: RecipePhoto? { currentIndex.map { photos[$0] } }

  var body: some View {
    NavigationStack {
      ZStack(alignment: .bottom) {
        pages
          .ignoresSafeArea()
        if showsChrome, photos.count > 1 {
          ThumbnailStrip(photos: photos, selection: $selection)
            .padding(.bottom, 8)
            .transition(.opacity)
        }
      }
      .background {
        (showsChrome ? Color(.systemBackground) : .black).ignoresSafeArea()
      }
      .toolbar { toolbar }
      .toolbarVisibility(showsChrome ? .visible : .hidden, for: .navigationBar, .bottomBar)
      .toolbarBackgroundVisibility(.hidden, for: .navigationBar, .bottomBar)
      .navigationBarTitleDisplayMode(.inline)
    }
    .statusBarHidden(!showsChrome)
    .confirmationDialog(
      "This photo will be deleted from the recipe on all your devices.",
      isPresented: $confirmsDelete,
      titleVisibility: .visible,
    ) {
      Button("Delete Photo", role: .destructive) { Task { await deleteCurrentPhoto() } }
    }
    .errorAlert("The photo could not be deleted", message: $errorMessage)
  }

  private var pages: some View {
    GeometryReader { geometry in
      ScrollView(.horizontal) {
        LazyHStack(spacing: 0) {
          ForEach(photos) { photo in
            PhotoPage(
              photo: photo,
              isCurrent: photo.id == selection,
              onTap: { withAnimation(.easeInOut(duration: 0.2)) { showsChrome.toggle() } },
              onZoomChange: { isZoomed = $0 },
            )
            .padding(.horizontal, Self.gap / 2)
            .containerRelativeFrame(.horizontal)
          }
        }
        .scrollTargetLayout()
      }
      .scrollTargetBehavior(.paging)
      .scrollPosition(id: $selection)
      .scrollIndicators(.hidden)
      // A zoomed photo moves under the finger instead of the next one coming in.
      .scrollDisabled(isZoomed)
      // Photos go under the bars untouched, as in Photos.
      .scrollEdgeEffectHidden()
      // Wider than the screen by the gap, so that it only shows between photos.
      .frame(width: geometry.size.width + Self.gap)
      .offset(x: -Self.gap / 2)
    }
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    ToolbarItem(placement: .topBarLeading) {
      Button(role: .close) { dismiss() }
    }
    ToolbarItem(placement: .principal) {
      if let currentIndex, photos.count > 1 {
        Text("\(currentIndex + 1) of \(photos.count)")
          .font(.headline)
          .monospacedDigit()
      }
    }
    if let currentPhoto {
      ToolbarItem(placement: .bottomBar) {
        ShareLink(
          item: SharedPhoto(data: currentPhoto.photoData),
          preview: SharePreview(
            "Photo",
            image: Image(uiImage: UIImage(data: currentPhoto.thumbnailData) ?? UIImage()),
          ),
        )
      }
      ToolbarSpacer(.flexible, placement: .bottomBar)
      ToolbarItem(placement: .bottomBar) {
        Button("Delete Photo", systemImage: "trash", role: .destructive) { confirmsDelete = true }
      }
    }
  }

  private func deleteCurrentPhoto() async {
    guard let currentIndex else { return }
    let id = photos[currentIndex].id
    let remaining = photos.filter { $0.id != id }
    do {
      try await database.write { try RecipePhoto.find(id).delete().execute($0) }
    } catch {
      errorMessage = error.localizedDescription
      return
    }
    guard !remaining.isEmpty else { return dismiss() }
    // Show the next photo, or the one before when it was the last, as Photos does.
    selection = remaining[min(currentIndex, remaining.count - 1)].id
  }
}

/// One photo, shown small from its thumbnail until the full photo is decoded.
private struct PhotoPage: View {
  let photo: RecipePhoto
  let isCurrent: Bool
  let onTap: () -> Void
  let onZoomChange: (Bool) -> Void

  @State private var image: UIImage?

  var body: some View {
    Group {
      if let image {
        ZoomableImageView(
          image: image,
          isCurrent: isCurrent,
          onTap: onTap,
          onZoomChange: onZoomChange,
        )
      } else if let thumbnail = UIImage(data: photo.thumbnailData) {
        Image(uiImage: thumbnail)
          .resizable()
          .scaledToFit()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .contentShape(.rect)
          .onTapGesture(perform: onTap)
      } else {
        Color.clear
      }
    }
    .accessibilityElement()
    .accessibilityLabel("Photo")
    .accessibilityAddTraits(.isImage)
    .task(id: photo.photoData) { image = await Self.decode(photo.photoData) }
  }

  @concurrent
  private static func decode(_ data: Data) async -> UIImage? {
    UIImage(data: data)?.preparingForDisplay()
  }
}

/// The photos small along the bottom, to see where you are and jump to one.
private struct ThumbnailStrip: View {
  let photos: [RecipePhoto]
  @Binding var selection: RecipePhoto.ID?

  var body: some View {
    GeometryReader { geometry in
      ScrollViewReader { proxy in
        ScrollView(.horizontal) {
          HStack(spacing: 2) {
            ForEach(photos) { photo in
              let isSelected = photo.id == selection
              Button {
                withAnimation(.snappy) { selection = photo.id }
              } label: {
                DataImage(photo.thumbnailData)
                  .frame(width: isSelected ? 48 : 30, height: 48)
                  .clipShape(.rect(cornerRadius: 4))
                  .padding(.horizontal, isSelected ? 6 : 0)
              }
              .buttonStyle(.plain)
              .id(photo.id)
              .accessibilityLabel("Photo")
              .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
          }
        }
        // Room for the first and last photos to come to the middle, where the current one is.
        .contentMargins(.horizontal, max(geometry.size.width / 2 - 30, 0), for: .scrollContent)
        .scrollIndicators(.hidden)
        .onChange(of: selection, initial: true) { _, id in
          withAnimation(.snappy) { proxy.scrollTo(id, anchor: .center) }
        }
      }
    }
    .frame(height: 48)
  }
}

/// A photo to share, as the JPEG the app stores.
private struct SharedPhoto: Transferable {
  let data: Data

  static var transferRepresentation: some TransferRepresentation {
    DataRepresentation(exportedContentType: .jpeg) { $0.data }
  }
}
