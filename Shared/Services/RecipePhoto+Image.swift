import PhotosUI
import SwiftUI

extension RecipePhoto {
  /// Loads and shrinks picked photos in order, skipping any that can't be read.
  @concurrent
  static func load(from items: [PhotosPickerItem], recipeId: Recipe.ID) async -> [RecipePhoto] {
    var photos: [RecipePhoto] = []
    for item in items {
      guard let data = try? await item.loadTransferable(type: Data.self),
        let photo = RecipePhoto(recipeId: recipeId, imageData: data)
      else { continue }
      photos.append(photo)
    }
    return photos
  }
}

extension RecipePhoto {
  /// Shrinks any image to what the app shows. Returns nil for data that isn't an image.
  init?(id: UUID = UUID(), recipeId: Recipe.ID, position: Int = 0, imageData: Data) {
    guard let photo = ImageProcessing.jpeg(from: imageData, maxPixelSize: 2048),
      let thumbnail = ImageProcessing.jpeg(from: photo, maxPixelSize: 400)
    else { return nil }
    self.init(
      id: id, recipeId: recipeId, position: position, thumbnailData: thumbnail, photoData: photo)
  }
}
