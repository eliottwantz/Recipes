//
//  RecipeEditFormView.swift
//  Recipes
//
//  Created by Eliott on 2025-11-11.
//

import PhotosUI
import SwiftUI

struct RecipeEditFormView: View {
  enum Part {
    case ingredients, instructions
  }

  @Binding var recipeDetails: RecipeDetails
  /// Only lets it be read and scrolled, for the tutorial.
  var isLocked = false
  /// Scrolls to the end of this part as it grows, while the tutorial fills it in.
  var shownPart: Part?

  @State private var selectedPhotoItems: [PhotosPickerItem] = []
  @FocusState private var keyboardFocused: Bool

  var body: some View {
    ScrollViewReader { proxy in
      form
        .onChange(of: recipeDetails.ingredients.count + recipeDetails.instructions.count) {
          guard let shownPart else { return }
          withAnimation { proxy.scrollTo(shownPart, anchor: .bottom) }
        }
    }
  }

  private var form: some View {
    Form {
      // Not the form itself, which wouldn't scroll either.
      Group { sections }
        .disabled(isLocked)
    }
    .environment(\.editMode, .constant(.active))
    .scrollDismissesKeyboard(.immediately)
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down") {
          keyboardFocused = false
        }
        .labelStyle(.iconOnly)
      }
    }
  }

  @ViewBuilder private var sections: some View {
    Section {
      TextField("Name", text: $recipeDetails.recipe.name, axis: .vertical)
        .font(.headline)
        .focused($keyboardFocused)
      TextField("Description", text: Binding($recipeDetails.recipe.summary), axis: .vertical)
        .focused($keyboardFocused)
    }

    detailsSection
    ingredientsSection
    instructionsSection

    Section("Notes") {
      TextField("Add a note", text: Binding($recipeDetails.recipe.notes), axis: .vertical)
        .focused($keyboardFocused)
    }

    photosSection
    nutritionSection

    Section("Source") {
      textRow("Author", text: $recipeDetails.recipe.author)
      textRow("Website", text: $recipeDetails.recipe.website)
        .keyboardType(.URL)
        .textContentType(.URL)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
    }
  }

  private func textRow(_ title: LocalizedStringKey, text: Binding<String?>) -> some View {
    LabeledContent(title) {
      TextField(title, text: Binding(text))
        .multilineTextAlignment(.trailing)
        .foregroundStyle(.tint)
        .focused($keyboardFocused)
    }
  }

  // MARK: - Details

  private var detailsSection: some View {
    Section("Details") {
      FormIntegerPickerLabeledContent("Servings", amount: $recipeDetails.recipe.servings)
      textRow("Yield", text: $recipeDetails.recipe.yield)
      FormTimePickerLabeledContent(
        "Preparation Time", totalMinutes: $recipeDetails.recipe.prepTimeMinutes)
      FormTimePickerLabeledContent("Cook Time", totalMinutes: $recipeDetails.recipe.cookTimeMinutes)
      textRow("Category", text: $recipeDetails.recipe.category)
      textRow("Cuisine", text: $recipeDetails.recipe.cuisine)
      textRow("Keywords", text: $recipeDetails.recipe.keywords)
    }
  }

  // MARK: - Ingredients

  private var ingredientsSection: some View {
    Section("Ingredients") {
      ForEach($recipeDetails.ingredients) { $ingredient in
        TextField("Ingredient", text: $ingredient.text, axis: .vertical)
          .focused($keyboardFocused)
      }
      .onDelete { recipeDetails.ingredients.remove(atOffsets: $0) }
      .onMove { recipeDetails.ingredients.move(fromOffsets: $0, toOffset: $1) }

      Button("Add Ingredient") {
        recipeDetails.ingredients.append(
          RecipeIngredient(id: UUID(), recipeId: recipeDetails.id))
      }
      .id(Part.ingredients)
    }
  }

  // MARK: - Instructions

  private var instructionsSection: some View {
    Section("Instructions") {
      ForEach($recipeDetails.instructions) { $instruction in
        VStack(alignment: .leading, spacing: 8) {
          if instruction.section != nil, startsSection(instruction.id) {
            TextField("Section name", text: sectionName(startingAt: instruction.id))
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(.tint)
              .focused($keyboardFocused)
          }
          TextField("Instruction", text: $instruction.text, axis: .vertical)
            .focused($keyboardFocused)
        }
      }
      .onDelete { recipeDetails.instructions.remove(atOffsets: $0) }
      .onMove(perform: moveInstructions)

      Button("Add Instruction") {
        addInstruction(section: recipeDetails.instructions.last?.section)
      }
      .id(Part.instructions)
      Button("Add Section") {
        addInstruction(section: String(localized: "New section"))
      }
    }
  }

  private func addInstruction(section: String?) {
    recipeDetails.instructions.append(
      RecipeInstruction(id: UUID(), recipeId: recipeDetails.id, section: section))
  }

  /// Steps join the section they are dropped into.
  private func moveInstructions(from source: IndexSet, to destination: Int) {
    let moved = Set(source.map { recipeDetails.instructions[$0].id })
    recipeDetails.instructions.move(fromOffsets: source, toOffset: destination)

    let instructions = recipeDetails.instructions
    guard let first = instructions.firstIndex(where: { moved.contains($0.id) }) else { return }
    let neighbor =
      first > 0 ? instructions[first - 1] : instructions.first { !moved.contains($0.id) }
    for index in instructions.indices where moved.contains(instructions[index].id) {
      recipeDetails.instructions[index].section = neighbor?.section
    }
  }

  private func startsSection(_ id: RecipeInstruction.ID) -> Bool {
    let instructions = recipeDetails.instructions
    guard let index = instructions.firstIndex(where: { $0.id == id }) else { return false }
    return index == 0 || instructions[index - 1].section != instructions[index].section
  }

  /// Renames every step of the section at once.
  private func sectionName(startingAt id: RecipeInstruction.ID) -> Binding<String> {
    Binding {
      recipeDetails.instructions.first { $0.id == id }?.section ?? ""
    } set: { name in
      guard let start = recipeDetails.instructions.firstIndex(where: { $0.id == id }) else {
        return
      }
      let oldName = recipeDetails.instructions[start].section
      for index in start..<recipeDetails.instructions.count {
        guard recipeDetails.instructions[index].section == oldName else { break }
        recipeDetails.instructions[index].section = name
      }
    }
  }

  // MARK: - Photos

  private var photosSection: some View {
    Section("Photos") {
      if !recipeDetails.photos.isEmpty {
        ScrollView(.horizontal) {
          HStack(spacing: 12) {
            ForEach(recipeDetails.photos) { photo in
              DataImage(photo.thumbnailData)
                .frame(width: 150, height: 150)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                  Button("Delete photo", systemImage: "xmark.circle.fill", role: .destructive) {
                    withAnimation { recipeDetails.photos.removeAll { $0.id == photo.id } }
                  }
                  .labelStyle(.iconOnly)
                  .font(.title2)
                  .symbolRenderingMode(.palette)
                  .foregroundStyle(.white, .black.opacity(0.6))
                  .buttonStyle(.borderless)
                  .padding(6)
                }
            }
          }
        }
        .scrollIndicators(.hidden)
      }

      PhotosPicker(selection: $selectedPhotoItems, maxSelectionCount: 10, matching: .images) {
        Label("Add Photos", systemImage: "photo.on.rectangle.angled")
      }
      .onChange(of: selectedPhotoItems) { _, items in
        guard !items.isEmpty else { return }
        selectedPhotoItems = []
        Task {
          let photos = await RecipePhoto.load(from: items, recipeId: recipeDetails.id)
          recipeDetails.photos += photos
        }
      }
    }
  }

  // MARK: - Nutrition

  private var nutritionSection: some View {
    Section {
      textRow("Serving size", text: nutrition.servingSize)
      ForEach(Nutrition.fields, id: \.name) { field in
        LabeledContent {
          HStack(spacing: 4) {
            TextField(
              String(localized: field.label), value: nutrition[dynamicMember: field.keyPath],
              format: .number, prompt: Text(verbatim: "–")
            )
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .foregroundStyle(.tint)
            .focused($keyboardFocused)
            Text(verbatim: field.unit.rawValue)
          }
        } label: {
          Text(field.label)
        }
      }
    } header: {
      Text("Nutrition")
    } footer: {
      Text("Per serving")
    }
  }

  private var nutrition: Binding<Nutrition> {
    Binding {
      recipeDetails.recipe.nutrition ?? Nutrition()
    } set: {
      recipeDetails.recipe.nutrition = $0.isEmpty ? nil : $0
    }
  }
}

#if DEBUG
  #Preview("Scratch") {
    @Previewable @State var recipeDetails = RecipeDetails.empty
    RecipeEditFormView(recipeDetails: $recipeDetails)
  }

  #Preview("Existing") {
    @Previewable @State var recipeDetails = SampleRecipes.risotto
    RecipeEditFormView(recipeDetails: $recipeDetails)
  }
#endif
