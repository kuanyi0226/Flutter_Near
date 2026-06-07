// lib/services/auth_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:near/classes/station_user.dart';
import '../materials/app_data.dart';
import 'dart:typed_data';
import 'package:intl/intl.dart';

class AuthService {
  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get _userCol =>
      _db.collection('users');

  /// Internal method: Load from Firestore or create a new user document
  static Future<StationUser> _loadOrCreateUserInfo({
    required User firebaseUser,
    String? userName,
    String? imgUrl,
  }) async {
    final uid = firebaseUser.uid;
    final docRef = _userCol.doc(uid);
    final snap = await docRef.get();

    if (snap.exists) {
      // User exists, load data and update AppData
      final data = snap.data()!;
      final info = StationUser.fromJson(data);
      AppData.stationUser = info;
      return info;
    } else {
      // New user, create default data
      final defaultName = userName ?? '匿名用戶';

      final info = StationUser(
        uid: uid,
        userName: defaultName,
        imgUrl: null,
        coin: 0,
      );

      await docRef.set(info.toJson());
      AppData.stationUser = info;
      return info;
    }
  }

  /// Sign up with Email and Password
  static Future<StationUser> signUpWithEmail({
    required String email,
    required String password,
    required String userName,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    final user = cred.user!;
    await user.updateDisplayName(userName);

    return _loadOrCreateUserInfo(firebaseUser: user, userName: userName);
  }

  /// Sign in with Email and Password
  static Future<StationUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
    return _loadOrCreateUserInfo(firebaseUser: cred.user!);
  }

  /// Sign in with Google (Enforce name as "匿名用戶" per requirements)
  static Future<StationUser> signInWithGoogle() async {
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
      userName: '匿名用戶', // ⬅️ 強制設定為匿名用戶
      imgUrl: user
          .photoURL, // Optional: You can keep their Google avatar or set to null
    );
  }

  /// Load user info when the app starts if already authenticated
  static Future<StationUser?> loadCurrentUserInfo() async {
    final user = _auth.currentUser;
    if (user == null) return null;

    final doc = await _userCol.doc(user.uid).get();
    if (!doc.exists) return null;

    final info = StationUser.fromJson(doc.data()!);
    AppData.stationUser = info;
    return info;
  }

  /// Send password reset email
  static Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  /// Sign out
  static Future<void> signOut() async {
    AppData.stationUser = null;
    await GoogleSignIn().signOut();
    await _auth.signOut();
  }

  /// 更新使用者暱稱
  static Future<void> updateUserName(String newName) async {
    final user = AppData.stationUser;
    if (user == null) return;

    // 1. 更新 Firestore
    await _userCol.doc(user.uid).update({'userName': newName});

    // 2. 更新本地 AppData
    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: newName, // 更新為新暱稱
      imgUrl: user.imgUrl,
      coin: user.coin,
    );
  }

  /// 上傳並更新使用者大頭貼
  static Future<void> updateProfileImage(Uint8List imageBytes) async {
    final user = AppData.stationUser;
    if (user == null) return;

    // 1. 設定 Firebase Storage 路徑: storage/userImg/{uid}.jpg
    final storageRef = FirebaseStorage.instance.ref().child(
      'userImg/${user.uid}.jpg',
    );

    // 2. 上傳 byte 資料並指定格式為 image/jpeg
    final uploadTask = await storageRef.putData(
      imageBytes,
      SettableMetadata(contentType: 'image/jpeg'),
    );

    // 3. 取得公開下載網址
    final downloadUrl = await uploadTask.ref.getDownloadURL();

    // 4. 更新 Firestore 的 imgUrl
    await _userCol.doc(user.uid).update({'imgUrl': downloadUrl});

    // 5. 更新本地 AppData
    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: downloadUrl, // 更新為新圖片網址
      coin: user.coin,
    );
  }

  /// Increments the user's station coin balance in Firestore and local AppData
  static Future<int> incrementUserCoin({int amount = 1}) async {
    final user = AppData.stationUser;
    if (user == null) return 0;

    try {
      // 1. Update Firestore securely using FieldValue.increment
      await _userCol.doc(user.uid).update({
        'coin': FieldValue.increment(amount),
      });

      // 2. Update local AppData state to immediately reflect on the UI
      AppData.stationUser = StationUser(
        uid: user.uid,
        userName: user.userName,
        imgUrl: user.imgUrl,
        coin: user.coin + amount,
      );
      return AppData.stationUser!.coin;
    } catch (e) {
      print('Error incrementing coin: $e');
      rethrow;
    }
  }

  /// Buy 10 paint drops using 1 station coin. Uses Transaction for safety.
  static Future<int> buyPaintDrops() async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('使用者未登入');

    final docRef = _userCol.doc(user.uid);
    int newCoinBalance = 0; // Variable to store the new balance

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(docRef);
      if (!snapshot.exists) throw Exception('找不到使用者資料');

      final currentCoin = snapshot.data()?['coin'] ?? 0;
      if (currentCoin < 1) {
        throw Exception('站緣幣不足！快去餵食光精靈吧'); // Ensure they have at least 1 coin
      }

      newCoinBalance = currentCoin - 1; // Calculate the remaining coins

      // Deduct 1 coin, add 10 paint drops atomically
      transaction.update(docRef, {
        'coin': FieldValue.increment(-1),
        'paintDrops': FieldValue.increment(10),
      });
    });

    // Update local AppData cache
    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: user.imgUrl,
      coin: newCoinBalance,
    );

    return newCoinBalance; // Return the new balance to UI
  }

  /// Consume 1 paid paint drop
  static Future<void> consumePaintDrop() async {
    final user = AppData.stationUser;
    if (user == null) return;

    // Securely decrement by 1 in background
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

    // Read official check-in document
    DocumentSnapshot info = await _db
        .collection('official')
        .doc('daily_check_in')
        .get();

    try {
      // Try to get today's array
      List<dynamic> todaysUsers = info.get(formattedDate);

      if (todaysUsers.contains(user.uid) == false) {
        todaysUsers.add(user.uid);

        // 1. Update official list
        await _db.collection('official').doc('daily_check_in').update({
          formattedDate: todaysUsers,
        });

        // 2. Increment user coins (+3)
        await _db.collection('users').doc(user.uid).update({
          'coin': FieldValue.increment(AppData.CheckInCoin),
        });

        isNewlyCheckedIn = true;
      }
    } catch (e) {
      // Today's field doesn't exist yet (first user of the day)
      List<dynamic> todaysUsers = [user.uid];

      await _db.collection('official').doc('daily_check_in').set({
        formattedDate: todaysUsers,
      }, SetOptions(merge: true));

      await _db.collection('users').doc(user.uid).update({
        'coin': FieldValue.increment(3),
      });

      isNewlyCheckedIn = true;
    }

    // CRITICAL FIX: Always save today's date to local memory
    // regardless of whether they just checked in or had already checked in.
    // This ensures the button stays hidden across drawer rebuilds.
    AppData.checkinDate = formattedDate;

    return isNewlyCheckedIn;
  }
}
