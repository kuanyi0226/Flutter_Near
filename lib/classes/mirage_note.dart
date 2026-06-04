// lib/classes/mirage_note.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class MirageNote {
  final String id;
  final String stationId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime timestamp;
  final bool
  showOnCover; // Determines if the sender's name is visible before opening

  MirageNote({
    required this.id,
    required this.stationId,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.timestamp,
    required this.showOnCover,
  });

  /// Factory constructor to create a MirageNote from Firestore data
  factory MirageNote.fromJson(Map<String, dynamic> json, String docId) {
    return MirageNote(
      id: docId,
      stationId: json['stationId'] ?? '',
      senderId: json['senderId'] ?? '',
      senderName: json['senderName'] ?? '神秘人',
      content: json['content'] ?? '',
      timestamp: (json['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      showOnCover: json['showOnCover'] ?? false,
    );
  }

  /// Converts the MirageNote instance to a Map for Firestore
  Map<String, dynamic> toJson() {
    return {
      'stationId': stationId,
      'senderId': senderId,
      'senderName': senderName,
      'content': content,
      'timestamp': FieldValue.serverTimestamp(),
      'showOnCover': showOnCover,
    };
  }
}
