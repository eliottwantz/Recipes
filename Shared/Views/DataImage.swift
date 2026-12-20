import SwiftUI

/// Fills its frame with an image from the database, decoded in the background.
struct DataImage: View {
  private let data: Data?
  @State private var image: UIImage?

  init(_ data: Data?) {
    self.data = data
  }

  var body: some View {
    Color.gray.opacity(0.2)
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        } else {
          Image(systemName: "photo")
            .font(.largeTitle)
            .foregroundStyle(.gray.opacity(0.5))
        }
      }
      .clipped()
      .accessibilityHidden(true)
      .task(id: data) { image = await Self.decode(data) }
  }

  @concurrent
  private static func decode(_ data: Data?) async -> UIImage? {
    guard let data, !data.isEmpty else { return nil }
    return UIImage(data: data)?.preparingForDisplay()
  }
}
