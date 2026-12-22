//
//  MuseSetupScreen.swift
//  Recipes
//

import SwiftUI
import UserNotifications

/// Connects Muse in four steps: allow notifications, paste the setup prompt into Muse, give it a key
/// through its secure page, then paste back the ID of the side chat it created. The notifications
/// come first, because they're how the app learns that Muse sent a recipe; the other steps wait
/// for them.
struct MuseSetupScreen: View {
  @Environment(\.openURL) private var openURL
  @Environment(\.scenePhase) private var scenePhase

  private let account = AccountManager.shared

  @State private var notifications: UNAuthorizationStatus?
  @State private var hasKey: Bool?
  @State private var keyCheckFailed = false
  @State private var newKey: String?
  @State private var copiedPrompt = 0
  @State private var chatText = MuseLink.chatID?.uuidString.lowercased() ?? ""
  @State private var confirmsNewKey = false
  @State private var isWorking = false
  @State private var errorMessage: String?

  var body: some View {
    Form {
      notificationsSection
      Group {
        promptSection
        keySection
        chatSection
      }
      .disabled(!notificationsAllowed)
      .opacity(notificationsAllowed ? 1 : 0.4)
    }
    .navigationTitle("Set Up Muse")
    .navigationBarTitleDisplayMode(.inline)
    .disabled(isWorking)
    .task { await checkKey() }
    // Also when coming back from the Settings app.
    .task(id: scenePhase) {
      if scenePhase == .active { await checkNotifications() }
    }
    .errorAlert("Something went wrong", message: $errorMessage)
    .sensoryFeedback(.success, trigger: copiedPrompt)
  }

  private var notificationsAllowed: Bool {
    notifications == .authorized || notifications == .ephemeral
  }

  private var notificationsSection: some View {
    Section {
      switch notifications {
      case .authorized, .ephemeral:
        Label("Notifications Allowed", systemImage: "checkmark.circle.fill")
          .foregroundStyle(.green)
      case .denied:
        Button("Open Settings", systemImage: "gear") {
          openURL(URL(string: UIApplication.openNotificationSettingsURLString)!)
        }
      case nil:
        ProgressView()
      default:
        Button("Allow Notifications", systemImage: "bell.badge") {
          Task { await allowNotifications() }
        }
      }
    } header: {
      StepHeader(number: 1, title: "Allow notifications")
    } footer: {
      if notifications == .denied {
        Text("Notifications are off for Recipes. Turn them on in Settings to continue.")
      } else {
        Text("Recipes lets you know as soon as Muse sends a recipe, and adds it to your library.")
      }
    }
  }

  private var promptSection: some View {
    Section {
      if let server = Constants.apiURL {
        Button {
          UIPasteboard.general.string = MuseSetup.prompt(server: server)
          copiedPrompt += 1
          openURL(URL(string: "https://muse.ai/chat")!)
        } label: {
          Label("Copy Prompt and Open Muse", systemImage: "doc.on.doc")
        }
      }
    } header: {
      StepHeader(number: 2, title: "Send Muse the setup prompt")
    } footer: {
      Text("Paste it in a new chat. Muse connects to the app and creates a Recipes side chat.")
    }
  }

  private var keySection: some View {
    Section {
      if let newKey {
        LabeledContent("Key") {
          CopyButton(text: newKey, isSecret: true) {
            Text(verbatim: newKey).lineLimit(1).truncationMode(.middle)
          }
        }
      } else if let hasKey {
        Button(hasKey ? "Replace Key" : "Create Key") {
          if hasKey { confirmsNewKey = true } else { createKey() }
        }
        .confirmationDialog(
          "Muse will stop working until you give it the new key.",
          isPresented: $confirmsNewKey,
          titleVisibility: .visible
        ) {
          Button("Replace Key", role: .destructive, action: createKey)
        }
      } else if keyCheckFailed {
        Button("Try Again") { Task { await checkKey() } }
      } else {
        ProgressView()
      }
    } header: {
      StepHeader(number: 3, title: "Give Muse your key")
    } footer: {
      if keyCheckFailed {
        Text("Recipes couldn't reach its server.")
      } else if newKey != nil {
        Text("Copy it now, it won't be shown again. Paste it on the secure page Muse links to, never in the chat.")
      } else if hasKey == true {
        Text("Muse already has a key. Replace it only if you lost it: Muse needs the new one.")
      } else {
        Text("When Muse asks for it, create a key and paste it on the secure page Muse links to. The key can add recipes but can't read your library.")
      }
    }
  }

  private var chatSection: some View {
    Section {
      HStack {
        TextField(text: $chatText, prompt: Text(verbatim: "cf98d13b-8249-…")) {
          Text("Chat ID")
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .fontDesign(.monospaced)
        PasteButton(payloadType: String.self) { strings in
          if let text = strings.first { chatText = text }
        }
        .labelStyle(.iconOnly)
        .buttonBorderShape(.capsule)
      }
      .onChange(of: chatText) { _, text in
        let id = MuseLink.chatID(in: text)
        MuseLink.chatID = id
        if let id, text != id.uuidString.lowercased() { chatText = id.uuidString.lowercased() }
      }
    } header: {
      StepHeader(number: 4, title: "Paste the side chat's ID")
    } footer: {
      if !chatText.isEmpty && MuseLink.chatID(in: chatText) == nil {
        Text("This isn't a chat ID.").foregroundStyle(.red)
      } else if !chatText.isEmpty {
        Label("Muse is set up. Links Recipes can't read open this side chat.", systemImage: "checkmark.circle.fill")
          .foregroundStyle(.green)
      } else {
        Text("Muse sends it once everything works. Links Recipes can't read will open this side chat.")
      }
    }
  }

  private func checkNotifications() async {
    notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
  }

  private func allowNotifications() async {
    _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    account.registerForPushNotifications()
    await checkNotifications()
  }

  private func checkKey() async {
    keyCheckFailed = false
    do {
      hasKey = try await account.api.hasMuseKey()
    } catch {
      keyCheckFailed = true
    }
  }

  private func createKey() {
    isWorking = true
    Task {
      do {
        newKey = try await account.api.createMuseKey()
        hasKey = true
      } catch {
        errorMessage = error.localizedDescription
      }
      isWorking = false
    }
  }
}

private struct StepHeader: View {
  let number: Int
  let title: LocalizedStringKey

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(number, format: .number)
        .font(.footnote.weight(.bold))
        .monospacedDigit()
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(.tint, in: .capsule)
        .accessibilityHidden(true)
      Text(title)
    }
    .accessibilityElement(children: .combine)
  }
}

struct CopyButton<Content: View>: View {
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
  NavigationStack { MuseSetupScreen() }
}
