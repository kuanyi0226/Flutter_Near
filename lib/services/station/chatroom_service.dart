import 'package:cloud_firestore/cloud_firestore.dart';
import '../../classes/chat_message.dart';

/// Service handling Firestore operations for a specific station's chat room.
class ChatroomService {
  final String stationId;

  ChatroomService({required this.stationId});

  /// Creates a new message in Firestore
  Future<void> createMessage({
    required String senderId,
    required String text,
    required String senderName,
    required String? senderImgUrl,
    String? senderTitle,
    String? senderAvatar, // 🌟 新增參數
  }) async {
    final now = DateTime.now();

    final String messageId = now.toUtc().millisecondsSinceEpoch.toString();

    final docMessage = FirebaseFirestore.instance
        .collection('stations')
        .doc(stationId)
        .collection('messages')
        .doc(messageId);

    final message = ChatMessage(
      text: text,
      senderId: senderId,
      senderName: senderName,
      senderImgUrl: senderImgUrl,
      senderTitle: senderTitle,
      senderAvatar: senderAvatar,
      sentTime: now,
    );

    // Write data to Firebase
    await docMessage.set(message.toJson());
  }

  /// Reads messages from Firestore in real-time
  Stream<List<ChatMessage>> readMessages(int limit) {
    // 計算 24 小時前的時間點
    final DateTime twentyFourHoursAgo = DateTime.now().subtract(
      const Duration(hours: 24),
    );

    return FirebaseFirestore.instance
        .collection('stations')
        .doc(stationId)
        .collection('messages')
        // 限制：只抓取送出時間 >= 24小時前的訊息
        .where(
          'sentTime',
          isGreaterThanOrEqualTo: Timestamp.fromDate(twentyFourHoursAgo),
        )
        .orderBy('sentTime', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => ChatMessage.fromJson(doc.data()))
              .toList(),
        );
  }
}
