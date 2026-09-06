import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../materials/app_data.dart';
import 'crash_reporting_service.dart';
import 'official_mail_eligibility.dart';

/// 統一處理：
/// 1. FCM token 與官方信件 topic。
/// 2. App 外推播通知。
/// 3. 抽屜「有未讀信件」狀態的單例快取。
///
/// 未讀提醒不建立額外 Firestore stream：
/// - Drawer 第一次開啟時只做一次性讀取。
/// - 同一登入工作階段重複開關 Drawer 直接使用記憶體快取。
/// - MailboxPage 原本已有的 streams 會把結果同步回此服務，不增加讀取。
/// - App 從背景回來只會讓快取失效；直到 Drawer 再次開啟才讀取。
class NotificationService {
  static const String officialMailTopic = 'official_mail';
  static const String _channelId = 'near_mail';
  static const String _systemChannelId = 'near_system';
  static const String _systemNotificationFunctionName =
      'scheduleSystemNotification';

  /// 未讀狀態快取最長保留時間。
  ///
  /// 反覆開關 Drawer 不會重讀；超過此時間後，下一次開 Drawer 才重新檢查。
  static const Duration _unreadCacheDuration = Duration(minutes: 10);

  static const AndroidNotificationChannel _androidChannel =
      AndroidNotificationChannel(
        _channelId,
        '信箱通知',
        description: '私人信件、咖啡感謝信、交易所與官方信件通知',
        importance: Importance.high,
        playSound: true,
      );

  static const AndroidNotificationChannel _systemAndroidChannel =
      AndroidNotificationChannel(
        _systemChannelId,
        '系統通知',
        description: '採集、釀造、製作與其他系統任務完成提醒',
        importance: Importance.high,
        playSound: true,
      );

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  /// Drawer 只監聽這個本機 ValueNotifier，不會直接監聽 Firestore。
  static final ValueNotifier<bool> hasUnreadMail = ValueNotifier<bool>(false);

  static StreamSubscription<String>? _tokenSubscription;
  static StreamSubscription<RemoteMessage>? _foregroundSubscription;
  static StreamSubscription<RemoteMessage>? _messageOpenedSubscription;

  // 唯一一組未讀監聽。MailboxPage 開啟時會暫停，避免信箱內外重複監聽。
  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _privateUnreadSubscription;
  static StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _officialMailSubscription;

  static bool _watcherPausedForMailbox = false;
  static bool _privateHasUnread = false;
  static List<dynamic> _officialMailList = const <dynamic>[];
  static Timer? _officialActivationTimer;

  static String? _currentToken;
  static String? _registeredUid;
  static bool _initialized = false;

  static String? _unreadCacheUid;
  static DateTime? _unreadCacheLoadedAt;
  static Future<bool>? _unreadLoadFuture;

  // 每次本機未讀狀態被較新的事件改變時遞增。
  // 用來避免較早開始的 Firestore 查詢稍後回傳舊結果，覆蓋 FCM 更新。
  static int _unreadStateVersion = 0;

  static _MailLifecycleObserver? _lifecycleObserver;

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
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_systemAndroidChannel);

      await _messaging.setAutoInitEnabled(true);

      // 使用者已決定 App 內不顯示通知。
      // iOS 前景系統橫幅、聲音、badge 全部關閉。
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      // App 在前景收到信件時，不跳通知，只更新本機未讀標記。
      _foregroundSubscription ??= FirebaseMessaging.onMessage.listen(
        _handleForegroundMessage,
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('監聽前景 FCM 失敗：$error');
        },
      );

      // 使用者從背景通知點進 App 時，直接標示可能有未讀。
      _messageOpenedSubscription ??= FirebaseMessaging.onMessageOpenedApp
          .listen(
            _handleOpenedMessage,
            onError: (Object error, StackTrace stackTrace) {
              debugPrint('監聽通知點擊失敗：$error');
            },
          );

      _tokenSubscription ??= _messaging.onTokenRefresh.listen(
        _handleTokenRefresh,
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('監聽 FCM token 更新失敗：$error');
        },
      );

      _lifecycleObserver ??= _MailLifecycleObserver(
        onResumed: () {
          final uid =
              FirebaseAuth.instance.currentUser?.uid ??
              AppData.stationUser?.uid ??
              '';
          if (uid.isNotEmpty && !_watcherPausedForMailbox) {
            unawaited(startUnreadWatcher(uid));
          }
        },
      );
      WidgetsBinding.instance.addObserver(_lifecycleObserver!);

      _initialized = true;
    } catch (error, stackTrace) {
      _initialized = false;
      debugPrint('信箱通知初始化失敗：$error\n$stackTrace');
    }
  }

  /// 登入後啟動唯一一組未讀監聽。
  ///
  /// 這些 listener 是 service 單例，不會因反覆開關 Drawer 而累積。
  /// MailboxPage 開啟時會暫停，交由信箱頁原本的 streams 接手。
  static Future<void> startUnreadWatcher(String uid) async {
    if (uid.isEmpty || _watcherPausedForMailbox) return;

    if (_unreadCacheUid == uid &&
        _privateUnreadSubscription != null &&
        _officialMailSubscription != null) {
      return;
    }

    await _stopUnreadWatcherSubscriptions();

    _unreadCacheUid = uid;

    _privateUnreadSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('mailbox')
        .where('isRead', isEqualTo: false)
        .limit(1)
        .snapshots()
        .listen(
          (snapshot) {
            _privateHasUnread = snapshot.docs.isNotEmpty;
            _recomputeUnreadFromWatcher(uid);
          },
          onError: (Object error, StackTrace stackTrace) {
            debugPrint('監聽私人未讀信件失敗：$error');
          },
        );

    _officialMailSubscription = FirebaseFirestore.instance
        .collection('official')
        .doc('official_mail')
        .snapshots()
        .listen(
          (snapshot) {
            _officialMailList =
                snapshot.data()?['list'] as List? ?? const <dynamic>[];
            _recomputeUnreadFromWatcher(uid);
          },
          onError: (Object error, StackTrace stackTrace) {
            debugPrint('監聽官方信件失敗：$error');
          },
        );
  }

  /// 進入 MailboxPage 時呼叫，避免 service 與頁面同時監聽相同資料。
  static Future<void> pauseUnreadWatcherForMailbox() async {
    _watcherPausedForMailbox = true;
    await _stopUnreadWatcherSubscriptions();
  }

  /// 離開 MailboxPage 時呼叫，恢復唯一的 service 未讀監聽。
  static Future<void> resumeUnreadWatcherAfterMailbox() async {
    _watcherPausedForMailbox = false;

    final uid =
        FirebaseAuth.instance.currentUser?.uid ??
        AppData.stationUser?.uid ??
        '';

    if (uid.isNotEmpty) {
      await startUnreadWatcher(uid);
    }
  }

  static Future<void> _stopUnreadWatcherSubscriptions() async {
    await _privateUnreadSubscription?.cancel();
    await _officialMailSubscription?.cancel();
    _officialActivationTimer?.cancel();

    _privateUnreadSubscription = null;
    _officialMailSubscription = null;
    _officialActivationTimer = null;
  }

  static void _recomputeUnreadFromWatcher(String uid) {
    if (_unreadCacheUid != uid || _watcherPausedForMailbox) return;

    _officialActivationTimer?.cancel();
    _officialActivationTimer = null;

    final now = DateTime.now();
    final currentUser = FirebaseAuth.instance.currentUser;
    final registeredAt = currentUser?.metadata.creationTime;
    final currentEmail = currentUser?.email;
    DateTime? nextActivationAt;

    final hasOfficialUnread = _officialMailList.reversed.take(100).any((
      rawMail,
    ) {
      if (rawMail is! Map) return false;

      final id = rawMail['id'];
      if (id is! String || id.isEmpty) return false;

      final rawSendAt = rawMail['createAt'] ?? rawMail['createdAt'];
      if (rawSendAt is! Timestamp) return false;

      final sendAt = rawSendAt.toDate();
      if (sendAt.isAfter(now)) {
        if (nextActivationAt == null || sendAt.isBefore(nextActivationAt!)) {
          nextActivationAt = sendAt;
        }
        return false;
      }

      final mail = Map<String, dynamic>.from(rawMail);
      if (!OfficialMailEligibility.isAvailable(
        mail: mail,
        uid: uid,
        email: currentEmail,
        registeredAt: registeredAt,
        now: now,
      )) {
        return false;
      }

      final readBy = <String>{
        ...((rawMail['readBy'] as List?) ?? const <dynamic>[])
            .whereType<String>(),
      };
      final deletedBy = <String>{
        ...((rawMail['deletedBy'] as List?) ?? const <dynamic>[])
            .whereType<String>(),
      };

      return !readBy.contains(uid) && !deletedBy.contains(uid);
    });

    if (nextActivationAt != null) {
      final delay = nextActivationAt!.difference(DateTime.now());
      _officialActivationTimer = Timer(
        delay.isNegative
            ? Duration.zero
            : delay + const Duration(milliseconds: 80),
        () => _recomputeUnreadFromWatcher(uid),
      );
    }

    setUnreadStatusFromMailbox(
      uid: uid,
      hasUnread: _privateHasUnread || hasOfficialUnread,
    );
  }

  /// Drawer 呼叫此方法取得未讀狀態。
  ///
  /// 不建立 listener；同一 uid 且快取未過期時完全不讀 Firestore。
  static Future<bool> ensureUnreadMailStatus({
    required String uid,
    bool forceRefresh = false,
  }) async {
    if (uid.isEmpty) {
      clearUnreadState();
      return false;
    }

    // 只確保 singleton watcher 存在；不因 Drawer rebuild 重新讀取。
    await startUnreadWatcher(uid);
    return hasUnreadMail.value;
  }

  /// MailboxPage 使用自己原有的 streams 算出結果後呼叫。
  ///
  /// 此方法只更新記憶體，不會讀寫 Firestore。
  static void setUnreadStatusFromMailbox({
    required String uid,
    required bool hasUnread,
  }) {
    if (uid.isEmpty) return;

    _unreadCacheUid = uid;
    _unreadCacheLoadedAt = DateTime.now();
    _unreadStateVersion++;

    if (hasUnreadMail.value != hasUnread) {
      hasUnreadMail.value = hasUnread;
    }
  }

  /// 新信件 FCM 抵達時直接將本機標記設為未讀，不需要再查 Firestore。
  static void markHasUnreadMail() {
    _unreadStateVersion++;
    _unreadCacheLoadedAt = DateTime.now();

    if (!hasUnreadMail.value) {
      hasUnreadMail.value = true;
    }
  }

  /// App 從背景回來時僅讓快取失效，不立即產生 Firestore 讀取。
  static void invalidateUnreadCache() {
    _unreadCacheLoadedAt = null;
  }

  static void clearUnreadState() {
    _officialActivationTimer?.cancel();
    _officialActivationTimer = null;
    _unreadStateVersion++;
    _unreadCacheUid = null;
    _unreadCacheLoadedAt = null;
    _unreadLoadFuture = null;

    if (hasUnreadMail.value) {
      hasUnreadMail.value = false;
    }
  }

  static bool _isMailMessage(RemoteMessage message) {
    final kind = message.data['kind']?.toString();

    // Near Cloud Functions 會帶 kind=mail。
    // notification payload 沒帶 kind 時也視為可能的信件通知。
    return kind == null || kind.isEmpty || kind == 'mail';
  }

  static bool _isSystemMessage(RemoteMessage message) =>
      message.data['kind']?.toString() == 'system';

  static void _handleForegroundMessage(RemoteMessage message) {
    if (_isSystemMessage(message)) {
      unawaited(_showForegroundSystemNotification(message));
      return;
    }

    if (!_isMailMessage(message)) {
      debugPrint('忽略非信件前景訊息：kind=${message.data['kind']}');
      return;
    }

    debugPrint(
      '前景收到新信件，更新 Drawer 未讀標記：'
      'messageId=${message.messageId}',
    );

    // 不顯示 App 內通知，只更新 Drawer 的未讀提示。
    markHasUnreadMail();
  }

  static Future<void> _showForegroundSystemNotification(
    RemoteMessage message,
  ) async {
    final notification = message.notification;
    if (notification == null) return;

    try {
      await _localNotifications.show(
        id:
            (message.messageId?.hashCode ??
                DateTime.now().millisecondsSinceEpoch) &
            0x7fffffff,
        title: notification.title,
        body: notification.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            _systemChannelId,
            '系統通知',
            channelDescription: '採集、釀造、製作與其他系統任務完成提醒',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        payload: message.data['notificationType']?.toString(),
      );
    } catch (error, stackTrace) {
      debugPrint('顯示前景系統通知失敗：$error\n$stackTrace');
    }
  }

  static void _handleOpenedMessage(RemoteMessage message) {
    if (!_isMailMessage(message)) return;

    markHasUnreadMail();
    invalidateUnreadCache();
  }

  /// 建立一筆只推送到目前使用者裝置的系統排程通知。
  ///
  /// 通知類型、內容與時間全部由呼叫端提供，方便其他功能共用。
  /// 此方法不建立 App 信箱資料；排程失敗也不會回滾已開始的遊戲任務。
  static Future<bool> scheduleSystemNotification({
    required String notificationType,
    required String title,
    required String body,
    required DateTime scheduledAt,
    FirebaseFunctions? functions,
  }) async {
    final normalizedType = notificationType.trim();
    final normalizedTitle = title.trim();
    final normalizedBody = body.trim();
    if (normalizedType.isEmpty ||
        normalizedTitle.isEmpty ||
        normalizedBody.isEmpty) {
      return false;
    }

    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null || !await _ensureSystemNotificationToken(uid)) {
        return false;
      }

      final callable = (functions ?? FirebaseFunctions.instance).httpsCallable(
        _systemNotificationFunctionName,
      );
      await CrashReportingService.runBoundary(
        feature: 'notification',
        operation: 'schedule_system_notification',
        shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
        action: () => callable.call<Map<String, dynamic>>(<String, dynamic>{
          'notificationType': normalizedType,
          'title': normalizedTitle,
          'body': normalizedBody,
          'scheduledAtMs': scheduledAt.toUtc().millisecondsSinceEpoch,
        }),
      );
      return true;
    } catch (error, stackTrace) {
      debugPrint('建立系統通知排程失敗：$error\n$stackTrace');
      return false;
    }
  }

  static Future<bool> _ensureSystemNotificationToken(String uid) async {
    if (_registeredUid == uid && _currentToken?.isNotEmpty == true) {
      return true;
    }
    if (!await _canUseFirebaseMessaging()) return false;

    final settings = await _messaging.getNotificationSettings();
    final authorized =
        settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional;
    if (!authorized) return false;

    final token = await _getFcmTokenWhenReady();
    if (token == null || token.isEmpty) return false;

    _registeredUid = uid;
    _currentToken = token;
    await _saveToken(uid, token);
    return true;
  }

  /// 登入／App 啟動時註冊裝置。
  static Future<bool> registerForUser({
    required String uid,
    required bool mailNotificationsEnabled,
    Iterable<String> knownTokens = const <String>[],
  }) async {
    _registeredUid = uid;

    if (_unreadCacheUid != uid) {
      clearUnreadState();
      _unreadCacheUid = uid;
    }

    // 未讀監聽與通知開關無關；即使使用者關閉推播，
    // Drawer 仍應即時顯示信箱未讀狀態。
    unawaited(startUnreadWatcher(uid));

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
      await _stopUnreadWatcherSubscriptions();
      _watcherPausedForMailbox = false;
      _currentToken = null;
      _registeredUid = null;
      clearUnreadState();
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
          debugPrint('20 秒內仍無 APNs token');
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
      // 暫留舊欄位，讓舊版 Function 仍可推播。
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
}

class _MailLifecycleObserver extends WidgetsBindingObserver {
  final VoidCallback onResumed;

  _MailLifecycleObserver({required this.onResumed});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onResumed();
    }
  }
}
