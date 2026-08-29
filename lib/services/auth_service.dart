// lib/services/auth_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:near/classes/station_user.dart';
import '../materials/app_data.dart';
import '../materials/inventory_dictionary.dart';
import 'crash_reporting_service.dart';
import 'mail_notification_service.dart';
import 'package:intl/intl.dart';
import 'dart:math' as math;

class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // 只存在目前 App 執行期間；不寫入 Firestore。
  // 當 users/{uid} 原本不存在、並由本次登入流程建立時設為 true。
  static bool _shouldShowNewUserTutorial = false;

  /// 讀取並立即清除新手教學狀態，確保同一次註冊只播放一次。
  static bool consumeNewUserTutorialFlag() {
    final value = _shouldShowNewUserTutorial;
    _shouldShowNewUserTutorial = false;
    return value;
  }

  static CollectionReference<Map<String, dynamic>> get _userCol =>
      _db.collection('users');

  static DocumentReference<Map<String, dynamic>> _guardianListRef(String uid) =>
      _userCol.doc(uid).collection('guardian').doc('guardian_list');

  static List<String> _readGuardianIds(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    return List<String>.from(
      snapshot.data()?['guardian_ids'] as List? ?? const <String>[],
    );
  }

  /// Internal method: Load from Firestore or create a new user document
  static Future<StationUser> _loadOrCreateUserInfo({
    required User firebaseUser,
    String? userName,
    String? imgUrl,
  }) async {
    final uid = firebaseUser.uid;
    final docRef = _userCol.doc(uid);

    final snapshots = await Future.wait([
      docRef.get(),
      _guardianListRef(uid).get(),
    ]);
    final snap = snapshots[0];
    final guardianSnapshot = snapshots[1];
    final guardianIds = _readGuardianIds(guardianSnapshot);

    if (snap.exists) {
      // User exists, load data and update AppData
      final data = snap.data()!;

      // 舊帳號惰性遷移；所有缺漏只合併成一次 Firestore update。
      final migration = <String, dynamic>{};

      if (!data.containsKey('callSign')) {
        final newCallSign = math.Random()
            .nextInt(10000)
            .toString()
            .padLeft(4, '0');
        data['callSign'] = newCallSign;
        migration['callSign'] = newCallSign;
      }

      final settings = Map<String, dynamic>.from(
        data['settings'] as Map? ?? const <String, dynamic>{},
      );
      final legacyNotification = Map<String, dynamic>.from(
        data['notification'] as Map? ?? const <String, dynamic>{},
      );

      if (!settings.containsKey('mailNotification')) {
        settings['mailNotification'] =
            legacyNotification['mail'] == true ||
            settings['mail_notification'] == true;
        migration['settings'] = settings;
      }

      // 完成遷移後刪除舊 notification 欄位，避免兩套來源並存。
      if (data.containsKey('notification')) {
        migration['notification'] = FieldValue.delete();
      }

      data['settings'] = settings;
      data.remove('notification');

      if (migration.isNotEmpty) {
        await docRef.update(migration);
      }

      data['guardian_ids'] = guardianIds;

      final info = StationUser.fromJson(data);
      AppData.stationUser = info;
      await _updateFcmToken(uid, data);
      return info;
    } else {
      // Firestore 尚無 users/{uid}，代表這次登入初始化了全新使用者。
      _shouldShowNewUserTutorial = true;

      // New user, create default data
      final defaultName = userName ?? '匿名用戶';

      // 🌟 為新註冊玩家生成專屬呼號
      final String newCallSign = math.Random()
          .nextInt(10000)
          .toString()
          .padLeft(4, '0');

      final defaultSettings = <String, dynamic>{
        // App 內預設開啟；iOS/Android 系統權限仍必須由使用者允許。
        'mailNotification': true,
        'bgmMuted': false,
      };

      final info = StationUser(
        uid: uid,
        userName: defaultName,
        imgUrl: null,
        coin: 0,
        old_world_gold: 0,
        settings: defaultSettings,
        guardian_ids: const <String>[],
      );

      // 🌟 確保寫入 Firestore 時包含 callSign 欄位
      final Map<String, dynamic> payload = info.toJson();
      payload['callSign'] = newCallSign;

      await docRef.set(payload);
      AppData.stationUser = info;
      await _updateFcmToken(uid, payload);
      return info;
    }
  }

  /// Sign up with Email and Password
  static Future<StationUser> signUpWithEmail({
    required String email,
    required String password,
    required String userName,
  }) async {
    // Email 註冊在 Firebase Auth 建立帳號成功前就先標記為「註冊流程」。
    // createUserWithEmailAndPassword 成功時 authStateChanges 會立刻觸發 AuthPage，
    // 如果等到 Firestore users/{uid} 建立後才設 flag，AuthPage 可能已經先消耗掉 false。
    _shouldShowNewUserTutorial = true;

    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = cred.user!;
      await user.updateDisplayName(userName);

      return _loadOrCreateUserInfo(firebaseUser: user, userName: userName);
    } catch (_) {
      // 註冊失敗時不能把下一次普通登入誤判為新手。
      _shouldShowNewUserTutorial = false;
      rethrow;
    }
  }

  /// Sign in with Email and Password
  static Future<StationUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    // 一般登入先清掉舊的暫存狀態；只有 Firestore user 不存在時，
    // _loadOrCreateUserInfo 才會重新標記為新手。
    _shouldShowNewUserTutorial = false;

    final cred = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return _loadOrCreateUserInfo(firebaseUser: cred.user!);
  }

  /// Sign in with Google (Enforce name as "匿名用戶" per requirements)
  static Future<StationUser> signInWithGoogle() async {
    // Google 同時負責登入與註冊：先視為一般登入，若 users/{uid} 不存在，
    // _loadOrCreateUserInfo 會在建立 Firestore user 時改成 true。
    _shouldShowNewUserTutorial = false;

    final googleUser = await GoogleSignIn().signIn();
    if (googleUser == null) {
      throw Exception('Google Sign-In canceled');
    }

    final googleAuth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      idToken: googleAuth.idToken,
      accessToken: googleAuth.accessToken,
    );

    final cred = await _auth.signInWithCredential(credential);
    final user = cred.user!;

    return _loadOrCreateUserInfo(
      firebaseUser: user,
      userName: '匿名用戶',
      imgUrl: user.photoURL,
    );
  }

  /// Load user info when the app starts if already authenticated
  static Future<StationUser?> loadCurrentUserInfo() async {
    // 這裡不能清除 _shouldShowNewUserTutorial。
    // Email createUser 成功後 AuthPage 可能會立刻呼叫此方法；若在這裡歸零，
    // 就會造成 Email 註冊沒有新手教學、Google 首次登入卻正常的競態問題。
    final user = _auth.currentUser;
    if (user == null) return null;

    final snapshots = await Future.wait([
      _userCol.doc(user.uid).get(),
      _guardianListRef(user.uid).get(),
    ]);
    final doc = snapshots[0];
    final guardianSnapshot = snapshots[1];

    if (!doc.exists) return null;

    final data = doc.data()!;
    data['guardian_ids'] = _readGuardianIds(guardianSnapshot);

    // 舊帳號惰性遷移；只做一次合併 update。
    final migration = <String, dynamic>{};

    if (!data.containsKey('callSign')) {
      final newCallSign = math.Random()
          .nextInt(10000)
          .toString()
          .padLeft(4, '0');
      data['callSign'] = newCallSign;
      migration['callSign'] = newCallSign;
    }

    final settings = Map<String, dynamic>.from(
      data['settings'] as Map? ?? const <String, dynamic>{},
    );
    final legacyNotification = Map<String, dynamic>.from(
      data['notification'] as Map? ?? const <String, dynamic>{},
    );

    if (!settings.containsKey('mailNotification')) {
      settings['mailNotification'] =
          legacyNotification['mail'] == true ||
          settings['mail_notification'] == true;
      migration['settings'] = settings;
    }

    if (data.containsKey('notification')) {
      migration['notification'] = FieldValue.delete();
    }

    data['settings'] = settings;
    data.remove('notification');

    if (migration.isNotEmpty) {
      await _userCol.doc(user.uid).update(migration);
    }

    final info = StationUser.fromJson(data);
    AppData.stationUser = info;
    await _updateFcmToken(user.uid, data);
    return info;
  }

  /// Send password reset email
  static Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  /// Sign out
  static Future<void> signOut() async {
    _shouldShowNewUserTutorial = false;

    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      await MailNotificationService.unregisterForUser(uid);
    }
    AppData.stationUser = null;
    await GoogleSignIn().signOut();
    await _auth.signOut();
  }

  /// 永久刪除目前帳號。
  ///
  /// Flutter 端只負責重新驗證身分，實際刪除由 Cloud Function 使用
  /// Admin SDK 執行，以便遞迴刪除 users/{uid} 下的所有子集合。
  static Future<void> deleteCurrentAccount({String? password}) async {
    final firebaseUser = _auth.currentUser;
    if (firebaseUser == null) {
      throw FirebaseAuthException(
        code: 'user-not-found',
        message: '目前沒有已登入的使用者',
      );
    }

    await _reauthenticateForAccountDeletion(firebaseUser, password: password);

    await MailNotificationService.unregisterForUser(firebaseUser.uid);

    final callable = FirebaseFunctions.instance.httpsCallable(
      'deleteCurrentAccount',
    );
    await CrashReportingService.runBoundary(
      feature: 'account',
      operation: 'delete_current_account_function',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () => callable.call<void>(),
    );

    AppData.stationUser = null;

    try {
      await GoogleSignIn().signOut();
    } catch (_) {
      // 非 Google 帳號可安全忽略。
    }

    // 後端已刪除 Auth 帳號；這裡仍清除本機 Firebase Auth 狀態。
    await _auth.signOut();
  }

  static Future<void> _reauthenticateForAccountDeletion(
    User firebaseUser, {
    String? password,
  }) async {
    final providerIds = firebaseUser.providerData
        .map((provider) => provider.providerId)
        .toSet();

    if (providerIds.contains(EmailAuthProvider.PROVIDER_ID)) {
      final email = firebaseUser.email;
      if (email == null || email.isEmpty) {
        throw FirebaseAuthException(
          code: 'missing-email',
          message: '找不到此帳號的 Email',
        );
      }
      if (password == null || password.isEmpty) {
        throw FirebaseAuthException(
          code: 'missing-password',
          message: '請輸入目前密碼以確認刪除帳號',
        );
      }

      final credential = EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      await firebaseUser.reauthenticateWithCredential(credential);
      return;
    }

    if (providerIds.contains(GoogleAuthProvider.PROVIDER_ID)) {
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        throw FirebaseAuthException(
          code: 'reauthentication-cancelled',
          message: '已取消 Google 身分驗證',
        );
      }

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
        accessToken: googleAuth.accessToken,
      );
      await firebaseUser.reauthenticateWithCredential(credential);
      return;
    }

    // 其他登入供應商仍交由 Firebase 嘗試刪除；若登入時間過久，
    // Firebase 會回傳 requires-recent-login。
  }

  /// 更新使用者暱稱
  static Future<void> updateUserName(String newName) async {
    final user = AppData.stationUser;
    if (user == null) return;

    // 1. 更新 Firestore
    await _userCol.doc(user.uid).update({'userName': newName});

    // 2. 更新本地 AppData
    AppData.stationUser = user.copyWith(userName: newName);
  }

  /// 上傳並更新使用者大頭貼
  static Future<void> updateProfileImage(Uint8List imageBytes) async {
    final user = AppData.stationUser;
    if (user == null) return;

    await CrashReportingService.runBoundary(
      feature: 'profile',
      operation: 'upload_profile_image',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      action: () async {
        final storageRef = FirebaseStorage.instance.ref().child(
          'userImg/${user.uid}.jpg',
        );

        final uploadTask = await storageRef.putData(
          imageBytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );

        final downloadUrl = await uploadTask.ref.getDownloadURL();

        await _userCol.doc(user.uid).update({'imgUrl': downloadUrl});

        AppData.stationUser = user.copyWith(imgUrl: downloadUrl);
      },
    );
  }

  /// Increments the user's station coin balance in Firestore and local AppData
  static Future<int> incrementUserCoin({int amount = 1}) async {
    final user = AppData.stationUser;
    if (user == null) return 0;

    try {
      await _userCol.doc(user.uid).update({
        'coin': FieldValue.increment(amount),
      });

      AppData.stationUser = user.copyWith(coin: user.coin + amount);
      return AppData.stationUser!.coin;
    } catch (e, stackTrace) {
      debugPrint('Error incrementing coin: $e');
      await CrashReportingService.recordCaughtError(
        e,
        stackTrace,
        feature: 'economy',
        operation: 'increment_coin',
      );
      rethrow;
    }
  }

  static Future<int> loadPaintDrops() async {
    final user = AppData.stationUser;
    if (user == null) return 0;
    final snapshot = await _userCol.doc(user.uid).get();
    return (snapshot.data()?['paintDrops'] as num?)?.toInt() ?? 0;
  }

  static Future<int> loadPaintBottleCount() async {
    final user = AppData.stationUser;
    if (user == null) return 0;
    final snapshot = await _userCol.doc(user.uid).get();
    final inventory = snapshot.data()?['inventory'];
    if (inventory is! Map) return 0;
    return (inventory['[item]paint_bottle'] as num?)?.toInt() ?? 0;
  }

  /// 批量使用顏料瓶兌換顏料；扣除與增加在同一筆 transaction 完成。
  static Future<({int remainingBottles, int paintDrops})>
  exchangePaintBottleForDrops({required int quantity}) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('使用者未登入');
    if (quantity < 1) throw Exception('兌換數量必須至少為 1');

    final docRef = _userCol.doc(user.uid);
    const itemId = '[item]paint_bottle';
    final item = InventoryDictionary.get(itemId);
    var remainingBottles = 0;
    var paintDrops = 0;

    final transactionFuture = _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) throw Exception('找不到使用者資料');

      final data = snapshot.data()!;
      final inventory = Map<String, dynamic>.from(
        data['inventory'] as Map? ?? const {},
      );
      final currentBottles = (inventory[itemId] as num?)?.toInt() ?? 0;
      if (currentBottles < quantity) {
        throw Exception('${item.nameZh}不足');
      }
      remainingBottles = currentBottles - quantity;
      inventory[itemId] = remainingBottles;
      paintDrops = ((data['paintDrops'] as num?)?.toInt() ?? 0) + quantity * 10;
      // 完整替換 inventory；不要使用 SetOptions(merge: true)，避免舊 key 殘留。
      transaction.update(docRef, {
        'inventory': inventory,
        'paintDrops': paintDrops,
      });
    });
    await CrashReportingService.trackBoundaryFuture(
      feature: 'economy',
      operation: 'exchange_paint_bottle_transaction',
      shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
      future: transactionFuture,
    );

    return (remainingBottles: remainingBottles, paintDrops: paintDrops);
  }

  /// Consume 1 paid paint drop
  static Future<void> consumePaintDrop() async {
    final user = AppData.stationUser;
    if (user == null) return;

    await _userCol.doc(user.uid).update({
      'paintDrops': FieldValue.increment(-1),
    });
  }

  static Future<bool> performDailyCheckIn() async {
    bool isNewlyCheckedIn = false;
    final user = AppData.stationUser;

    if (user == null) return false;

    DateTime now = DateTime.now();
    String formattedDate = DateFormat('yyyyMMdd').format(now);

    DocumentSnapshot info = await _db
        .collection('official')
        .doc('daily_check_in')
        .get();

    try {
      List<dynamic> todaysUsers = info.get(formattedDate);

      if (todaysUsers.contains(user.uid) == false) {
        todaysUsers.add(user.uid);

        await _db.collection('official').doc('daily_check_in').update({
          formattedDate: todaysUsers,
        });

        await _db.collection('users').doc(user.uid).update({
          'coin': FieldValue.increment(AppData.CheckInCoin),
        });

        isNewlyCheckedIn = true;
      }
    } catch (e) {
      List<dynamic> todaysUsers = [user.uid];

      await _db.collection('official').doc('daily_check_in').set({
        formattedDate: todaysUsers,
      }, SetOptions(merge: true));

      await _db.collection('users').doc(user.uid).update({
        'coin': FieldValue.increment(3),
      });

      isNewlyCheckedIn = true;
    }

    AppData.checkinDate = formattedDate;
    return isNewlyCheckedIn;
  }

  // Firebase Cloud Messaging
  static Future<void> _updateFcmToken(
    String uid,
    Map<String, dynamic> userData,
  ) async {
    try {
      final settings = Map<String, dynamic>.from(
        userData['settings'] as Map? ?? const <String, dynamic>{},
      );
      final knownTokens = <String>{
        ...((userData['fcmTokens'] as List?) ?? const <dynamic>[])
            .whereType<String>(),
        if (userData['fcmToken'] is String) userData['fcmToken'] as String,
      };
      await MailNotificationService.registerForUser(
        uid: uid,
        mailNotificationsEnabled: settings['mailNotification'] == true,
        knownTokens: knownTokens,
      );
    } catch (e, stackTrace) {
      debugPrint('FCM Token 獲取失敗: $e');
      await CrashReportingService.recordCaughtError(
        e,
        stackTrace,
        feature: 'notifications',
        operation: 'register_fcm_token',
      );
    }
  }
}
