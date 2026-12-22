//
//  AppDelegate.swift
//  Recipes
//

import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    AccountManager.shared.registerForPushNotifications()
    return true
  }

  func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    Task { await AccountManager.shared.didRegister(deviceToken: deviceToken) }
  }

  func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    AccountManager.shared.didFailToRegister(error)
  }

  /// Imports in the background as the notification arrives. CloudKit pushes also end up here.
  func application(
    _ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]
  ) async -> UIBackgroundFetchResult {
    guard userInfo["inboxId"] != nil else { return .noData }
    return await RecipeInbox.shared.importPending() ? .newData : .noData
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .sound]
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
  ) async {
    let userInfo = response.notification.request.content.userInfo
    if userInfo["mealPlan"] != nil { return AppRouter.shared.openMeal() }
    guard let id = (userInfo["inboxId"] as? String).flatMap(UUID.init(uuidString:)) else { return }
    await RecipeInbox.shared.openRecipe(inboxID: id)
  }
}
