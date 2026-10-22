import 'package:cloud_firestore/cloud_firestore.dart';

import '../../classes/artifact.dart';
import '../../classes/chat_message.dart';
import '../../materials/app_data.dart';
import '../transaction_service.dart';

class ChatRoomStationStatus {
  static const Duration weatherFreshness = Duration(hours: 1);
  static const Duration allowedClockSkew = Duration(minutes: 5);

  final ChatRoomFeastStatus? feast;
  final bool rainKnown;
  final bool isRaining;
  final DateTime? weatherCheckedAt;
  final WeatherMessageData? weatherData;
  final String diaryDateKey;
  final Set<String> diaryUserIds;
  final DateTime? halloweenEffectEndsAt;

  const ChatRoomStationStatus({
    required this.feast,
    required this.rainKnown,
    required this.isRaining,
    required this.weatherCheckedAt,
    required this.diaryDateKey,
    required this.diaryUserIds,
    this.weatherData,
    this.halloweenEffectEndsAt,
  });

  factory ChatRoomStationStatus.fromData(Map<String, dynamic>? data) {
    final rawFeast = data?['chat_room_feast'];
    final rawWeather = data?['weatherStatus'];
    final weather = rawWeather is Map
        ? Map<String, dynamic>.from(rawWeather)
        : const <String, dynamic>{};
    final rawCheckedAt = weather['checkedAt'];
    final rawWeatherData = weather['weatherData'];
    final rawEvents = data?['events'];
    final events = rawEvents is Map
        ? Map<String, dynamic>.from(rawEvents)
        : const <String, dynamic>{};
    final rawHalloween = events['2026_halloween'];
    final halloween = rawHalloween is Map
        ? Map<String, dynamic>.from(rawHalloween)
        : const <String, dynamic>{};
    final rawHalloweenEnd = halloween['effectEndsAt'];
    final checkedAt = rawCheckedAt is Timestamp
        ? rawCheckedAt.toDate()
        : rawCheckedAt is DateTime
        ? rawCheckedAt
        : null;

    return ChatRoomStationStatus(
      feast: rawFeast is Map
          ? ChatRoomFeastStatus.tryParse(Map<String, dynamic>.from(rawFeast))
          : null,
      rainKnown: weather['rainKnown'] == true,
      isRaining: weather['isRaining'] == true,
      weatherCheckedAt: checkedAt,
      weatherData: rawWeatherData is Map
          ? WeatherMessageData.tryParse(
              Map<String, dynamic>.from(rawWeatherData),
            )
          : null,
      diaryDateKey: data?['diaryDateKey'] as String? ?? '',
      diaryUserIds: (data?['diaryUserIds'] as List? ?? const <dynamic>[])
          .whereType<String>()
          .toSet(),
      halloweenEffectEndsAt: rawHalloweenEnd is Timestamp
          ? rawHalloweenEnd.toDate()
          : null,
    );
  }

  bool get isHalloweenEffectActive =>
      halloweenEffectEndsAt?.isAfter(DateTime.now()) == true;

  static String taipeiDateKey(DateTime value) {
    final date = value.toUtc().add(const Duration(hours: 8));
    return '${date.year}${date.month.toString().padLeft(2, '0')}'
        '${date.day.toString().padLeft(2, '0')}';
  }

  bool hasWrittenDiaryToday(String uid, DateTime now) =>
      diaryDateKey == taipeiDateKey(now) && diaryUserIds.contains(uid);

  bool isFreshRainingAt(DateTime now) {
    final checkedAt = weatherCheckedAt;
    if (!rainKnown || !isRaining || checkedAt == null) return false;
    final age = now.difference(checkedAt);
    return age >= -allowedClockSkew && age <= weatherFreshness;
  }
}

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

  Stream<ChatRoomStationStatus> streamChatRoomStatus() => _stationStatusRef
      .snapshots()
      .map((snapshot) => ChatRoomStationStatus.fromData(snapshot.data()));

  Stream<ChatRoomFeastStatus?> streamChatRoomFeast() =>
      streamChatRoomStatus().map((status) => status.feast);

  Future<void> createMessage({
    required String senderId,
    required String text,
    required String senderName,
    required String? senderImgUrl,
    String messageType = ChatMessage.textType,
    String? senderTitle,
    String? senderAvatar,
    String? senderBadge,
    String? rvInvitationText,
  }) async {
    final now = DateTime.now();
    final messageId = _timestampMessageId(now);
    final docMessage = _messagesRef.doc(messageId);

    final message = ChatMessage(
      messageId: docMessage.id,
      messageType: messageType,
      text: text,
      senderId: senderId,
      senderName: senderName,
      senderImgUrl: senderImgUrl,
      senderTitle: senderTitle,
      senderAvatar: senderAvatar,
      senderBadge: senderBadge,
      rvInvitationText: rvInvitationText,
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
    if (senderId.isEmpty) throw StateError('尚未登入。');
    await EconomyTransactionService.execute(
      operation: 'create_guardian_blessing',
      payload: <String, dynamic>{
        'stationId': stationId,
        'guardianId': guardianId,
        'tokenItemId': tokenItemId,
        'blessingText': blessingText,
        'senderTitle': senderTitle,
        'senderAvatar': senderAvatar,
        'senderBadge': senderBadge,
      },
    );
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
    if (senderId.isEmpty) throw StateError('尚未登入。');
    final response = await EconomyTransactionService.execute(
      operation: 'create_chat_feast',
      payload: <String, dynamic>{
        'stationId': stationId,
        'collectableKey': collectableKey,
        'senderTitle': senderTitle,
        'senderAvatar': senderAvatar,
        'senderBadge': senderBadge,
      },
    );
    final rawArtifact = response['artifact'];
    if (rawArtifact is! Map) throw StateError('釀造酒資料格式錯誤。');
    return CraftedArtifact.fromMap(Map<String, dynamic>.from(rawArtifact));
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

  Stream<List<ChatMessage>> readMessages(
    int limit, {
    void Function(bool isFromCache)? onSnapshot,
  }) {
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
        .snapshots(includeMetadataChanges: onSnapshot != null)
        .map((snapshot) {
          onSnapshot?.call(snapshot.metadata.isFromCache);
          return snapshot.docs
              .map((doc) => ChatMessage.fromJson(doc.data(), messageId: doc.id))
              .where(
                (message) => !AppData.blockedUserIds.contains(message.senderId),
              )
              .toList(growable: false);
        });
  }
}
