//
//  DebugScreen.swift
//  Recipes
//

#if DEBUG
  import AlarmKit
  import CloudKit
  import SQLiteData
  import SwiftUI
  import TipKit
  import UserNotifications

  /// Values for debugging, in Debug builds only: everything the Push Notifications Console needs,
  /// and the app's configuration. Tap a value to copy it. Its text is never translated, so it stays
  /// out of the string catalog.
  struct DebugScreen: View {
    private let account = AccountManager.shared

    @State private var notifications: UNAuthorizationStatus?
    @State private var iCloud: CKAccountStatus?
    @State private var iCloudError: String?
    @State private var inboxResult: String?
    @FetchOne(Recipe.count()) private var recipeCount = 0
    @Dependency(\.defaultDatabase) private var database

    var body: some View {
      Form {
        pushSection
        appSection
        accountSection
        dataSection
        Section {
          Button {
            AppRouter.shared.playTutorial(startingAt: .welcome)
          } label: {
            Text(verbatim: "Show the welcome")
          }
          Button {
            Tips.showAllTipsForTesting()
          } label: {
            Text(verbatim: "Show all tips until the app restarts")
          }
        }
      }
      .navigationTitle(Text(verbatim: "Debug"))
      .navigationBarTitleDisplayMode(.inline)
      .task { await refresh() }
      .refreshable { await refresh() }
    }

    // MARK: - Sections

    private var pushSection: some View {
      Section {
        if let token = account.deviceToken {
          DebugRow("Device token", token)
        } else {
          DebugRow("Device token", "None yet", copyable: false)
        }
        DebugRow(
          "Environment",
          AccountManager.pushEnvironment == .development ? "Development" : "Production",
          copyable: false)
        DebugRow("Topic (bundle ID)", Bundle.main.bundleIdentifier ?? "?")
        DebugRow("Permission", notifications.map(Self.describe) ?? "…", copyable: false)
        DebugRow("Server", serverRegistration, copyable: false)
        DebugRow("Test payload", Self.testPayload)
        Button {
          Task {
            // The app normally asks when signing in; the console works without an account.
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            UIApplication.shared.registerForRemoteNotifications()
            await refresh()
          }
        } label: {
          Text(verbatim: "Ask permission and register now")
        }
      } header: {
        Text(verbatim: "Push notifications")
      } footer: {
        Text(verbatim: """
          In the Push Notifications Console (icloud.developer.apple.com/dashboard/notifications), \
          send to this device token in the environment above (Development or Production), with this topic and the alert push \
          type. The test payload looks like the server's, without opening a recipe.
          """)
      }
    }

    private var appSection: some View {
      Section {
        DebugRow("Version", Self.version)
        DebugRow("Server", Constants.apiURL?.absoluteString ?? "None")
        DebugRow("URL scheme", Constants.urlScheme)
        DebugRow("App group", Constants.appGroupID)
        DebugRow("Alarms", Self.describe(AlarmManager.shared.authorizationState), copyable: false)
      } header: {
        Text(verbatim: "App")
      }
    }

    private var accountSection: some View {
      Section {
        DebugRow("Signed in", account.isSignedIn ? "Yes" : "No", copyable: false)
        DebugRow("Muse chat ID", MuseLink.chatID?.uuidString.lowercased() ?? "None")
        DebugRow("Muse link", MuseLink.destination.absoluteString)
        Button {
          Task {
            let imported = await RecipeInbox.shared.importPending()
            inboxResult = imported ? "Imported new recipes" : "Nothing new"
          }
        } label: {
          Text(verbatim: inboxResult.map { "Check inbox now — \($0)" } ?? "Check inbox now")
        }
        .disabled(!account.isSignedIn)
      } header: {
        Text(verbatim: "Account")
      }
    }

    private var dataSection: some View {
      Section {
        DebugRow("Recipes", "\(recipeCount)", copyable: false)
        DebugRow("Database", database.path)
        DebugRow("iCloud container", CKContainer.default().containerIdentifier ?? "None")
        DebugRow("iCloud account", iCloudError ?? iCloud.map(Self.describe) ?? "…")
      } header: {
        Text(verbatim: "Data")
      } footer: {
        #if targetEnvironment(simulator)
          Text(verbatim: "iCloud sync is off in the simulator.")
        #else
          Text(verbatim: "Debug builds sync with the Development iCloud environment.")
        #endif
      }
    }

    // MARK: - Values

    private func refresh() async {
      notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
      // Signed out, the app never asks Apple for a token, but the console still needs one.
      if notifications == .authorized, account.deviceToken == nil {
        UIApplication.shared.registerForRemoteNotifications()
      }
      do {
        iCloud = try await CKContainer.default().accountStatus()
      } catch {
        iCloudError = error.localizedDescription
      }
    }

    private var serverRegistration: String {
      switch account.pushRegistration {
      case nil: account.isSignedIn ? "Not registered yet" : "Sign in to register"
      case .success: "Registered"
      case .failure(let error): "Failed: \(error.localizedDescription)"
      }
    }

    private static var version: String {
      let info = Bundle.main.infoDictionary
      let version = info?["CFBundleShortVersionString"] as? String ?? "?"
      let build = info?["CFBundleVersion"] as? String ?? "?"
      return "\(version) (\(build))"
    }

    private static let testPayload = """
      {"aps":{"alert":{"title-loc-key":"New recipe","body":"Push test"},"sound":"default","thread-id":"recipes"}}
      """

    private static func describe(_ status: UNAuthorizationStatus) -> String {
      switch status {
      case .authorized: "Allowed"
      case .denied: "Denied"
      case .notDetermined: "Not asked yet"
      case .provisional: "Provisional"
      case .ephemeral: "Ephemeral"
      @unknown default: "Unknown"
      }
    }

    private static func describe(_ status: CKAccountStatus) -> String {
      switch status {
      case .available: "Available"
      case .noAccount: "No account"
      case .restricted: "Restricted"
      case .couldNotDetermine: "Could not determine"
      case .temporarilyUnavailable: "Temporarily unavailable"
      @unknown default: "Unknown"
      }
    }

    private static func describe(_ state: AlarmManager.AuthorizationState) -> String {
      switch state {
      case .authorized: "Allowed"
      case .denied: "Denied"
      case .notDetermined: "Not asked yet"
      @unknown default: "Unknown"
      }
    }
  }

  /// A labelled value that copies itself when tapped.
  private struct DebugRow: View {
    let title: String
    let value: String
    var copyable = true
    @State private var copies = 0

    init(_ title: String, _ value: String, copyable: Bool = true) {
      self.title = title
      self.value = value
      self.copyable = copyable
    }

    var body: some View {
      if copyable {
        Button {
          UIPasteboard.general.string = value
          copies += 1
        } label: {
          content
        }
        .tint(.primary)
        .sensoryFeedback(.success, trigger: copies)
        .accessibilityHint(Text(verbatim: "Copies the value"))
      } else {
        content
      }
    }

    private var content: some View {
      VStack(alignment: .leading, spacing: 2) {
        HStack {
          Text(verbatim: title).font(.subheadline.weight(.semibold))
          Spacer()
          if copyable {
            Image(systemName: copies > 0 ? "checkmark" : "doc.on.doc")
              .font(.footnote)
              .foregroundStyle(.secondary)
              .contentTransition(.symbolEffect(.replace))
          }
        }
        // Zero-width spaces let tokens and paths wrap anywhere, where iOS would otherwise add
        // hyphens that look like part of the value. Tapping copies the value without them.
        Text(verbatim: value.map(String.init).joined(separator: "\u{200B}"))
          .font(.footnote.monospaced())
          .foregroundStyle(.secondary)
      }
      .accessibilityElement(children: .combine)
    }
  }

  #Preview {
    NavigationStack { DebugScreen() }
  }
#endif
