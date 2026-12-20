//
//  SettingsScreen.swift
//  Recipes
//
//  Created by Eliott on 2025-01-14.
//

import AuthenticationServices
import SQLiteData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsScreen: View {
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.dismiss) private var dismiss

  private let account = AccountManager.shared

  @State private var hasMuseKey: Bool?
  @State private var newMuseKey: String?
  @State private var threadText = MuseLink.thread?.absoluteString ?? ""
  @State private var confirmsNewKey = false
  @State private var confirmsAccountDeletion = false
  @State private var isWorking = false
  @State private var errorMessage: String?
  @State private var showsFileImporter = false
  @State private var importedCount: Int?
  @Dependency(\.defaultDatabase) private var database

  var body: some View {
    NavigationStack {
      Form {
        if account.isSignedIn {
          museKeySection
          museThreadSection
          accountSection
        } else {
          signInSection
        }
        librarySection
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
      .disabled(isWorking)
      .task(id: account.isSignedIn) {
        newMuseKey = nil
        hasMuseKey = nil
        guard account.isSignedIn else { return }
        hasMuseKey = try? await account.api.hasMuseKey()
      }
      .errorAlert("Something went wrong", message: $errorMessage)
    }
  }

  private var signInSection: some View {
    Section {
      SignInWithAppleButton(.signIn) { request in
        request.requestedScopes = []
      } onCompletion: { result in
        signIn(with: result)
      }
      .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
      .frame(height: 48)
      .listRowInsets(EdgeInsets())
      .listRowBackground(Color.clear)
    } header: {
      Text("Import with Muse")
    } footer: {
      Text("Sign in to let Muse add recipes to your library.")
    }
  }

  private var museKeySection: some View {
    Section {
      if let url = Constants.apiURL?.appending(path: "mcp").absoluteString {
        LabeledContent("Server") {
          CopyButton(text: url) { Text(verbatim: url) }
        }
      }
      if let newMuseKey {
        LabeledContent("Key") {
          CopyButton(text: newMuseKey, isSecret: true) {
            Text(verbatim: newMuseKey).lineLimit(1).truncationMode(.middle)
          }
        }
      } else if let hasMuseKey {
        Button(hasMuseKey ? "Replace key" : "Create key") {
          if hasMuseKey { confirmsNewKey = true } else { createKey() }
        }
        .confirmationDialog(
          "Muse will stop working until you give it the new key.",
          isPresented: $confirmsNewKey,
          titleVisibility: .visible
        ) {
          Button("Replace key", role: .destructive, action: createKey)
        }
      }
    } header: {
      Text("Import with Muse")
    } footer: {
      if newMuseKey != nil {
        Text("Copy this key now. It won't be shown again.")
      } else {
        Text("Muse uses this key to add recipes. It can't read your library.")
      }
    }
  }

  private var museThreadSection: some View {
    Section {
      TextField("https://muse.ai/thread/…", text: $threadText)
        .keyboardType(.URL)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onChange(of: threadText) { _, text in
          MuseLink.thread = MuseLink.validThread(text)
        }
    } header: {
      Text("Recipe thread")
    } footer: {
      if threadText.isEmpty || MuseLink.validThread(threadText) != nil {
        Text("Sharing a link without recipe data opens this Muse thread.")
      } else {
        Text("This isn't a muse.ai link.").foregroundStyle(.red)
      }
    }
  }

  private var librarySection: some View {
    Section {
      ShareLink(
        item: RecipeExport(contents: .library), preview: SharePreview("Recipes")
      ) {
        Text("Export all recipes")
      }
      Button("Import recipes") { showsFileImporter = true }
        .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: [.json]) { result in
          restore(from: result)
        }
    } header: {
      Text("Library")
    } footer: {
      if let importedCount {
        Text("\(importedCount) recipes added.")
      } else {
        Text("Exports use the schema.org recipe format, which other apps can read.")
      }
    }
  }

  private func restore(from result: Result<URL, any Error>) {
    perform {
      let url = try result.get()
      let isScoped = url.startAccessingSecurityScopedResource()
      defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
      importedCount = try await RecipeBackup.restore(from: url, into: database)
    }
  }

  private var accountSection: some View {
    Section {
      Button("Sign Out") {
        perform { try await account.signOut() }
      }
      Button("Delete Account", role: .destructive) {
        confirmsAccountDeletion = true
      }
      .confirmationDialog(
        "This deletes your account and any recipes still waiting to be imported. Your library is kept.",
        isPresented: $confirmsAccountDeletion,
        titleVisibility: .visible
      ) {
        Button("Delete Account", role: .destructive) {
          perform { try await account.deleteAccount() }
        }
      }
    } header: {
      Text("Account")
    }
  }

  private func signIn(with result: Result<ASAuthorization, any Error>) {
    switch result {
    case .success(let authorization):
      guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
        let identityToken = credential.identityToken
      else { return }
      perform { try await account.signIn(identityToken: identityToken) }
    case .failure(ASAuthorizationError.canceled):
      break
    case .failure(let error):
      errorMessage = error.localizedDescription
    }
  }

  private func createKey() {
    perform {
      newMuseKey = try await account.api.createMuseKey()
      hasMuseKey = true
    }
  }

  private func perform(_ action: @escaping () async throws -> Void) {
    isWorking = true
    Task {
      do {
        try await action()
      } catch {
        errorMessage = error.localizedDescription
      }
      isWorking = false
    }
  }
}

private struct CopyButton<Content: View>: View {
  let text: String
  var isSecret = false
  @ViewBuilder let content: Content
  @State private var copies = 0

  var body: some View {
    Button {
      UIPasteboard.general.setItems(
        [[UIPasteboard.typeAutomatic: text]],
        options: isSecret ? [.expirationDate: Date.now.addingTimeInterval(600)] : [:])
      copies += 1
    } label: {
      HStack {
        content
        Image(systemName: copies > 0 ? "checkmark" : "doc.on.doc")
          .contentTransition(.symbolEffect(.replace))
      }
    }
    .accessibilityLabel("Copy")
    .sensoryFeedback(.success, trigger: copies)
  }
}

#Preview {
  SettingsScreen()
}
