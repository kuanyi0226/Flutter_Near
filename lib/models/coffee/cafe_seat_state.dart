import 'package:cloud_firestore/cloud_firestore.dart';

class CafeSeatState {
  final String seatId;
  final String uid;
  final String userName;
  final String? avatarId;
  final String? avatarUrl;
  final String menuItemId;
  final String menuItemName;
  final DateTime? occupiedAt;
  final DateTime? expiresAt;
  final String? lastAction;
  final DateTime? actionAt;

  const CafeSeatState({
    required this.seatId,
    required this.uid,
    required this.userName,
    required this.menuItemId,
    required this.menuItemName,
    this.avatarId,
    this.avatarUrl,
    this.occupiedAt,
    this.expiresAt,
    this.lastAction,
    this.actionAt,
  });

  factory CafeSeatState.fromMap(String seatId, Object? raw) {
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : const <String, dynamic>{};
    return CafeSeatState(
      seatId: seatId,
      uid: data['uid'] is String ? data['uid'] as String : '',
      userName:
          data['userName'] is String && (data['userName'] as String).isNotEmpty
          ? data['userName'] as String
          : '過客',
      avatarId: data['avatarId'] is String ? data['avatarId'] as String : null,
      avatarUrl: data['avatarUrl'] is String
          ? data['avatarUrl'] as String
          : null,
      menuItemId: data['menuItemId'] is String
          ? data['menuItemId'] as String
          : '',
      menuItemName: data['menuItemName'] is String
          ? data['menuItemName'] as String
          : '未知餐點',
      occupiedAt: _dateFrom(data['occupiedAt']),
      expiresAt: _dateFrom(data['expiresAt']),
      lastAction: data['lastAction'] is String
          ? data['lastAction'] as String
          : null,
      actionAt: _dateFrom(data['actionAt']),
    );
  }

  bool isExpiredAt(DateTime now) =>
      uid.isEmpty || expiresAt == null || !expiresAt!.isAfter(now);

  bool isActiveAt(DateTime now) => !isExpiredAt(now);

  bool actionIsNewerThan(DateTime? handledAt) =>
      actionAt != null && (handledAt == null || actionAt!.isAfter(handledAt));

  static DateTime? _dateFrom(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}
