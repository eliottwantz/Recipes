//
//  ImageCarouselView.swift
//  Recipes
//
//  Created by Eliott on 2025-11-20.
//

import SwiftUI

struct ImageCarouselView: View {
  let photos: [RecipePhoto]
  @State var selectedPhotoID: RecipePhoto.ID
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      TabView(selection: $selectedPhotoID) {
        ForEach(photos) { photo in
          ZoomableImageView(imageData: photo.photoData)
            .tag(photo.id)
            .ignoresSafeArea()
        }
      }
      .tabViewStyle(.page(indexDisplayMode: .always))
      .ignoresSafeArea()
      .background(.black)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(role: .close) { dismiss() }
        }
      }
    }
    .presentationBackground(.black)
    .statusBarHidden()
  }
}
