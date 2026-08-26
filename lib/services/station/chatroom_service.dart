import 'package:cloud_firestore/cloud_firestore.dart';

import '../../classes/artifact.dart';
import '../../classes/chat_message.dart';

class ChatroomService {
  final String stationId;
  final FirebaseFirestore _firestore;

  ChatroomService({required this.stationId, FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _messagesRef =>
      _firestore.collection('stations').doc(stationId).collection('messages');

  DocumentReference<Map<String, dynamic>> get _stationStatusRef => _firestore
      .collection('stations')
      .doc(stationId)
      .collection('station_status')
      .doc('status');

  String _timestampMessageId(DateTime value) =>
      value.toUtc().millisecondsSinceEpoch.toString();

  Stream<ChatRoomFeastStatus?> streamChatRoomFeast() =>
      _stationStatusRef.snapshots().map((snapshot) {
        final raw = snapshot.data()?['chat_room_feast'];
        return raw is Map
            ? ChatRoomFeastStatus.tryParse(Map<String, dynamic>.from(raw))
            : null;
      });

  Future<void> createMessage({
    required String senderId,
    required String text,
    required String senderName,
    required String? senderImgUrl,
    String? senderTitle,
    String? senderAvatar,
    String? senderBadge,
  }) async {
    final now = DateTime.now();
    final messageId = _timestampMessageId(now);
    final docMessage = _messagesRef.doc(messageId);

    final message = ChatMessage(
      messageId: docMessage.id,
      text: text,
      senderId: senderId,
      senderName: senderName,
      senderImgUrl: senderImgUrl,
      senderTitle: senderTitle,
      senderAvatar: senderAvatar,
      senderBadge: senderBadge,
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
    String? senderBadge,
  }) async {
    final userRef = _firestore.collection('users').doc(senderId);
    final now = DateTime.now();
    final messageId = _timestampMessageId(now);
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
        'senderBadge': senderBadge,
        'guardianId': guardianId,
        'tokenItemId': tokenItemId,
        'blessingText': blessingText,
        'claimedBy': null,
        'sentTime': Timestamp.fromDate(now),
      });
    });
  }

  Future<void> createCollectableMessage({
    required String senderId,
    required String senderName,
    required String? senderImgUrl,
    required String collectableKey,
    required CraftedArtifact artifact,
    String? senderTitle,
    String? senderAvatar,
    String? senderBadge,
  }) async {
    final userRef = _firestore.collection('users').doc(senderId);
    final now = DateTime.now();
    final messageRef = _messagesRef.doc(_timestampMessageId(now));

    await _firestore.runTransaction((transaction) async {
      final userSnapshot = await transaction.get(userRef);
      final inventory = Map<String, dynamic>.from(
        userSnapshot.data()?['inventory'] as Map? ?? const <String, dynamic>{},
      );
      if (((inventory[collectableKey] as num?)?.toInt() ?? 0) <= 0) {
        throw StateError('這件收藏品已不在你的收藏中。');
      }

      transaction.set(
        messageRef,
        ChatMessage(
          messageId: messageRef.id,
          messageType: ChatMessage.collectableType,
          text: '$senderName分享了一個收藏品',
          senderId: senderId,
          senderName: senderName,
          senderImgUrl: senderImgUrl,
          senderTitle: senderTitle,
          senderAvatar: senderAvatar,
          senderBadge: senderBadge,
          sentTime: now,
          collectableKey: collectableKey,
          collectableData: artifact.toCacheMap(),
        ).toJson(),
      );
    });
  }

  /// 原子完成：驗證持有、複製 artifact 到訊息、刪除 artifact、移除 inventory。
  /// 本地 SQLite cache 由呼叫端在 transaction 成功後清除。
  Future<CraftedArtifact> createFeast({
    required String senderId,
    required String senderName,
    required String? senderImgUrl,
    required String collectableKey,
    String? senderTitle,
    String? senderAvatar,
    String? senderBadge,
  }) async {
    final userRef = _firestore.collection('users').doc(senderId);
    final now = DateTime.now();
    final messageRef = _messagesRef.doc(_timestampMessageId(now));
    late CraftedArtifact artifact;

    await _firestore.runTransaction((transaction) async {
      final statusSnapshot = await transaction.get(_stationStatusRef);
      final rawFeast = statusSnapshot.data()?['chat_room_feast'];
      final currentFeast = rawFeast is Map
          ? ChatRoomFeastStatus.tryParse(Map<String, dynamic>.from(rawFeast))
          : null;
      if (currentFeast != null && currentFeast.endTime.isAfter(now)) {
        throw StateError('等待目前的宴會結束才能舉辦');
      }

      final userSnapshot = await transaction.get(userRef);
      final collectableRef = CollectableRef.parse(collectableKey);
      if (collectableRef.craftType != 'brew' ||
          collectableRef.artifactId == null) {
        throw StateError('只有釀造酒可以舉行星釀宴會。');
      }

      final artifactRef = _firestore
          .collection('artifacts')
          .doc(collectableRef.artifactId);
      final artifactSnapshot = await transaction.get(artifactRef);
      if (!artifactSnapshot.exists) {
        throw StateError('找不到這件釀造酒的製品資料。');
      }

      artifact = CraftedArtifact.fromFirestore(artifactSnapshot);
      if (artifact.craftType != 'brew') {
        throw StateError('這件收藏品不是釀造酒。');
      }

      final inventory = Map<String, dynamic>.from(
        userSnapshot.data()?['inventory'] as Map? ?? const <String, dynamic>{},
      );
      final count = (inventory[collectableKey] as num?)?.toInt() ?? 0;
      if (count <= 0) throw StateError('這件釀造酒已不在你的收藏中。');
      if (count == 1) {
        inventory.remove(collectableKey);
      } else {
        inventory[collectableKey] = count - 1;
      }

      final feastEndsAt = now.add(const Duration(hours: 2));
      transaction.delete(artifactRef);
      // 使用完整 inventory update，確保最後一件收藏品真的被移除，不使用 merge。
      transaction.update(userRef, {'inventory': inventory});
      final brewColorHex = artifact.craftData['colorHex']?.toString();
      transaction.set(_stationStatusRef, {
        'chat_room_feast': ChatRoomFeastStatus(
          messageId: messageRef.id,
          senderId: senderId,
          senderName: senderName,
          collectableKey: collectableKey,
          brewColorHex: brewColorHex,
          startedAt: now,
          endTime: feastEndsAt,
          cheerCount: 0,
          cheeredBy: const <String>[],
        ).toMap(),
      }, SetOptions(merge: true));
      transaction.set(
        messageRef,
        ChatMessage(
          messageId: messageRef.id,
          messageType: ChatMessage.feastType,
          text: '$senderName\n在此站點舉行了星釀宴會',
          senderId: senderId,
          senderName: senderName,
          senderImgUrl: senderImgUrl,
          senderTitle: senderTitle,
          senderAvatar: senderAvatar,
          senderBadge: senderBadge,
          sentTime: now,
          collectableKey: collectableKey,
          collectableData: artifact.toCacheMap(),
          feastEndsAt: feastEndsAt,
        ).toJson(),
      );
    });

    return artifact;
  }

  Future<void> cheerFeast({
    required String messageId,
    required String userId,
  }) async {
    if (messageId.isEmpty || userId.isEmpty) return;
    await _firestore.runTransaction((transaction) async {
      final statusSnapshot = await transaction.get(_stationStatusRef);
      final rawFeast = statusSnapshot.data()?['chat_room_feast'];
      final feast = rawFeast is Map
          ? ChatRoomFeastStatus.tryParse(Map<String, dynamic>.from(rawFeast))
          : null;
      if (feast == null || feast.messageId != messageId) {
        throw StateError('這場星釀宴會已不存在。');
      }
      if (!feast.isActive) {
        throw StateError('這場星釀宴會已結束。');
      }
      if (feast.cheeredBy.contains(userId)) {
        throw StateError('你已經乾杯過了。');
      }
      transaction.update(_stationStatusRef, {
        'chat_room_feast.cheeredBy': FieldValue.arrayUnion(<String>[userId]),
        'chat_room_feast.cheerCount': FieldValue.increment(1),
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
