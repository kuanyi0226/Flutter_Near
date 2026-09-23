import AVFoundation
import FirebaseMessaging
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioSessionChannel: FlutterMethodChannel?
  private var diaryCameraEnvironmentChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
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

    if let diaryRegistrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "NearDiaryCamera"
    ) {
      let diaryCameraChannel = FlutterMethodChannel(
        name: "tw.near.social/diary_camera",
        binaryMessenger: diaryRegistrar.messenger()
      )
      diaryCameraChannel.setMethodCallHandler { call, result in
        guard call.method == "isSimulator" else {
          result(FlutterMethodNotImplemented)
          return
        }
        #if targetEnvironment(simulator)
        result(true)
        #else
        result(false)
        #endif
      }
      diaryCameraEnvironmentChannel = diaryCameraChannel
    }

    guard
      let registrar = engineBridge.pluginRegistry.registrar(
        forPlugin: "NearAudioSession"
      )
    else { return }

    let channel = FlutterMethodChannel(
      name: "tw.near.social/audio_session",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "prepareMusicPlayback" else {
        result(FlutterMethodNotImplemented)
        return
      }

      let arguments = call.arguments as? [String: Any]
      let requestedRate =
        (arguments?["sampleRate"] as? NSNumber)?.doubleValue
        ?? 44_100
      let requestedBufferFrames =
        (arguments?["bufferSize"] as? NSNumber)?.doubleValue ?? 1_024
      let session = AVAudioSession.sharedInstance()

      do {
        try session.setCategory(
          .playback,
          mode: .default,
          options: [.allowBluetoothA2DP, .allowAirPlay]
        )
        try session.setPreferredSampleRate(requestedRate)
        try session.setPreferredIOBufferDuration(
          requestedBufferFrames / requestedRate
        )
        try session.setActive(true)
        result(nil)
      } catch {
        result(
          FlutterError(
            code: "audio_session_setup_failed",
            message: error.localizedDescription,
            details: nil
          )
        )
      }
    }
    audioSessionChannel = channel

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
