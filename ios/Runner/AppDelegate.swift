import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var platform: NativePlatform?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let notifications = UNUserNotificationCenter.current()
    notifications.delegate = self
    removeLegacyPrayerNotifications(from: notifications)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func removeLegacyPrayerNotifications(from center: UNUserNotificationCenter) {
    let cleanupKey = "prayer.removedLegacyNotifications"
    guard !UserDefaults.standard.bool(forKey: cleanupKey) else { return }
    Task { @MainActor in
      let prefix = "kanzul.prayer."
      let pending = await center.pendingNotificationRequests()
      center.removePendingNotificationRequests(withIdentifiers: pending
        .map(\.identifier).filter { $0.hasPrefix(prefix) })
      let delivered = await center.deliveredNotifications()
      center.removeDeliveredNotifications(withIdentifiers: delivered
        .map { $0.request.identifier }.filter { $0.hasPrefix(prefix) })
      UserDefaults.standard.set(true, forKey: cleanupKey)
    }
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    platform = NativePlatform(messenger: engineBridge.applicationRegistrar.messenger())
  }
}
