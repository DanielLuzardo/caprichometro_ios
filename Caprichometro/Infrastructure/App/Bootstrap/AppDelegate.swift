//
//  AppDelegate.swift
//  Caprichometro
//
//  Created by Danii on 23/10/2026.
//


import UIKit
import Firebase
import FirebaseAuth
import FirebaseCore
import FirebaseAppCheck
import UserNotifications
class AppDelegate: UIResponder, UIApplicationDelegate, UNUserNotificationCenterDelegate {

  let notificationRouter = CapriceNotificationRouter()

  var window: UIWindow?

  func application(_ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions:
    [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
    #if DEBUG
    if AccessibilityAuditScenario.requested != nil { return true }
    AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
    #else
    AppCheck.setAppCheckProviderFactory(CaprichometroAppCheckProviderFactory())
    #endif

    FirebaseApp.configure()
    UNUserNotificationCenter.current().delegate = self
    return true
  }

  func application(
    _ application: UIApplication,
    supportedInterfaceOrientationsFor window: UIWindow?
  ) -> UIInterfaceOrientationMask {
    .portrait
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse
  ) async {
    guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else {
      return
    }
    let userInfo = response.notification.request.content.userInfo
    guard let capriceID = userInfo["capriceID"] as? String else { return }
    let recipientUserID = userInfo["recipientUserID"] as? String
    await notificationRouter.open(
      capriceID: capriceID,
      recipientUserID: recipientUserID
    )
  }

  nonisolated func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    [.banner, .list, .sound]
  }
}
