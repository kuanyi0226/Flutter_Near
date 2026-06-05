// lib/classes/mirage_note.dart

import 'package:cloud_firestore/cloud_firestore.dart';

class MirageNote {
  final String id;
  final String stationId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime timestamp;
  final bool showOnCover;
  final bool isMascot;
  final List<int>? totemPixels;

  MirageNote({
    required this.id,
    required this.stationId,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.timestamp,
    required this.showOnCover,
    this.isMascot = false,
    this.totemPixels,
  });

  factory MirageNote.fromJson(Map<String, dynamic> json, String docId) {
    // 🛡️ 無敵解析法：剝除所有多餘的字串符號，確保只剩下純粹的色碼數字
    List<int>? parsedPixels;
    if (json['totemPixels'] != null) {
      parsedPixels = (json['totemPixels'] as List).map((e) {
        if (e is num) return e.toInt();
        if (e is String) {
          String s = e.trim();

          // 情況 1：剝除 Flutter 預設的 "Color(0xff...)" 格式
          if (s.startsWith('Color(') && s.endsWith(')')) {
            s = s.substring(6, s.length - 1);
          }
          // 情況 2：處理 # 開頭
          if (s.startsWith('#')) {
            s = s.substring(1);
            if (s.length == 6) s = 'FF$s'; // 補齊 Alpha 色版
            return int.tryParse(s, radix: 16) ?? 0;
          }
          // 情況 3：處理 0x 開頭的十六進位
          if (s.startsWith('0x') || s.startsWith('0X')) {
            return int.tryParse(s.substring(2), radix: 16) ?? 0;
          }

          // 情況 4：純數字
          return int.tryParse(s) ?? 0;
        }
        return 0; // 若上述全失敗，回傳 0 (透明)
      }).toList();
    }

    return MirageNote(
      id: docId,
      stationId: json['stationId'] ?? '',
      senderId: json['senderId'] ?? '',
      senderName: json['senderName'] ?? '神秘人',
      content: json['content'] ?? '',
      timestamp: (json['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      showOnCover: json['showOnCover'] ?? false,
      isMascot: json['isMascot'] ?? false,
      totemPixels: parsedPixels, // 帶入解析完畢的純淨陣列
    );
  }

  Map<String, dynamic> toJson() {
    final data = {
      'stationId': stationId,
      'senderId': senderId,
      'senderName': senderName,
      'content': content,
      'timestamp': FieldValue.serverTimestamp(),
      'showOnCover': showOnCover,
      'isMascot': isMascot,
    };

    if (totemPixels != null) {
      data['totemPixels'] = totemPixels!;
    }
    return data;
  }
}
