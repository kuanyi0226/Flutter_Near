import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../classes/rv/rv_component.dart';
import '../../classes/rv/rv_guest_interaction.dart';
import '../../classes/rv/rv_message.dart';
import '../../materials/inventory_dictionary.dart';
import '../crash_reporting_service.dart';
import '../transaction_service.dart';

class RVService {
  static const plantItemIds = <String>[
    '[item]red_rose_seed',
    '[item]lily_seed',
    '[item]hyacinth_seed',
    '[item]sunflower_seed',
    '[item]carnation_seed',
    '[item]red_spider_lily_seed',
    '[item]pink_tulip_seed',
    '[item]calla_lily_seed',
    '[item]fertilizer',
  ];
  static final List<String> decorationItemIds = InventoryDictionary.decorations
      .map((item) => item.id)
      .toList(growable: false);

  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  /// 房車頁面只維持這一條 document stream；房車設計、家具、歌單與植物
  /// 狀態都由同一份 `users/{uid}/rv/status` 快照解析。
  Stream<RVStatus> watch(String uid, {String? ownerName}) => FirebaseFirestore
      .instance
      .doc('users/$uid/rv/status')
      .snapshots()
      .map((snapshot) {
        final status = RVStatus.fromMap(snapshot.data());
        if (status.ownerName != null || ownerName == null) return status;
        return RVStatus(
          revision: status.revision,
          components: status.components,
          unsupportedComponents: status.unsupportedComponents,
          design: status.design,
          ownerName: ownerName,
        );
      });

  Future<RVStatus> load(String uid, {String? ownerName}) =>
      CrashReportingService.runBoundary(
        feature: 'rv',
        operation: 'load',
        action: () async {
          final doc = await FirebaseFirestore.instance
              .doc('users/$uid/rv/status')
              .get();
          final status = RVStatus.fromMap(doc.data());
          if (status.ownerName != null || ownerName != null) return status;
          final profile = await EconomyTransactionService.execute(
            operation: 'rv_owner_name',
            payload: {'ownerUid': uid},
          );
          return RVStatus(
            revision: status.revision,
            components: status.components,
            unsupportedComponents: status.unsupportedComponents,
            design: status.design,
            ownerName: profile['ownerName'] is String
                ? profile['ownerName'] as String
                : '旅人',
          );
        },
      );

  static String newId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Future<RVStatus> save({
    required RVStatus base,
    required List<RVComponent> components,
    required String mutationId,
  }) => CrashReportingService.runBoundary(
    feature: 'rv',
    operation: 'save',
    action: () async {
      final response = await EconomyTransactionService.execute(
        operation: 'rv_update',
        payload: {
          'baseRevision': base.revision,
          'mutationId': mutationId,
          'components': [
            ...components.map((component) => component.toLayoutMap()),
            ...base.unsupportedComponents,
          ],
        },
      );
      if (response['status'] is! Map) {
        throw const FormatException('房車更新回應格式不正確。');
      }
      return RVStatus.fromMap(
        Map<String, dynamic>.from(response['status'] as Map),
      );
    },
  );

  Future<RVStatus> plantAction({
    required String ownerUid,
    required String componentId,
    required String action,
    String? species,
  }) => CrashReportingService.runBoundary(
    feature: 'rv',
    operation: 'plant_action',
    action: () async {
      final response = await EconomyTransactionService.execute(
        operation: 'rv_plant_action',
        payload: {
          'ownerUid': ownerUid,
          'componentId': componentId,
          'action': action,
          'mutationId': newId(),
          'species': ?species,
        },
      );
      if (response['status'] is! Map) {
        throw const FormatException('花盆互動回應格式不正確。');
      }
      return RVStatus.fromMap(
        Map<String, dynamic>.from(response['status'] as Map),
      );
    },
  );

  Future<void> recordVisit(String ownerUid) =>
      CrashReportingService.runBoundary(
        feature: 'rv',
        operation: 'record_visit',
        action: () async {
          if (currentUid == null || currentUid == ownerUid) return;
          await EconomyTransactionService.execute(
            operation: 'rv_visit',
            payload: {'ownerUid': ownerUid},
          );
        },
      );

  Future<List<RVGuestInteraction>> loadGuestInteractions(String ownerUid) =>
      CrashReportingService.runBoundary(
        feature: 'rv',
        operation: 'load_guest_interactions',
        action: () async {
          if (currentUid != ownerUid) {
            throw StateError('只有房車主人可以查看訪客記錄。');
          }
          final interactions = <RVGuestInteraction>[];

          void appendEvents(String documentId, Map<String, dynamic>? data) {
            final rawEvents = data?['events'];
            if (rawEvents is! List) return;
            for (var index = 0; index < rawEvents.length; index++) {
              final raw = rawEvents[index];
              if (raw is! Map) continue;
              final interaction = RVGuestInteraction.fromMap(
                id: '${documentId}_$index',
                map: Map<String, dynamic>.from(raw),
              );
              if (interaction != null) interactions.add(interaction);
            }
          }

          final history = FirebaseFirestore.instance.collection(
            'users/$ownerUid/rv/history/guest_interactions',
          );
          try {
            final snapshot = await history
                .orderBy(FieldPath.documentId, descending: true)
                .get();
            for (final document in snapshot.docs) {
              appendEvents(document.id, document.data());
            }
          } on FirebaseException catch (queryError, queryStackTrace) {
            // 半年文件 ID 可推導，因此只在 list 查詢失敗時以 direct get
            // 確認各期間；若 direct get 也失敗，保留原始查詢錯誤。
            try {
              final bucketKeys = _rvGuestHistoryBucketKeys(DateTime.now());
              if (bucketKeys.isEmpty) {
                Error.throwWithStackTrace(queryError, queryStackTrace);
              }
              final documents = await Future.wait(
                bucketKeys.map((bucket) => history.doc(bucket).get()),
              );
              for (final document in documents) {
                appendEvents(document.id, document.data());
              }
            } catch (_) {
              Error.throwWithStackTrace(queryError, queryStackTrace);
            }
          }
          interactions.sort((a, b) => b.at.compareTo(a.at));
          return interactions;
        },
      );

  List<String> _rvGuestHistoryBucketKeys(DateTime now) {
    const firstYear = 2026;
    const firstHalf = 7;
    final taipei = now.toUtc().add(const Duration(hours: 8));
    var year = taipei.year;
    var half = taipei.month < 7 ? 1 : 7;
    final keys = <String>[];
    while (year > firstYear || (year == firstYear && half >= firstHalf)) {
      keys.add('${year}_${half.toString().padLeft(2, '0')}');
      if (half == 7) {
        half = 1;
      } else {
        year -= 1;
        half = 7;
      }
    }
    return keys;
  }

  Future<Map<String, int>>
  loadPlantInventory() => CrashReportingService.runBoundary(
    feature: 'rv',
    operation: 'load_plant_inventory',
    action: () async {
      final uid = currentUid;
      if (uid == null) throw StateError('請先登入。');
      final snapshot = await FirebaseFirestore.instance.doc('users/$uid').get();
      final data = snapshot.data();
      final raw = data?['inventory'];
      final inventory = raw is Map ? Map<String, dynamic>.from(raw) : const {};
      return {
        for (final id in plantItemIds)
          id: (inventory[id] as num?)?.toInt().clamp(0, 999999).toInt() ?? 0,
      };
    },
  );

  Future<Map<String, int>>
  loadDecorationInventory() => CrashReportingService.runBoundary(
    feature: 'rv',
    operation: 'load_decoration_inventory',
    action: () async {
      final uid = currentUid;
      if (uid == null) throw StateError('請先登入。');
      final snapshot = await FirebaseFirestore.instance.doc('users/$uid').get();
      final raw = snapshot.data()?['inventory'];
      final inventory = raw is Map ? Map<String, dynamic>.from(raw) : const {};
      return {
        for (final id in decorationItemIds)
          id: (inventory[id] as num?)?.toInt().clamp(0, 999999).toInt() ?? 0,
      };
    },
  );

  /// 英靈投影儀只讀取房車主人自己的投影清單；不修改 users/{uid}.avatars。
  Future<List<String>> loadOwnedAvatarIds(String ownerUid) =>
      CrashReportingService.runBoundary(
        feature: 'rv',
        operation: 'load_owned_avatar_ids',
        action: () async {
          if (currentUid != ownerUid) {
            throw StateError('只有房車主人可以更換英靈投影。');
          }
          final snapshot = await FirebaseFirestore.instance
              .collection('users')
              .doc(ownerUid)
              .get();
          final raw = snapshot.data()?['avatars'];
          if (raw is! List) return const <String>[];
          final ids = <String>{};
          for (final value in raw) {
            if (value is! String) continue;
            final id = value.replaceFirst('[selected]', '').trim();
            if (id.isNotEmpty) ids.add(id);
          }
          return List<String>.unmodifiable(ids);
        },
      );

  Future<List<RVMessage>> loadMessageBoard(String ownerUid) =>
      CrashReportingService.runBoundary(
        feature: 'rv',
        operation: 'load_message_board',
        action: () async {
          final year = _taipeiYear(DateTime.now());
          final snapshot = await FirebaseFirestore.instance
              .doc('users/$ownerUid/rv/history/message_board/$year')
              .get();
          final raw = snapshot.data()?['messages'];
          if (raw is! List) return const <RVMessage>[];
          final messages = <RVMessage>[];
          for (final value in raw) {
            if (value is! Map) continue;
            final message = RVMessage.fromMap(Map<String, dynamic>.from(value));
            if (message != null) messages.add(message);
          }
          messages.sort((a, b) => b.at.compareTo(a.at));
          return messages;
        },
      );

  Future<void> postMessage({required String ownerUid, required String text}) =>
      CrashReportingService.runBoundary(
        feature: 'rv',
        operation: 'post_message_board',
        action: () async {
          await EconomyTransactionService.execute(
            operation: 'rv_message_board_post',
            payload: {'ownerUid': ownerUid, 'text': text.trim()},
          );
        },
      );

  String _taipeiYear(DateTime value) =>
      value.toUtc().add(const Duration(hours: 8)).year.toString();
}
