import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';

/// 官方信件的收件資格判斷。
///
/// 新信件以 [registeredBefore] 控制註冊截止時間；舊信件缺少此欄位時，
/// 仍沿用 createAt／createdAt 作為截止時間，保持既有資料相容。
class OfficialMailEligibility {
  OfficialMailEligibility._();

  static DateTime? sendAt(Map<String, dynamic> mail) {
    final value = mail['createAt'] ?? mail['createdAt'];
    return value is Timestamp ? value.toDate() : null;
  }

  static DateTime? registeredBefore(Map<String, dynamic> mail) {
    final value = mail['registeredBefore'];
    return value is Timestamp ? value.toDate() : sendAt(mail);
  }

  static bool isAvailable({
    required Map<String, dynamic> mail,
    required String uid,
    required String? email,
    required DateTime? registeredAt,
    required DateTime now,
  }) {
    final mailSendAt = sendAt(mail);
    if (mailSendAt == null || mailSendAt.isAfter(now)) return false;

    final deadline = registeredBefore(mail);
    if (deadline == null) return false;
    if (registeredAt != null && registeredAt.isAfter(deadline)) return false;

    final deliveryMode = mail['deliveryMode'] as String? ?? 'global';
    if (deliveryMode != 'specified') return true;

    final hashes = <String>{
      ...((mail['recipientHashes'] as List?) ?? const <dynamic>[])
          .whereType<String>(),
    };
    if (hashes.isEmpty) return false;

    if (uid.isNotEmpty && hashes.contains(hashUid(uid))) return true;
    final normalizedEmail = email?.trim().toLowerCase() ?? '';
    return normalizedEmail.isNotEmpty &&
        hashes.contains(hashEmail(normalizedEmail));
  }

  static String hashUid(String uid) => _hashIdentity('uid', uid.trim());

  static String hashEmail(String email) =>
      _hashIdentity('email', email.trim().toLowerCase());

  static String _hashIdentity(String type, String value) {
    return sha256.convert(utf8.encode('$type:$value')).toString();
  }
}
