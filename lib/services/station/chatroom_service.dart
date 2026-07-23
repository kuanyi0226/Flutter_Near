import 'package:cloud_firestore/cloud_firestore.dart';

import '../../classes/chat_message.dart';

class ChatroomService {
  final String stationId;
  final FirebaseFirestore _firestore;

  ChatroomService({required this.stationId, FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _messagesRef =>
      _firestore.collection('stations').doc(stationId).collection('messages');

  Future<void> createMessage({
    required String senderId,
    required String text,
    required String senderName,
    required String? senderImgUrl,
    String? senderTitle,
    String? senderAvatar,
  }) async {
    final now = DateTime.now();
    final messageId = now.toUtc().millisecondsSinceEpoch.toString();
    final docMessage = _messagesRef.doc(messageId);

    final message = ChatMessage(
      messageId: docMessage.id,
      text: text,
      senderId: senderId,
      senderName: senderName,
      senderImgUrl: senderImgUrl,
      senderTitle: senderTitle,
      senderAvatar: senderAvatar,
      sentTime: now,
    );

    await docMessage.set(message.toJson());
  }

  /// Sends one guardian token as a blessing.
  ///
  /// Firebase usage: one transaction read (sender user) and two writes
  /// (deduct inventory + create message).
  Future<void> createGuardianBlessing({
    required String senderId,
    required String senderName,
    required String? senderImgUrl,
    required String guardianId,
    required String tokenItemId,
    required String blessingText,
    String? senderTitle,
    String? senderAvatar,
  }) async {
    final userRef = _firestore.collection('users').doc(senderId);
    final now = DateTime.now();
    final messageId = now.toUtc().millisecondsSinceEpoch.toString();
    final messageRef = _messagesRef.doc(messageId);

    await _firestore.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      if (!userSnapshot.exists) {
        throw StateError('找不到使用者資料。');
      }

      final inventory = Map<String, dynamic>.from(
        userSnapshot.data()?['inventory'] as Map? ?? const <String, dynamic>{},
      );
      final tokenCount = (inventory[tokenItemId] as num?)?.toInt() ?? 0;
      if (tokenCount <= 0) {
        throw StateError('守護神信物不足。');
      }

      if (tokenCount == 1) {
        inventory.remove(tokenItemId);
      } else {
        inventory[tokenItemId] = tokenCount - 1;
      }

      transaction.update(userRef, {'inventory': inventory});
      transaction.set(messageRef, {
        'messageType': ChatMessage.guardianBlessingType,
        'text': '守護神祝福',
        'senderId': senderId,
        'senderName': senderName,
        'senderImgUrl': senderImgUrl,
        'senderTitle': senderTitle,
        'senderAvatar': senderAvatar,
        'guardianId': guardianId,
        'tokenItemId': tokenItemId,
        'blessingText': blessingText,
        'claimedBy': null,
        'sentTime': Timestamp.fromDate(now),
      });
    });
  }

  /// Claims a blessing once for the current user.
  ///
  /// Firebase usage: one transaction read (message) and two writes
  /// (single claimedBy value + arrayUnion history). The history document is not read.
  Future<void> claimGuardianBlessing({
    required String messageId,
    required String receiverId,
  }) async {
    final messageRef = _messagesRef.doc(messageId);
    final historyRef = _firestore
        .collection('users')
        .doc(receiverId)
        .collection('history')
        .doc('blessing_history');

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(messageRef);
      if (!snapshot.exists) {
        throw StateError('這則祝福已不存在。');
      }

      final data = snapshot.data() ?? const <String, dynamic>{};
      if (data['messageType'] != ChatMessage.guardianBlessingType) {
        throw StateError('這不是守護神祝福。');
      }

      final senderId = data['senderId'] as String? ?? '';
      if (senderId == receiverId) {
        throw StateError('不能收下自己送出的祝福。');
      }

      final claimedBy = data['claimedBy'] as String?;
      if (claimedBy != null && claimedBy.isNotEmpty) {
        if (claimedBy == receiverId) {
          throw StateError('你已經收下這份祝福。');
        }
        throw StateError('這份祝福已被其他過客收下。');
      }

      final now = Timestamp.now();
      final historyEntry = <String, dynamic>{
        'messageId': messageId,
        'stationId': stationId,
        'guardianId': data['guardianId'] as String? ?? '',
        'tokenItemId': data['tokenItemId'] as String? ?? '',
        'blessingText': data['blessingText'] as String? ?? '',
        'senderId': senderId,
        'senderName': data['senderName'] as String? ?? '過客',
        'claimedAt': now,
      };

      transaction.update(messageRef, {'claimedBy': receiverId});
      transaction.set(historyRef, {
        'blessings': FieldValue.arrayUnion(<Map<String, dynamic>>[
          historyEntry,
        ]),
        'updatedAt': now,
      }, SetOptions(merge: true));
    });
  }

  Stream<List<ChatMessage>> readMessages(int limit) {
    final twentyFourHoursAgo = DateTime.now().subtract(
      const Duration(hours: 24),
    );

    return _messagesRef
        .where(
          'sentTime',
          isGreaterThanOrEqualTo: Timestamp.fromDate(twentyFourHoursAgo),
        )
        .orderBy('sentTime', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => ChatMessage.fromJson(doc.data(), messageId: doc.id))
              .toList(growable: false),
        );
  }
}
