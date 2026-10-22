import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../classes/artifact.dart';
import '../../materials/inventory_dictionary.dart';
import '../../services/local_database_service.dart';
import '../../services/notification_service.dart';
import '../../services/station_service.dart';
import '../../services/transaction_service.dart';
import '../core/limited_time_event_config.dart';
import '../core/limited_time_event_manager.dart';
import '../core/limited_time_event_reward.dart';
import 'first_brew_config.dart';
import 'first_brew_models.dart';

class FirstBrewService {
  FirstBrewService({
    required this.limitedTimeEventConfig,
    required this.firstBrewConfig,
    FirebaseFirestore? firestore,
    LocalDatabaseService? localDatabase,
  }) : _providedFirestore = firestore,
       _providedLocalDatabase = localDatabase;

  final LimitedTimeEventConfig limitedTimeEventConfig;
  final FirstBrewConfig firstBrewConfig;
  final FirebaseFirestore? _providedFirestore;
  final LocalDatabaseService? _providedLocalDatabase;
  final Map<String, Map<String, dynamic>> _inventoryCache =
      <String, Map<String, dynamic>>{};
  final Map<String, FirstBrewCellarState> _cellarCache =
      <String, FirstBrewCellarState>{};

  static const String _stationCollection = 'limited_time_event';
  static const Duration _cellarCacheTtl = Duration(seconds: 5);

  FirebaseFirestore get _firestore =>
      _providedFirestore ?? FirebaseFirestore.instance;

  LocalDatabaseService get _localDatabase =>
      _providedLocalDatabase ?? LocalDatabaseService.instance;

  bool get isActive => LimitedTimeEventManager.instance.allows(
    limitedTimeEventConfig.id,
    LimitedTimeEventAccess.activeFeature,
  );

  bool get isGracePeriod =>
      LimitedTimeEventManager.instance.isGrace(limitedTimeEventConfig.id);

  bool get isAvailable => LimitedTimeEventManager.instance.allows(
    limitedTimeEventConfig.id,
    LimitedTimeEventAccess.activeOrGraceData,
  );

  bool get canStartBrewing => isActive;

  /// Prevents a brew started near the end of ACTIVE from having a mandatory
  /// claim deadline after graceEndAt, when the cellar entry is already hidden.
  bool canStartBrewDuration(int brewHours, [DateTime? now]) {
    if (!isActive) return false;
    final current = now ?? DateTime.now();
    try {
      firstBrewConfig.durationForHours(brewHours);
    } catch (_) {
      return false;
    }
    final claimDeadline = current
        .add(Duration(hours: brewHours))
        .add(Duration(hours: firstBrewConfig.claimWindowHours));
    return !claimDeadline.isAfter(limitedTimeEventConfig.graceEndAt);
  }

  List<FirstBrewMaterialDefinition> getMaterialDefinitions() =>
      FirstBrewConfig.materialDefinitions;

  InventoryItemDef getInventoryDefinition(String inventoryKey) =>
      InventoryDictionary.get(inventoryKey);

  bool isMaterialAvailable(String inventoryKey) {
    if (!isActive) return false;
    return inventoryKey == FirstBrewConfig.oakBarrelKey ||
        FirstBrewConfig.materialDefinitions.any(
          (definition) => definition.inventoryKey == inventoryKey,
        );
  }

  bool canReceiveLimitedTimeMaterial(String inventoryKey) =>
      isMaterialAvailable(inventoryKey);

  bool canReceiveOakBarrel({required int alreadyGrantedByLimitedTimeEvent}) =>
      isActive &&
      alreadyGrantedByLimitedTimeEvent < firstBrewConfig.oakBarrelEventLimit;

  /// 統一的初釀祭素材發放 API。
  ///
  /// [dropRate] 介於 0.0 ~ 1.0：
  /// - 1.0 = 100%（例如每日簽到）
  /// - 0.2 = 20%（例如未來採集場掉落）
  ///
  /// 活動不是 ACTIVE 時直接回傳 null，不讀也不寫 Firestore。
  Future<LimitedTimeEventReward?> grantMaterial({
    required String userId,
    required String inventoryKey,
    int amount = 1,
    double dropRate = 1.0,
  }) async {
    if (userId.trim().isEmpty || amount <= 0) return null;
    if (!canReceiveLimitedTimeMaterial(inventoryKey)) return null;

    final normalizedDropRate = dropRate.clamp(0.0, 1.0).toDouble();
    if (normalizedDropRate <= 0) return null;
    final item = getInventoryDefinition(inventoryKey);
    final response = await EconomyTransactionService.execute(
      operation: 'grant_first_brew_material',
      payload: <String, dynamic>{
        'eventId': limitedTimeEventConfig.id,
        'itemId': inventoryKey,
        'amount': amount,
        'dropRate': normalizedDropRate,
        'oakBarrelEventLimit': firstBrewConfig.oakBarrelEventLimit,
      },
    );
    final grantedAmount = (response['grantedAmount'] as num?)?.toInt() ?? 0;
    final updatedInventory = Map<String, dynamic>.from(
      response['inventory'] as Map? ?? const <String, dynamic>{},
    );

    if (grantedAmount <= 0) return null;

    updateUserInventoryCache(userId, updatedInventory);

    return LimitedTimeEventReward(
      limitedTimeEventId: limitedTimeEventConfig.id,
      inventoryKey: inventoryKey,
      nameZh: item.nameZh,
      amount: grantedAmount,
    );
  }

  /// Reads only users/{uid}. This API is reserved for future material grant
  /// flows; the cellar UI does not call it repeatedly.
  Future<int> getRemainingOakBarrelQuota(String userId) async {
    if (!isActive) return 0;
    final snapshot = await _firestore.collection('users').doc(userId).get();
    if (!snapshot.exists) return 0;
    final data = snapshot.data() ?? const <String, dynamic>{};
    final stats = data['limitedTimeEventStats'];
    var granted = 0;
    if (stats is Map) {
      final limitedTimeEventStatsEntry = stats[limitedTimeEventConfig.id];
      if (limitedTimeEventStatsEntry is Map) {
        granted =
            (limitedTimeEventStatsEntry['oakBarrelsGranted'] as num?)
                ?.toInt() ??
            0;
      }
    }
    return (firstBrewConfig.oakBarrelEventLimit - granted)
        .clamp(0, firstBrewConfig.oakBarrelEventLimit)
        .toInt();
  }

  void invalidateUserInventoryCache(String userId) {
    _inventoryCache.remove(userId);
  }

  void updateUserInventoryCache(String userId, Map<String, dynamic> inventory) {
    _inventoryCache[userId] = Map<String, dynamic>.from(inventory);
  }

  Future<Map<String, dynamic>> loadUserInventory(
    String userId, {
    bool forceRefresh = false,
  }) async {
    if (!isAvailable) return <String, dynamic>{};
    final cached = _inventoryCache[userId];
    if (!forceRefresh && cached != null) {
      return Map<String, dynamic>.from(cached);
    }

    final snapshot = await _firestore.collection('users').doc(userId).get();
    if (!snapshot.exists) return <String, dynamic>{};
    final inventory = Map<String, dynamic>.from(
      snapshot.data()?['inventory'] as Map? ?? const <String, dynamic>{},
    );
    _inventoryCache[userId] = Map<String, dynamic>.from(inventory);
    return inventory;
  }

  FirstBrewAttributes calculateBaseAttributes(Map<String, int> ingredients) {
    int amount(String key) => (ingredients[key] ?? 0)
        .clamp(0, firstBrewConfig.maxIngredientUnits)
        .toInt();
    return FirstBrewAttributes(
      sweetness: (amount(FirstBrewConfig.starDewFruitKey) * 5)
          .clamp(0, 100)
          .toInt(),
      aroma: (amount(FirstBrewConfig.firstBloomKey) * 5).clamp(0, 100).toInt(),
      acidity: (amount(FirstBrewConfig.wastelandBerryKey) * 5)
          .clamp(0, 100)
          .toInt(),
      body: (amount(FirstBrewConfig.septemberWheatKey) * 5)
          .clamp(0, 100)
          .toInt(),
      tannin: (amount(FirstBrewConfig.twilightSpiceKey) * 5)
          .clamp(0, 100)
          .toInt(),
    );
  }

  /// Final attributes add -3..+3 to each base attribute. A stored seed makes
  /// the result stable across transaction retries and later re-reads.
  FirstBrewAttributes calculateAttributes(
    Map<String, int> ingredients, {
    required int attributeSeed,
  }) {
    final base = calculateBaseAttributes(ingredients);
    final random = Random(attributeSeed);
    int adjusted(int value) =>
        (value + random.nextInt(7) - 3).clamp(0, 100).toInt();

    return FirstBrewAttributes(
      sweetness: adjusted(base.sweetness),
      aroma: adjusted(base.aroma),
      acidity: adjusted(base.acidity),
      body: adjusted(base.body),
      tannin: adjusted(base.tannin),
    );
  }

  FirstBrewAttribute calculateDominantAttribute(
    FirstBrewAttributes attributes,
  ) {
    var best = FirstBrewConfig.dominantPriority.first;
    var bestValue = attributes.valueOf(best);
    for (final attribute in FirstBrewConfig.dominantPriority.skip(1)) {
      final value = attributes.valueOf(attribute);
      if (value > bestValue) {
        best = attribute;
        bestValue = value;
      }
    }
    return best;
  }

  int calculateIntensity(int brewHours) =>
      firstBrewConfig.durationForHours(brewHours).intensity;

  Color calculateWineColor(
    FirstBrewAttribute dominantAttribute,
    int intensity,
  ) {
    final base = FirstBrewConfig.baseColors[dominantAttribute]!;
    final hsl = HSLColor.fromColor(base);
    final normalized = intensity.clamp(1, 5);
    final delta = normalized - 3;
    final lightness = (hsl.lightness - delta * 0.065)
        .clamp(0.16, 0.80)
        .toDouble();
    final saturation = (hsl.saturation + delta * 0.035)
        .clamp(0.30, 0.95)
        .toDouble();
    return hsl.withLightness(lightness).withSaturation(saturation).toColor();
  }

  String calculateWineColorHex(
    FirstBrewAttribute dominantAttribute,
    int intensity,
  ) => _colorToHex(calculateWineColor(dominantAttribute, intensity));

  /// Preview deliberately uses base attributes, because the ±3 final variance
  /// is not rolled until brewing begins.
  Color calculatePreviewWineColor(Map<String, int> ingredients, int brewHours) {
    final base = calculateBaseAttributes(ingredients);
    final dominant = calculateDominantAttribute(base);
    return calculateWineColor(dominant, calculateIntensity(brewHours));
  }

  Future<FirstBrewCellarState> getBrewingSlots({
    required String stationId,
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now();
    if (!isAvailable) return _emptyCellarState(now);
    final cached = _cellarCache[stationId];
    final cacheAge = cached == null ? null : now.difference(cached.loadedAt);
    if (!forceRefresh &&
        cached != null &&
        cacheAge != null &&
        !cacheAge.isNegative &&
        cacheAge <= _cellarCacheTtl) {
      return cached;
    }
    final ref = _stationLimitedTimeEventRef(stationId);
    var finalSlots = <String, dynamic>{};

    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      final data = snapshot.data() ?? const <String, dynamic>{};
      final slots = _normalizedSlots(data['slots']);
      final didClean = _removeExpiredSlots(slots, now);
      finalSlots = Map<String, dynamic>.from(slots);

      if (didClean) {
        transaction.set(ref, <String, dynamic>{
          'schemaVersion': 1,
          'slots': slots,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
    });

    final state = _cellarStateFromSlots(finalSlots, now);
    _cellarCache[stationId] = state;
    return state;
  }

  /// Watches one station's cellar document. Expired slots are hidden locally;
  /// the stream does not write on every clock tick, so opening the cellar adds
  /// only one document listener and only receives actual station changes.
  Stream<FirstBrewCellarState> watchBrewingSlots({required String stationId}) {
    if (!isAvailable) {
      return Stream<FirstBrewCellarState>.value(
        _emptyCellarState(DateTime.now()),
      );
    }
    final ref = _stationLimitedTimeEventRef(stationId);
    return ref.snapshots().map((snapshot) {
      final now = DateTime.now();
      final slots = _normalizedSlots(snapshot.data()?['slots']);
      _removeExpiredSlots(slots, now);
      final state = _cellarStateFromSlots(slots, now);
      _cellarCache[stationId] = state;
      return state;
    });
  }

  Future<void> cleanExpiredSlots({required String stationId}) async {
    if (!isAvailable) return;
    final now = DateTime.now();
    final ref = _stationLimitedTimeEventRef(stationId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);
      if (!snapshot.exists) return;
      final data = snapshot.data() ?? const <String, dynamic>{};
      final slots = _normalizedSlots(data['slots']);
      if (!_removeExpiredSlots(slots, now)) return;
      transaction.set(ref, <String, dynamic>{
        'schemaVersion': 1,
        'slots': slots,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });
    _cellarCache.remove(stationId);
  }

  Future<FirstBrewStartResult> startBrewing({
    required String stationId,
    required int slotIndex,
    required String userId,
    required String userName,
    required Map<String, int> ingredients,
    required int brewHours,
  }) async {
    if (!canStartBrewing) {
      throw StateError('目前不是可以開始釀造的期間。');
    }
    _validateSlotIndex(slotIndex);
    final cleanedIngredients = _validatedIngredients(ingredients);
    final duration = firstBrewConfig.durationForHours(brewHours);
    if (duration.hours != brewHours) throw StateError('釀造時間設定不合法。');
    if (!canStartBrewDuration(brewHours)) {
      throw StateError('距離活動收取期限不足，請選擇較短的釀造時間。');
    }

    if (userId.isEmpty || userName.trim().isEmpty) throw StateError('尚未登入。');
    final response = await EconomyTransactionService.execute(
      operation: 'start_first_brew',
      payload: <String, dynamic>{
        'eventId': limitedTimeEventConfig.id,
        'stationId': stationId,
        'slotIndex': slotIndex,
        'ingredients': cleanedIngredients,
        'brewHours': brewHours,
        'intensity': duration.intensity,
        'claimWindowHours': firstBrewConfig.claimWindowHours,
        'maxIngredientUnits': firstBrewConfig.maxIngredientUnits,
      },
    );
    final updatedInventory = Map<String, dynamic>.from(
      response['inventory'] as Map? ?? const <String, dynamic>{},
    );
    final rawSlot = Map<String, dynamic>.from(
      response['slot'] as Map? ?? const <String, dynamic>{},
    );
    for (final key in <String>['startedAt', 'readyAt', 'claimDeadlineAt']) {
      final millis = (rawSlot[key] as num?)?.toInt();
      if (millis != null) {
        rawSlot[key] = DateTime.fromMillisecondsSinceEpoch(millis);
      }
    }
    final slot = FirstBrewSlot.fromMap(slotIndex, rawSlot);

    _inventoryCache[userId] = Map<String, dynamic>.from(updatedInventory);
    _cellarCache.remove(stationId);

    final station = StationService.getStationById(stationId);
    final stationName = station?.nameZh.trim().isNotEmpty == true
        ? station!.nameZh.trim()
        : stationId;
    await NotificationService.scheduleSystemNotification(
      notificationType: 'brewing_complete',
      title: '佳釀已完成',
      body: '請於24小時內回到$stationName的釀酒地窖收集佳釀',
      scheduledAt:
          slot.readyAt ?? DateTime.now().add(Duration(hours: brewHours)),
    );

    return FirstBrewStartResult(updatedInventory: updatedInventory, slot: slot);
  }

  Future<FirstBrewClaimResult> claimBrew({
    required String stationId,
    required int slotIndex,
    required String userId,
    required String creatorName,
    required String brewName,
  }) async {
    _validateSlotIndex(slotIndex);
    if (!(isActive || isGracePeriod)) {
      throw StateError('初釀祭的成品收取期間已結束。');
    }

    final trimmedName = brewName.trim();
    if (trimmedName.isEmpty) throw StateError('請替這支酒命名。');
    if (trimmedName.length > 24) throw StateError('酒名最多 24 個字。');

    await StationService.ensureLoaded();
    final station = StationService.getStationById(stationId);
    if (station == null) throw StateError('找不到製作站點資料：$stationId');
    final stationName = station.nameZh.trim().isNotEmpty
        ? station.nameZh.trim()
        : station.id;

    if (userId.isEmpty || creatorName.trim().isEmpty) throw StateError('尚未登入。');
    final response = await EconomyTransactionService.execute(
      operation: 'claim_first_brew',
      payload: <String, dynamic>{
        'eventId': limitedTimeEventConfig.id,
        'stationId': stationId,
        'stationName': stationName,
        'slotIndex': slotIndex,
        'brewName': trimmedName,
      },
    );

    _cellarCache.remove(stationId);
    if (response['expired'] == true) {
      throw StateError('這支酒已經超過收取期限並消失了。');
    }
    final rawArtifact = response['artifact'];
    if (rawArtifact is! Map) throw StateError('無法建立釀造製品。');
    final artifact = CraftedArtifact.fromMap(
      Map<String, dynamic>.from(rawArtifact),
    );
    final collectableKey = response['collectableKey'] as String? ?? '';
    final updatedInventory = Map<String, dynamic>.from(
      response['inventory'] as Map? ?? const <String, dynamic>{},
    );

    _inventoryCache[userId] = Map<String, dynamic>.from(updatedInventory);

    // The artifact is immutable, so immediately cache the copy already in memory.
    try {
      await _localDatabase.cacheArtifact(artifact);
    } catch (error) {
      debugPrint('[FirstBrewService] local artifact cache failed: $error');
    }

    return FirstBrewClaimResult(
      artifact: artifact,
      collectableKey: collectableKey,
      updatedInventory: updatedInventory,
    );
  }

  FirstBrewCellarState _cellarStateFromSlots(
    Map<String, dynamic> slots,
    DateTime loadedAt,
  ) {
    final result = List<FirstBrewSlot>.generate(
      firstBrewConfig.cellarSlotCount,
      (index) => FirstBrewSlot.fromMap(index, slots[index.toString()]),
      growable: false,
    );
    return FirstBrewCellarState(slots: result, loadedAt: loadedAt);
  }

  FirstBrewCellarState _emptyCellarState(DateTime loadedAt) =>
      FirstBrewCellarState(
        slots: List<FirstBrewSlot>.generate(
          firstBrewConfig.cellarSlotCount,
          FirstBrewSlot.empty,
          growable: false,
        ),
        loadedAt: loadedAt,
      );

  DocumentReference<Map<String, dynamic>> _stationLimitedTimeEventRef(
    String stationId,
  ) => _firestore
      .collection('stations')
      .doc(stationId)
      .collection(_stationCollection)
      .doc(limitedTimeEventConfig.id);

  Map<String, dynamic> _normalizedSlots(dynamic rawSlots) {
    final slots = rawSlots is Map
        ? Map<String, dynamic>.from(rawSlots)
        : <String, dynamic>{};
    for (var index = 0; index < firstBrewConfig.cellarSlotCount; index++) {
      slots.putIfAbsent(index.toString(), () => null);
    }
    return slots;
  }

  bool _removeExpiredSlots(Map<String, dynamic> slots, DateTime now) {
    var changed = false;
    for (var index = 0; index < firstBrewConfig.cellarSlotCount; index++) {
      final key = index.toString();
      final slot = FirstBrewSlot.fromMap(index, slots[key]);
      if (!slot.isEmpty && slot.isExpiredAt(now)) {
        slots[key] = null;
        changed = true;
      }
    }
    return changed;
  }

  Map<String, int> _validatedIngredients(Map<String, int> ingredients) {
    final allowed = FirstBrewConfig.materialDefinitions
        .map((definition) => definition.inventoryKey)
        .toSet();
    final cleaned = <String, int>{};
    var total = 0;
    for (final entry in ingredients.entries) {
      if (!allowed.contains(entry.key)) {
        throw StateError('包含無法用於初釀祭的素材。');
      }
      if (entry.value < 0) throw StateError('素材數量不可為負數。');
      if (entry.value == 0) continue;
      cleaned[entry.key] = entry.value;
      total += entry.value;
    }
    if (total <= 0) throw StateError('至少投入一份釀酒素材。');
    if (total > firstBrewConfig.maxIngredientUnits) {
      throw StateError('素材總量不可超過 ${firstBrewConfig.maxIngredientUnits} 份。');
    }
    return Map<String, int>.unmodifiable(cleaned);
  }

  void _validateSlotIndex(int slotIndex) {
    if (slotIndex < 0 || slotIndex >= firstBrewConfig.cellarSlotCount) {
      throw StateError('釀酒槽編號不合法。');
    }
  }

  String _colorToHex(Color color) {
    final value = color.value & 0xFFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}
