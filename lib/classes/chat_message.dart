import 'package:cloud_firestore/cloud_firestore.dart';

/// Model for a chat message stored in Firestore.
class ChatMessage {
  static const String textType = 'text';
  static const String guardianBlessingType = 'guardian_blessing';

  final String messageId;
  final String messageType;
  final String text;
  final String senderId;
  final String senderName;
  final String? senderImgUrl;
  final DateTime sentTime;
  final String? senderTitle;
  final String? senderAvatar;

  /// Guardian blessing fields. Null for normal chat messages.
  final String? guardianId;
  final String? tokenItemId;
  final String? blessingText;
  final String? claimedBy;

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
    this.guardianId,
    this.tokenItemId,
    this.blessingText,
    this.claimedBy,
  });

  bool get isGuardianBlessing => messageType == guardianBlessingType;

  bool get isClaimed => claimedBy != null && claimedBy!.isNotEmpty;

  bool isClaimedBy(String? uid) =>
      uid != null && uid.isNotEmpty && claimedBy == uid;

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
      guardianId: json['guardianId'] as String?,
      tokenItemId: json['tokenItemId'] as String?,
      blessingText: json['blessingText'] as String?,
      claimedBy: claimedBy,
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
      if (guardianId != null) 'guardianId': guardianId,
      if (tokenItemId != null) 'tokenItemId': tokenItemId,
      if (blessingText != null) 'blessingText': blessingText,
      if (isGuardianBlessing) 'claimedBy': claimedBy,
    };
  }
}
