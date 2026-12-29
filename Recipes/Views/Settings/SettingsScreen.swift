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

  @AppStorage(TemperatureScale.fahrenheitFirstKey) private var fahrenheitFirst =
    TemperatureScale.isFahrenheitFirstByDefault
  @AppStorage(MetricAmounts.key) private var showsMetric = MetricAmounts.isOnByDefault
  @State private var isMuseSetUp = MuseLink.chatID != nil
  @State private var confirmsAccountDeletion = false
  @State private var isWorking = false
  @State private var errorMessage: String?
  @State private var showsFileImporter = false
  @State private var added: RecipeBackup.Added?
  @Dependency(\.defaultDatabase) private var database

  var body: some View {
    NavigationStack {
      Form {
        if account.isSignedIn {
          museSection
          accountSection
        } else {
          signInSection
        }
        amountsSection
        temperatureSection
        librarySection
        helpSection
        #if DEBUG
          Section {
            NavigationLink {
              DebugScreen()
            } label: {
              Text(verbatim: "Debug")
            }
          }
        #endif
      }
      .navigationTitle("Settings")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
      .disabled(isWorking)
      .onAppear { isMuseSetUp = MuseLink.chatID != nil }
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

  private var museSection: some View {
    Section {
      NavigationLink {
        MuseSetupScreen()
      } label: {
        LabeledContent("Set Up Muse") {
          Text(isMuseSetUp ? "Ready" : "Not set up")
        }
      }
    } header: {
      Text("Import with Muse")
    } footer: {
      Text("Muse extracts recipes from videos and websites, and adds them to your library.")
    }
  }

  private var amountsSection: some View {
    Section {
      Toggle("Convert to Grams and Milliliters", isOn: $showsMetric)
    } header: {
      Text("Amounts")
    } footer: {
      Text("Shows the weight and the volume of each ingredient when the recipe or the app knows both, along with the recipe’s own amount. Unless the recipe gives both, one of them is an estimate.")
    }
  }

  private var temperatureSection: some View {
    Section {
      Toggle("Show Fahrenheit First", isOn: $fahrenheitFirst)
    } header: {
      Text("Temperatures")
    } footer: {
      Text("Recipes show both: \("180°C".showingBothTemperatures(fahrenheitFirst: fahrenheitFirst))")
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
      if let added {
        VStack(alignment: .leading) {
          Text("\(added.recipes) recipes added.")
          if added.techniques > 0 { Text("\(added.techniques) techniques added.") }
        }
      } else {
        Text("Exports use the schema.org recipe format, which other apps can read.")
      }
    }
  }

  private var helpSection: some View {
    Section {
      Button("Play the tutorial", systemImage: "graduationcap") {
        AppRouter.shared.playTutorial()
      }
    } header: {
      Text("Help")
    } footer: {
      Text("Add and cook a practice recipe to see how the app works. It isn’t kept in your library.")
    }
  }

  private func restore(from result: Result<URL, any Error>) {
    perform {
      let url = try result.get()
      let isScoped = url.startAccessingSecurityScopedResource()
      defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
      added = try await RecipeBackup.restore(from: url, into: database)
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

#Preview {
  SettingsScreen()
}
