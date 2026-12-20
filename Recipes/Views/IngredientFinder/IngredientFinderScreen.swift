//
//  IngredientFinderScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-12-31.
//

import SQLiteData
import SwiftUI

/// Finds recipes for the ingredients the user has, in the library and with Muse.
struct IngredientFinderScreen: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL

  @State private var ingredients = ""
  /// What was in the field before speaking, which the transcript is added to.
  @State private var textBeforeSpeech = ""
  @State private var speechRecognizer = SpeechRecognizer()
  @State private var errorMessage: String?
  @FocusState private var isEditing: Bool

  @Fetch private var matches: [IngredientMatch] = []

  private var trimmedIngredients: String {
    ingredients.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField(
            "Tomatoes, basil, garlic…", text: $ingredients, axis: .vertical
          )
          .lineLimit(3...8)
          .focused($isEditing)
          .disabled(!isIdle)
          microphoneButton
        } header: {
          Text("What ingredients do you have?")
        }

        if !trimmedIngredients.isEmpty {
          library
          muse
        }
      }
      .navigationTitle("Find Recipes")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("Dismiss keyboard", systemImage: "keyboard.chevron.compact.down") {
            isEditing = false
          }
          .labelStyle(.iconOnly)
        }
      }
    }
    .interactiveDismissDisabled(!trimmedIngredients.isEmpty)
    .errorAlert("Voice input stopped", message: $errorMessage)
    .onChange(of: speechRecognizer.transcript) { _, transcript in
      guard !transcript.isEmpty else { return }
      ingredients = textBeforeSpeech + transcript
    }
    .task(id: ingredients) {
      // Waits for a pause in typing.
      guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
      _ = await withErrorReporting {
        try await $matches.load(
          IngredientMatch.Request(ingredients: ingredients), animation: .default)
      }
    }
    .onDisappear { Task { await speechRecognizer.stop() } }
  }

  // MARK: - Results

  private var library: some View {
    Section("In your recipes") {
      if matches.isEmpty {
        Text("None of your recipes use these ingredients.")
          .foregroundStyle(.secondary)
      }
      ForEach(matches) { match in
        Button {
          dismiss()
          AppRouter.shared.navigateToRecipe(match.recipe.id)
        } label: {
          VStack(alignment: .leading, spacing: 8) {
            RecipeRow(recipe: match.recipe)
            Text("\(match.ingredientCount) matching ingredients")
              .font(.footnote)
              .foregroundStyle(.secondary)
          }
        }
        .buttonStyle(.plain)
      }
    }
  }

  private var muse: some View {
    Section {
      Button("Copy and open Muse", systemImage: "sparkles") {
        MuseLink.copyRequest(forIngredients: trimmedIngredients)
        openURL(MuseLink.destination)
      }
    } header: {
      Text("Find new recipes")
    } footer: {
      Text("Muse searches online and can add recipes here. Paste the copied request and send it.")
    }
  }

  // MARK: - Voice input

  private var isIdle: Bool {
    if case .idle = speechRecognizer.state { true } else { false }
  }

  private var isListening: Bool {
    if case .listening = speechRecognizer.state { true } else { false }
  }

  private var microphoneButton: some View {
    Button(action: toggleListening) {
      HStack {
        switch speechRecognizer.state {
        case .idle:
          Label("Speak", systemImage: "mic.fill")
        case .listening:
          Label("Stop listening", systemImage: "stop.fill")
            .foregroundStyle(.red)
        case .preparing, .finishing:
          ProgressView()
        case .downloading(let progress):
          ProgressView(progress)
        }
      }
      .frame(maxWidth: .infinity)
    }
    .disabled(!isIdle && !isListening)
    .sensoryFeedback(.impact, trigger: isListening)
  }

  private func toggleListening() {
    Task {
      if isListening {
        await speechRecognizer.stop()
        return
      }
      isEditing = false
      textBeforeSpeech = trimmedIngredients.isEmpty ? "" : trimmedIngredients + ", "
      do {
        try await speechRecognizer.start()
      } catch {
        errorMessage = error.localizedDescription
      }
    }
  }
}

#if DEBUG
  #Preview(traits: .sampleData) {
    IngredientFinderScreen()
  }
#endif
