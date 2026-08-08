import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../classes/artifact.dart';
import '../../materials/inventory_dictionary.dart';
import '../../services/local_database_service.dart';
import '../../services/station_service.dart';
import '../core/limited_time_event_config.dart';
import '../core/limited_time_event_reward.dart';
import 'first_brew_config.dart';
import 'first_brew_models.dart';

class FirstBrewService {
  FirstBrewService({
    required this.limitedTimeEventConfig,
    required this.firstBrewConfig,
    FirebaseFirestore? firestore,
    LocalDatabaseService? localDatabase,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _localDatabase = localDatabase ?? LocalDatabaseService.instance;

  final LimitedTimeEventConfig limitedTimeEventConfig;
  final FirstBrewConfig firstBrewConfig;
  final FirebaseFirestore _firestore;
  final LocalDatabaseService _localDatabase;
  final Map<String, Map<String, dynamic>> _inventoryCache =
      <String, Map<String, dynamic>>{};
  final Map<String, FirstBrewCellarState> _cellarCache =
      <String, FirstBrewCellarState>{};

  static const String _stationCollection = 'limited_time_event';
  static const Duration _cellarCacheTtl = Duration(seconds: 5);

  LimitedTimeEventPhase phaseAt([DateTime? now]) =>
      limitedTimeEventConfig.phaseAt(now ?? DateTime.now());

  bool get isActive =>
      limitedTimeEventConfig.enabled &&
      phaseAt() == LimitedTimeEventPhase.active;

  bool get isGracePeriod =>
      limitedTimeEventConfig.enabled &&
      phaseAt() == LimitedTimeEventPhase.grace;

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
    if (normalizedDropRate < 1.0 &&
        Random.secure().nextDouble() >= normalizedDropRate) {
      return null;
    }

    final item = getInventoryDefinition(inventoryKey);
    final userRef = _firestore.collection('users').doc(userId);
    var grantedAmount = 0;
    var updatedInventory = <String, dynamic>{};

    await _firestore.runTransaction((transaction) async {
      // Transaction retry 時再次確認活動仍為 ACTIVE。
      grantedAmount = 0;
      updatedInventory = <String, dynamic>{};

      if (!canReceiveLimitedTimeMaterial(inventoryKey)) return;

      final snapshot = await transaction.get(userRef);
      if (!snapshot.exists) {
        throw StateError('找不到使用者資料。');
      }

      final data = snapshot.data() ?? const <String, dynamic>{};
      final inventory = Map<String, dynamic>.from(
        data['inventory'] as Map? ?? const <String, dynamic>{},
      );

      if (inventoryKey == FirstBrewConfig.oakBarrelKey) {
        final allStats = Map<String, dynamic>.from(
          data['limitedTimeEventStats'] as Map? ??
              const <String, dynamic>{},
        );
        final eventStats = Map<String, dynamic>.from(
          allStats[limitedTimeEventConfig.id] as Map? ??
              const <String, dynamic>{},
        );

        final alreadyGranted =
            (eventStats['oakBarrelsGranted'] as num?)?.toInt() ?? 0;
        final remaining =
            firstBrewConfig.oakBarrelEventLimit - alreadyGranted;
        if (remaining <= 0) return;

        grantedAmount = min(amount, remaining);
        eventStats['oakBarrelsGranted'] =
            alreadyGranted + grantedAmount;
        allStats[limitedTimeEventConfig.id] = eventStats;

        inventory[inventoryKey] =
            ((inventory[inventoryKey] as num?)?.toInt() ?? 0) +
            grantedAmount;

        transaction.set(
          userRef,
          <String, dynamic>{
            'inventory': inventory,
            'limitedTimeEventStats': allStats,
          },
          SetOptions(merge: true),
        );
      } else {
        grantedAmount = amount;
        inventory[inventoryKey] =
            ((inventory[inventoryKey] as num?)?.toInt() ?? 0) +
            grantedAmount;

        transaction.set(
          userRef,
          <String, dynamic>{'inventory': inventory},
          SetOptions(merge: true),
        );
      }

      updatedInventory = Map<String, dynamic>.from(inventory);
    });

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

  Future<void> cleanExpiredSlots({required String stationId}) async {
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

    final userRef = _firestore.collection('users').doc(userId);
    final limitedTimeEventRef = _stationLimitedTimeEventRef(stationId);
    final seed = Random.secure().nextInt(0x7fffffff);
    final localNow = DateTime.now();
    final readyAt = localNow.add(Duration(hours: brewHours));
    final claimDeadlineAt = readyAt.add(
      Duration(hours: firstBrewConfig.claimWindowHours),
    );

    var updatedInventory = <String, dynamic>{};

    await _firestore.runTransaction((transaction) async {
      // Recheck the configured phase on every transaction attempt.
      if (!canStartBrewing) {
        throw StateError('活動已不再接受新的釀造。');
      }

      final limitedTimeEventSnapshot = await transaction.get(
        limitedTimeEventRef,
      );
      final slots = _normalizedSlots(limitedTimeEventSnapshot.data()?['slots']);
      _removeExpiredSlots(slots, DateTime.now());

      final target = slots[slotIndex.toString()];
      if (!_rawSlotIsEmpty(target)) {
        throw StateError('這個釀酒槽剛被其他人使用了。');
      }

      for (var i = 0; i < firstBrewConfig.cellarSlotCount; i++) {
        final raw = slots[i.toString()];
        if (raw is Map && (raw['userId'] ?? '').toString() == userId) {
          throw StateError('同一時間只能使用一個釀酒槽。');
        }
      }

      // Only after the station slot has passed validation do we pay for the
      // user document read.
      final userSnapshot = await transaction.get(userRef);
      if (!userSnapshot.exists) throw StateError('找不到使用者資料。');
      final userData = userSnapshot.data() ?? const <String, dynamic>{};
      final inventory = Map<String, dynamic>.from(
        userData['inventory'] as Map? ?? const <String, dynamic>{},
      );
      final brewingLocks = Map<String, dynamic>.from(
        userData['limitedTimeEventBrewing'] as Map? ??
            const <String, dynamic>{},
      );
      final existingLock = brewingLocks[limitedTimeEventConfig.id];
      if (existingLock is Map) {
        final rawDeadline = existingLock['claimDeadlineAt'];
        final deadline = rawDeadline is Timestamp ? rawDeadline.toDate() : null;
        if (deadline != null && !DateTime.now().isAfter(deadline)) {
          throw StateError('你已經在其他站點使用一個釀酒槽。');
        }
        brewingLocks.remove(limitedTimeEventConfig.id);
      }

      final barrelCount =
          (inventory[FirstBrewConfig.oakBarrelKey] as num?)?.toInt() ?? 0;
      if (barrelCount <= 0) {
        throw StateError(
          '${getInventoryDefinition(FirstBrewConfig.oakBarrelKey).nameZh}不足。',
        );
      }

      for (final entry in cleanedIngredients.entries) {
        final current = (inventory[entry.key] as num?)?.toInt() ?? 0;
        if (current < entry.value) {
          throw StateError('${getInventoryDefinition(entry.key).nameZh}數量不足。');
        }
      }

      _consumeInventory(inventory, FirstBrewConfig.oakBarrelKey, 1);
      for (final entry in cleanedIngredients.entries) {
        _consumeInventory(inventory, entry.key, entry.value);
      }

      slots[slotIndex.toString()] = <String, dynamic>{
        'userId': userId,
        'userName': userName.trim().isEmpty ? '過客' : userName.trim(),
        'startedAt': Timestamp.fromDate(localNow.toUtc()),
        'readyAt': Timestamp.fromDate(readyAt.toUtc()),
        'claimDeadlineAt': Timestamp.fromDate(claimDeadlineAt.toUtc()),
        'ingredients': cleanedIngredients,
        'brewHours': brewHours,
        'intensity': duration.intensity,
        'attributeSeed': seed,
        'state': 'brewing',
      };

      brewingLocks[limitedTimeEventConfig.id] = <String, dynamic>{
        'stationId': stationId,
        'slotIndex': slotIndex,
        'claimDeadlineAt': Timestamp.fromDate(claimDeadlineAt.toUtc()),
      };

      transaction.set(userRef, <String, dynamic>{
        'inventory': inventory,
        'limitedTimeEventBrewing': brewingLocks,
      }, SetOptions(merge: true));
      transaction.set(limitedTimeEventRef, <String, dynamic>{
        'schemaVersion': 1,
        'slots': slots,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      updatedInventory = Map<String, dynamic>.from(inventory);
    });

    _inventoryCache[userId] = Map<String, dynamic>.from(updatedInventory);
    _cellarCache.remove(stationId);

    return FirstBrewStartResult(
      updatedInventory: updatedInventory,
      slot: FirstBrewSlot(
        index: slotIndex,
        userId: userId,
        userName: userName,
        startedAt: localNow,
        readyAt: readyAt,
        claimDeadlineAt: claimDeadlineAt,
        ingredients: cleanedIngredients,
        brewHours: brewHours,
        intensity: duration.intensity,
        attributeSeed: seed,
        state: 'brewing',
      ),
    );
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

    final limitedTimeEventRef = _stationLimitedTimeEventRef(stationId);
    final userRef = _firestore.collection('users').doc(userId);
    final artifactRef = _firestore.collection('artifacts').doc();
    final artifactId = artifactRef.id;
    final collectableKey = CollectableRef.inventoryKeyForArtifact(
      craftType: 'brew',
      artifactId: artifactId,
    );

    CraftedArtifact? completedArtifact;
    String? postTransactionError;
    var updatedInventory = <String, dynamic>{};

    await _firestore.runTransaction((transaction) async {
      completedArtifact = null;
      postTransactionError = null;
      final limitedTimeEventSnapshot = await transaction.get(
        limitedTimeEventRef,
      );
      if (!limitedTimeEventSnapshot.exists) {
        throw StateError('找不到這個釀酒槽。');
      }

      final slots = _normalizedSlots(limitedTimeEventSnapshot.data()?['slots']);
      final raw = slots[slotIndex.toString()];
      if (raw is! Map) throw StateError('這個釀酒槽目前是空的。');
      final rawMap = Map<String, dynamic>.from(raw);
      if ((rawMap['userId'] ?? '').toString() != userId) {
        throw StateError('只能收取自己釀造的成品。');
      }

      final slot = FirstBrewSlot.fromMap(slotIndex, rawMap);
      final now = DateTime.now();
      if (slot.readyAt == null || now.isBefore(slot.readyAt!)) {
        throw StateError('這支酒還在釀造中。');
      }
      if (slot.claimDeadlineAt == null || now.isAfter(slot.claimDeadlineAt!)) {
        slots[slotIndex.toString()] = null;
        transaction.set(limitedTimeEventRef, <String, dynamic>{
          'schemaVersion': 1,
          'slots': slots,
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        postTransactionError = '這支酒已經超過收取期限並消失了。';
        return;
      }

      // Only a valid, claimable slot needs the user document read.
      final userSnapshot = await transaction.get(userRef);
      if (!userSnapshot.exists) throw StateError('找不到使用者資料。');

      final attributes = calculateAttributes(
        slot.ingredients,
        attributeSeed: slot.attributeSeed,
      );
      final dominant = calculateDominantAttribute(attributes);
      final intensity = slot.intensity > 0
          ? slot.intensity
          : calculateIntensity(slot.brewHours);
      final colorHex = calculateWineColorHex(dominant, intensity);

      final artifact = CraftedArtifact(
        id: artifactId,
        craftType: 'brew',
        name: trimmedName,
        creatorId: userId,
        creatorName: creatorName.trim().isEmpty ? '過客' : creatorName.trim(),
        stationId: stationId,
        stationName: stationName,
        createdAt: now,
        craftData: <String, dynamic>{
          'schemaVersion': 1,
          'sourceLimitedTimeEvent': limitedTimeEventConfig.id,
          'sourceLimitedTimeEventType': limitedTimeEventConfig.type,
          'ingredients': Map<String, int>.from(slot.ingredients),
          ...attributes.toMap(),
          'dominantAttribute': FirstBrewConfig.attributeKey(dominant),
          'brewHours': slot.brewHours,
          'intensity': intensity,
          'colorHex': colorHex,
        },
      );
      completedArtifact = artifact;

      final userData = userSnapshot.data() ?? const <String, dynamic>{};
      final inventory = Map<String, dynamic>.from(
        userData['inventory'] as Map? ?? const <String, dynamic>{},
      );
      final brewingLocks = Map<String, dynamic>.from(
        userData['limitedTimeEventBrewing'] as Map? ??
            const <String, dynamic>{},
      );
      brewingLocks.remove(limitedTimeEventConfig.id);

      inventory[collectableKey] =
          ((inventory[collectableKey] as num?)?.toInt() ?? 0) + 1;
      updatedInventory = Map<String, dynamic>.from(inventory);

      slots[slotIndex.toString()] = null;

      transaction.set(
        artifactRef,
        artifact.toFirestoreMap(createdAtValue: FieldValue.serverTimestamp()),
      );
      transaction.set(userRef, <String, dynamic>{
        'inventory': inventory,
        'limitedTimeEventBrewing': brewingLocks,
      }, SetOptions(merge: true));
      transaction.set(limitedTimeEventRef, <String, dynamic>{
        'schemaVersion': 1,
        'slots': slots,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    });

    _cellarCache.remove(stationId);
    if (postTransactionError != null) {
      throw StateError(postTransactionError!);
    }
    final artifact = completedArtifact;
    if (artifact == null) throw StateError('無法建立釀造製品。');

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

  bool _rawSlotIsEmpty(dynamic raw) {
    if (raw == null) return true;
    if (raw is! Map) return true;
    return (raw['userId'] ?? '').toString().trim().isEmpty ||
        (raw['state'] ?? 'empty').toString() == 'empty';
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

  void _consumeInventory(
    Map<String, dynamic> inventory,
    String key,
    int amount,
  ) {
    final current = (inventory[key] as num?)?.toInt() ?? 0;
    final next = current - amount;
    if (next < 0) throw StateError('素材數量不足。');
    if (next == 0) {
      inventory.remove(key);
    } else {
      inventory[key] = next;
    }
  }

  String _colorToHex(Color color) {
    final value = color.value & 0xFFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }
}
