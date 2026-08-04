import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../materials/app_data.dart';

/// 統一處理信箱 FCM token、官方信件 topic 與前景通知。
///
/// 使用者資料只由 AuthService 載入後呼叫 registerForUser，避免本服務
/// 再讀取一次 users/{uid}，也避免同一登入流程重複註冊兩次。
class MailNotificationService {
  static const String officialMailTopic = 'official_mail';
  static const String _channelId = 'near_mail';

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
        _channelId,
        '信箱通知',
        description: '私人信件、咖啡感謝信、交易所與官方信件通知',
        importance: Importance.high,
        playSound: true,
      );

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static StreamSubscription<String>? _tokenSubscription;
  static StreamSubscription<RemoteMessage>? _foregroundSubscription;

  static String? _currentToken;
  static String? _registeredUid;
  static bool _initialized = false;

  /// 必須在 Firebase.initializeApp() 後呼叫一次。
  static Future<void> initialize() async {
    if (_initialized) return;

    try {
      const initializationSettings = InitializationSettings(
        android: AndroidInitializationSettings('ic_notification_mail'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      await _localNotifications.initialize(
        settings: initializationSettings,
        onDidReceiveNotificationResponse: (_) {
          // 日後可在這裡處理點擊通知後開啟信箱。
        },
      );

      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_androidChannel);

      await _messaging.setAutoInitEnabled(true);

      // iOS 前景通知交由系統顯示。
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: false,
        sound: true,
      );

      _foregroundSubscription ??= FirebaseMessaging.onMessage.listen(
        _showForegroundNotification,
      );
      _tokenSubscription ??= _messaging.onTokenRefresh.listen(
        _handleTokenRefresh,
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('監聽 FCM token 更新失敗：$error');
        },
      );

      _initialized = true;
    } catch (error, stackTrace) {
      _initialized = false;
      debugPrint('信箱通知初始化失敗：$error\n$stackTrace');
    }
  }

  /// 登入／App 啟動時註冊裝置。
  static Future<bool> registerForUser({
    required String uid,
    required bool mailNotificationsEnabled,
    Iterable<String> knownTokens = const <String>[],
  }) async {
    _registeredUid = uid;

    try {
      if (!mailNotificationsEnabled) {
        await _safeUnsubscribeOfficialMailTopic();
        return true;
      }

      final permissionGranted = await _requestPermission();
      if (!permissionGranted) return false;

      final token = await _getFcmTokenWhenReady();
      if (token == null || token.isEmpty) return false;
      _currentToken = token;

      if (!knownTokens.contains(token)) {
        await _saveToken(uid, token);
      }

      await _messaging.subscribeToTopic(officialMailTopic);
      return true;
    } catch (error, stackTrace) {
      debugPrint('註冊信箱通知失敗：$error\n$stackTrace');
      return false;
    }
  }

  /// 設定頁切換信箱通知時同步 token 與官方信件 topic。
  static Future<bool> setMailNotificationsEnabled({
    required String uid,
    required bool enabled,
  }) async {
    _registeredUid = uid;

    try {
      if (!enabled) {
        await _safeUnsubscribeOfficialMailTopic();
        return true;
      }

      final permissionGranted = await _requestPermission();
      if (!permissionGranted) return false;

      final token = await _getFcmTokenWhenReady();
      if (token == null || token.isEmpty) return false;

      _currentToken = token;
      await _saveToken(uid, token);
      await _messaging.subscribeToTopic(officialMailTopic);
      return true;
    } catch (error, stackTrace) {
      debugPrint('切換信箱通知失敗：$error\n$stackTrace');
      return false;
    }
  }

  /// AuthService 在 signOut() 前呼叫。
  static Future<void> unregisterForUser(String uid) async {
    try {
      String? token = _currentToken;

      if (token == null && await _canUseFirebaseMessaging()) {
        try {
          token = await _messaging.getToken();
        } catch (error) {
          debugPrint('登出時讀取 FCM token 失敗：$error');
        }
      }

      await _safeUnsubscribeOfficialMailTopic();

      if (token != null && token.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'fcmTokens': FieldValue.arrayRemove([token]),
          if (_currentToken == token) 'fcmToken': FieldValue.delete(),
        }, SetOptions(merge: true));
      }

      await _safeDeleteToken();
    } catch (error, stackTrace) {
      debugPrint('登出時移除 FCM token 失敗：$error\n$stackTrace');
    } finally {
      _currentToken = null;
      _registeredUid = null;
    }
  }

  static Future<bool> _canUseFirebaseMessaging() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return true;

    try {
      final apnsToken = await _messaging.getAPNSToken();
      return apnsToken != null && apnsToken.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _safeUnsubscribeOfficialMailTopic() async {
    if (!await _canUseFirebaseMessaging()) return;

    try {
      await _messaging.unsubscribeFromTopic(officialMailTopic);
    } catch (error) {
      debugPrint('取消官方信件 topic 失敗：$error');
    }
  }

  static Future<void> _safeDeleteToken() async {
    if (!await _canUseFirebaseMessaging()) return;

    try {
      await _messaging.deleteToken();
    } catch (error) {
      debugPrint('失效本機 FCM token 失敗：$error');
    }
  }

  static Future<bool> _requestPermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final granted = await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      if (granted == false) return false;
    }

    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        announcement: false,
        badge: false,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (error) {
      debugPrint('要求通知權限失敗：$error');
      return false;
    }
  }

  /// iOS 取得通知權限後，APNs token 不一定在同一個事件迴圈立刻可用。
  /// 最多等待約 20 秒；若始終為 null，通常是原生簽章／Capability 問題，
  /// 而不是再重試 Firestore 或 Cloud Function 可以解決。
  static Future<String?> _getFcmTokenWhenReady() async {
    try {
      final settings = await _messaging.getNotificationSettings();
      debugPrint('通知授權狀態：${settings.authorizationStatus}');

      if (defaultTargetPlatform == TargetPlatform.iOS) {
        String? apnsToken;

        for (var attempt = 1; attempt <= 40; attempt++) {
          apnsToken = await _messaging.getAPNSToken();

          if (apnsToken != null && apnsToken.isNotEmpty) {
            debugPrint('APNs token 已取得');
            break;
          }

          if (attempt == 1 || attempt % 10 == 0) {
            debugPrint('等待 APNs token（$attempt/40）');
          }

          await Future<void>.delayed(const Duration(milliseconds: 500));
        }

        if (apnsToken == null || apnsToken.isEmpty) {
          debugPrint(
            '20 秒內仍無 APNs token；請檢查 Runner 的 Push Notifications、'
            'aps-environment entitlement、簽章 Team、Bundle ID、'
            'Firebase APNs Key，以及 Info.plist 是否停用 swizzling。',
          );
          return null;
        }
      }

      final fcmToken = await _messaging.getToken();
      debugPrint('FCM token：$fcmToken');
      return fcmToken;
    } catch (error, stackTrace) {
      debugPrint('FCM token 取得失敗：$error\n$stackTrace');
      return null;
    }
  }

  static Future<void> _saveToken(String uid, String token) async {
    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
      // 暫留舊欄位，等所有 Functions 都改用 fcmTokens 後再刪除。
      'fcmToken': token,
    }, SetOptions(merge: true));
  }

  static Future<void> _handleTokenRefresh(String token) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || token.isEmpty || _registeredUid != uid) return;

    try {
      _currentToken = token;

      final enabled = AppData.stationUser?.settings['mailNotification'] == true;
      if (!enabled) {
        await _safeUnsubscribeOfficialMailTopic();
        return;
      }

      await _saveToken(uid, token);
      await _messaging.subscribeToTopic(officialMailTopic);
    } catch (error, stackTrace) {
      debugPrint('更新 FCM token 失敗：$error\n$stackTrace');
    }
  }

  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    if (message.data['kind'] != 'mail') return;
    if (AppData.stationUser?.settings['mailNotification'] != true) return;

    // iOS 前景通知由 presentation options 顯示。
    if (defaultTargetPlatform != TargetPlatform.android) return;

    final notification = message.notification;
    if (notification == null) return;

    final id =
        (message.messageId ?? DateTime.now().microsecondsSinceEpoch).hashCode &
        0x7fffffff;

    try {
      await _localNotifications.show(
        id: id,
        title: notification.title,
        body: notification.body,
        payload: 'mail',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            '信箱通知',
            channelDescription: '私人信件、咖啡感謝信、交易所與官方信件通知',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            icon: 'ic_notification_mail',
          ),
        ),
      );
    } catch (error) {
      debugPrint('顯示前景信箱通知失敗：$error');
    }
  }
}
