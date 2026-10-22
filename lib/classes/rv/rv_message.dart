import 'package:cloud_firestore/cloud_firestore.dart';

class RVMessage {
  final String id;
  final String actorUid;
  final String actorName;
  final String text;
  final DateTime at;

  const RVMessage({
    required this.id,
    required this.actorUid,
    required this.actorName,
    required this.text,
    required this.at,
  });

  static RVMessage? fromMap(Map<String, dynamic> map) {
    final id = map['id'];
    final actorUid = map['actorUid'];
    final text = map['text'];
    final at = _date(map['at']);
    if (id is! String ||
        id.isEmpty ||
        actorUid is! String ||
        actorUid.isEmpty ||
        text is! String ||
        text.trim().isEmpty ||
        at == null) {
      return null;
    }
    final rawName = map['actorName'];
    return RVMessage(
      id: id,
      actorUid: actorUid,
      actorName: rawName is String && rawName.trim().isNotEmpty
          ? rawName.trim()
          : '旅人',
      text: text.trim(),
      at: at,
    );
  }

  static DateTime? _date(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is Map) {
      final map = Map<Object?, Object?>.from(value);
      final seconds = map['_seconds'] ?? map['seconds'];
      final nanoseconds = map['_nanoseconds'] ?? map['nanoseconds'] ?? 0;
      if (seconds is num && nanoseconds is num) {
        return DateTime.fromMillisecondsSinceEpoch(
          seconds.toInt() * 1000 + nanoseconds.toInt() ~/ 1000000,
          isUtc: true,
        );
      }
    }
    return null;
  }
}
