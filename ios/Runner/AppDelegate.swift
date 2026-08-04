import Flutter
import UIKit
import FirebaseMessaging

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [
      UIApplication.LaunchOptionsKey: Any
    ]?
  ) -> Bool {
    // 明確向 APNs 註冊遠端通知。
    application.registerForRemoteNotifications()

    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  func didInitializeImplicitFlutterEngine(
    _ engineBridge: FlutterImplicitEngineBridge
  ) {
    GeneratedPluginRegistrant.register(
      with: engineBridge.pluginRegistry
    )
  }

  /// Apple 成功回傳 APNs Device Token。
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    let tokenString = deviceToken.map {
      String(format: "%02.2hhx", $0)
    }.joined()

    print("✅ APNs 原生註冊成功")
    print("✅ APNs Device Token：\(tokenString)")

    // 明確將 APNs token 交給 Firebase Messaging。
    // 即使 Firebase method swizzling 已開啟，這樣也能確保 token 正確傳入。
    Messaging.messaging().apnsToken = deviceToken

    super.application(
      application,
      didRegisterForRemoteNotificationsWithDeviceToken: deviceToken
    )
  }

  /// Apple APNs 註冊失敗時，輸出真正的原生錯誤。
  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    print("❌ APNs 原生註冊失敗")
    print("❌ APNs 錯誤：\(error.localizedDescription)")
    print("❌ APNs 完整錯誤：\(error)")

    super.application(
      application,
      didFailToRegisterForRemoteNotificationsWithError: error
    )
  }
}