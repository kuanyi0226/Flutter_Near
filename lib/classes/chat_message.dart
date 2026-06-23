import 'package:cloud_firestore/cloud_firestore.dart';

/// Model for a chat message stored in Firestore.
class ChatMessage {
  final String text;
  final String senderId;
  final String senderName;
  final String? senderImgUrl;
  final DateTime sentTime;
  final String? senderTitle;
  final String? senderAvatar;

  ChatMessage({
    required this.text,
    required this.senderId,
    required this.senderName,
    this.senderImgUrl,
    required this.sentTime,
    this.senderTitle,
    this.senderAvatar,
  });

  /// Converts Firestore JSON to ChatMessage object
  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      text: json['text'] ?? '',
      senderId: json['senderId'] ?? '',
      senderName: json['senderName'] ?? '',
      senderImgUrl: json['senderImgUrl'],
      sentTime: (json['sentTime'] as Timestamp).toDate(),
      senderTitle: json['senderTitle'],
      senderAvatar: json['senderAvatar'],
    );
  }

  /// Converts ChatMessage object to JSON for Firestore
  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'senderId': senderId,
      'senderName': senderName,
      'senderImgUrl': senderImgUrl,
      'sentTime': Timestamp.fromDate(sentTime),
      'senderTitle': senderTitle,
      'senderAvatar': senderAvatar,
    };
  }
}
