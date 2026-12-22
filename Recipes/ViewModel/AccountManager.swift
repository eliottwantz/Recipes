//
//  AccountManager.swift
//  Recipes
//

import Foundation
import UIKit
import UserNotifications
import os

/// The signed-in session, and this device's registration for push notifications.
@MainActor @Observable
final class AccountManager {
  static let shared = AccountManager()

  private(set) var isSignedIn: Bool
  /// This device's push token, once Apple has given one. Shown on the debug screen.
  private(set) var deviceToken: String?
  /// Whether the server knows this device: `nil` until it has been tried.
  private(set) var pushRegistration: Result<Void, any Error>?

  private init() {
    isSignedIn = SecureStorage.get(.sessionToken) != nil
  }

  var api: RecipesAPI {
    RecipesAPI(token: SecureStorage.get(.sessionToken))
  }

  func signIn(identityToken: Data) async throws {
    let token = try await RecipesAPI().signIn(
      identityToken: String(decoding: identityToken, as: UTF8.self))
    try SecureStorage.save(token, for: .sessionToken)
    isSignedIn = true

    _ = try? await UNUserNotificationCenter.current()
      .requestAuthorization(options: [.alert, .sound])
    registerForPushNotifications()
    await RecipeInbox.shared.importPending()
  }

  func signOut() async throws {
    do {
      try await api.signOut(deviceToken: deviceToken)
    } catch RecipesAPI.APIError.unauthorized {
      // The session is already gone on the server.
    }
    endSession()
  }

  func deleteAccount() async throws {
    try await api.deleteAccount()
    endSession()
  }

  /// Forgets the session on this device only.
  func endSession() {
    try? SecureStorage.delete(.sessionToken)
    isSignedIn = false
    UIApplication.shared.unregisterForRemoteNotifications()
  }

  // MARK: - Push notifications

  /// Apple asks apps to do this on every launch, because the device token can change.
  func registerForPushNotifications() {
    guard isSignedIn else { return }
    UIApplication.shared.registerForRemoteNotifications()
  }

  func didRegister(deviceToken data: Data) async {
    let token = data.map { String(format: "%02x", $0) }.joined()
    deviceToken = token
    guard isSignedIn else { return }
    do {
      try await api.registerDevice(token: token, environment: Self.pushEnvironment)
      pushRegistration = .success(())
    } catch {
      pushRegistration = .failure(error)
      logger.error("Could not register for push notifications: \(error.localizedDescription)")
    }
  }

  func didFailToRegister(_ error: any Error) {
    pushRegistration = .failure(error)
    logger.error("Push registration failed: \(error.localizedDescription)")
  }

  /// Development-signed builds (including ad hoc Release ones) embed a profile naming their
  /// environment. TestFlight and App Store builds have none and always use production.
  static let pushEnvironment: RecipesAPI.PushEnvironment = {
    #if targetEnvironment(simulator)
      return .development
    #else
      guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
        let data = try? Data(contentsOf: url),
        let start = data.range(of: Data("<plist".utf8)),
        let end = data.range(of: Data("</plist>".utf8)),
        let profile = try? PropertyListSerialization.propertyList(
          from: data[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
        let entitlements = profile["Entitlements"] as? [String: Any]
      else { return .production }
      return entitlements["aps-environment"] as? String == "development" ? .development : .production
    #endif
  }()
}

private let logger = Logger(subsystem: Constants.bundleID, category: "AccountManager")
