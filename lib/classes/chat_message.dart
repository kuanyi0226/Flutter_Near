import 'package:cloud_firestore/cloud_firestore.dart';

/// Model for a chat message stored in Firestore.
class ChatMessage {
  static const String textType = 'text';
  static const String guardianBlessingType = 'guardian_blessing';
  static const String collectableType = 'collectable';
  static const String feastType = 'feast';

  final String messageId;
  final String messageType;
  final String text;
  final String senderId;
  final String senderName;
  final String? senderImgUrl;
  final DateTime sentTime;
  final String? senderTitle;
  final String? senderAvatar;
  final String? senderBadge;

  /// Guardian blessing fields. Null for normal chat messages.
  final String? guardianId;
  final String? tokenItemId;
  final String? blessingText;
  final String? claimedBy;

  /// 收藏品與星釀宴會共用的收藏品 key，例如 [collectable]brew_xxx。
  final String? collectableKey;

  /// 保留展示當下的 artifact 快照；即使之後舉行宴會刪除 artifact，舊訊息仍可顯示。
  final Map<String, dynamic>? collectableData;
  final DateTime? feastEndsAt;
  final List<String> cheeredBy;
  final int cheerCount;

  const ChatMessage({
    this.messageId = '',
    this.messageType = textType,
    required this.text,
    required this.senderId,
    required this.senderName,
    this.senderImgUrl,
    required this.sentTime,
    this.senderTitle,
    this.senderAvatar,
    this.senderBadge,
    this.guardianId,
    this.tokenItemId,
    this.blessingText,
    this.claimedBy,
    this.collectableKey,
    this.collectableData,
    this.feastEndsAt,
    this.cheeredBy = const <String>[],
    this.cheerCount = 0,
  });

  bool get isGuardianBlessing => messageType == guardianBlessingType;

  bool get isCollectable => messageType == collectableType;

  bool get isFeast => messageType == feastType;

  bool get isClaimed => claimedBy != null && claimedBy!.isNotEmpty;

  bool isClaimedBy(String? uid) =>
      uid != null && uid.isNotEmpty && claimedBy == uid;

  bool isCheeredBy(String? uid) =>
      uid != null && uid.isNotEmpty && cheeredBy.contains(uid);

  factory ChatMessage.fromJson(
    Map<String, dynamic> json, {
    String messageId = '',
  }) {
    final rawSentTime = json['sentTime'];
    final sentTime = rawSentTime is Timestamp
        ? rawSentTime.toDate()
        : DateTime.now();

    final rawClaimedBy = json['claimedBy'];
    final claimedBy = rawClaimedBy is String && rawClaimedBy.isNotEmpty
        ? rawClaimedBy
        : null;

    final rawFeastEndsAt = json['feastEndsAt'];
    final feastEndsAt = rawFeastEndsAt is Timestamp
        ? rawFeastEndsAt.toDate()
        : rawFeastEndsAt is String
        ? DateTime.tryParse(rawFeastEndsAt)?.toLocal()
        : null;

    final rawCheeredBy = json['cheeredBy'];
    final cheeredBy = rawCheeredBy is List
        ? rawCheeredBy.whereType<String>().toList(growable: false)
        : const <String>[];
    final rawCollectableData = json['collectableData'];
    final collectableData = rawCollectableData is Map
        ? Map<String, dynamic>.from(rawCollectableData)
        : null;

    return ChatMessage(
      messageId: messageId,
      messageType: json['messageType'] as String? ?? textType,
      text: json['text'] as String? ?? '',
      senderId: json['senderId'] as String? ?? '',
      senderName: json['senderName'] as String? ?? '',
      senderImgUrl: json['senderImgUrl'] as String?,
      sentTime: sentTime,
      senderTitle: json['senderTitle'] as String?,
      senderAvatar: json['senderAvatar'] as String?,
      senderBadge: json['senderBadge'] as String?,
      guardianId: json['guardianId'] as String?,
      tokenItemId: json['tokenItemId'] as String?,
      blessingText: json['blessingText'] as String?,
      claimedBy: claimedBy,
      collectableKey: json['collectableKey'] as String?,
      collectableData: collectableData,
      feastEndsAt: feastEndsAt,
      cheeredBy: cheeredBy,
      cheerCount: (json['cheerCount'] as num?)?.toInt() ?? cheeredBy.length,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'messageType': messageType,
      'text': text,
      'senderId': senderId,
      'senderName': senderName,
      'senderImgUrl': senderImgUrl,
      'sentTime': Timestamp.fromDate(sentTime),
      'senderTitle': senderTitle,
      'senderAvatar': senderAvatar,
      'senderBadge': senderBadge,
      if (guardianId != null) 'guardianId': guardianId,
      if (tokenItemId != null) 'tokenItemId': tokenItemId,
      if (blessingText != null) 'blessingText': blessingText,
      if (isGuardianBlessing) 'claimedBy': claimedBy,
      if (collectableKey != null) 'collectableKey': collectableKey,
      if (collectableData != null) 'collectableData': collectableData,
      if (feastEndsAt != null) 'feastEndsAt': Timestamp.fromDate(feastEndsAt!),
    };
  }
}

/// Mutable state of the single feast currently associated with a station.
///
/// The feast message remains an immutable event record. Live countdown,
/// cheer count, and per-user cheer state are stored in
/// `station_status/status.chat_room_feast` instead.
class ChatRoomFeastStatus {
  final String messageId;
  final String senderId;
  final String senderName;
  final String? collectableKey;
  final String? brewColorHex;
  final DateTime startedAt;
  final DateTime endTime;
  final int cheerCount;
  final List<String> cheeredBy;

  const ChatRoomFeastStatus({
    required this.messageId,
    required this.senderId,
    required this.senderName,
    required this.collectableKey,
    required this.brewColorHex,
    required this.startedAt,
    required this.endTime,
    required this.cheerCount,
    required this.cheeredBy,
  });

  bool get isActive => endTime.isAfter(DateTime.now());

  bool isCheeredBy(String? uid) =>
      uid != null && uid.isNotEmpty && cheeredBy.contains(uid);

  static ChatRoomFeastStatus? tryParse(Map<String, dynamic>? raw) {
    if (raw == null) return null;

    final messageId = raw['messageId']?.toString() ?? '';
    final senderId = raw['senderId']?.toString() ?? '';
    final senderName = raw['senderName']?.toString() ?? '';
    final startedAt = _parseDate(raw['startedAt']);
    final endTime = _parseDate(raw['endTime']);
    if (messageId.isEmpty || startedAt == null || endTime == null) {
      return null;
    }

    final rawCheeredBy = raw['cheeredBy'];
    final cheeredBy = rawCheeredBy is List
        ? rawCheeredBy.whereType<String>().toList(growable: false)
        : const <String>[];

    return ChatRoomFeastStatus(
      messageId: messageId,
      senderId: senderId,
      senderName: senderName,
      collectableKey: raw['collectableKey']?.toString(),
      brewColorHex: raw['brewColorHex']?.toString(),
      startedAt: startedAt,
      endTime: endTime,
      cheerCount: (raw['cheerCount'] as num?)?.toInt() ?? cheeredBy.length,
      cheeredBy: cheeredBy,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'messageId': messageId,
    'senderId': senderId,
    'senderName': senderName,
    if (collectableKey != null) 'collectableKey': collectableKey,
    if (brewColorHex != null) 'brewColorHex': brewColorHex,
    'startedAt': Timestamp.fromDate(startedAt),
    'endTime': Timestamp.fromDate(endTime),
    'cheerCount': cheerCount,
    'cheeredBy': cheeredBy,
  };

  static DateTime? _parseDate(Object? raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is String) return DateTime.tryParse(raw)?.toLocal();
    return null;
  }
}
