// lib/services/firmament_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../materials/app_data.dart';
import '../classes/station.dart';
import 'station_service.dart';
import 'dart:math';

class FirmamentService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Fetch visited stations
  static Future<List<Station>> getVisitedStations() async {
    try {
      final uid = AppData.stationUser?.uid;
      if (uid == null) return [];

      final doc = await _db
          .collection('users')
          .doc(uid)
          .collection('history')
          .doc('station_history')
          .get();

      if (!doc.exists || doc.data() == null) return [];

      final data = doc.data()!;
      final List<dynamic> rawList = data['station list of map'] ?? [];

      List<Station> visitedStations = [];

      for (var item in rawList) {
        if (item is Map && item.containsKey('id')) {
          final stationId = item['id'] as String;
          final station = StationService.getStationById(stationId);
          if (station != null) {
            visitedStations.add(station);
          }
        }
      }

      return visitedStations;
    } catch (e) {
      debugPrint("Error fetching visited stations: $e");
      return [];
    }
  }
}

class ValhallaBanner {
  final String id;
  final String name;
  final bool isLimited;
  final List<String> limitedIds;
  final List<String> standardIds;
  final DateTime? endTime; // Used for the UI countdown timer

  ValhallaBanner({
    required this.id,
    required this.name,
    required this.isLimited,
    required this.limitedIds,
    required this.standardIds,
    this.endTime,
  });
}

class ValhallaService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // Local standard banner configuration relying on standardIds
  static final ValhallaBanner _standardBanner = ValhallaBanner(
    id: 'standard_banner_01',
    name: '歲月長河',
    isLimited: false,
    limitedIds: [],
    standardIds: ['basketball_boy', 'ballerina', 'dame'],
    endTime: null,
  );

  // Fetch active banners from Firestore via Stream
  static Stream<List<ValhallaBanner>> streamActiveBanners() {
    return _db.collection('official').doc('valhalla').snapshots().map((doc) {
      List<ValhallaBanner> banners = [_standardBanner];

      if (doc.exists && doc.data() != null) {
        final List<dynamic> bannerList = doc.data()!['active_banners'] ?? [];
        final now = DateTime.now();

        for (var b in bannerList) {
          if (b is Map<String, dynamic>) {
            Timestamp? startTs = b['start_time'];
            Timestamp? endTs = b['end_time'];

            if (startTs != null && endTs != null) {
              DateTime start = startTs.toDate();
              DateTime end = endTs.toDate();

              // Check if the banner is currently active
              if (now.isAfter(start) && now.isBefore(end)) {
                banners.add(
                  ValhallaBanner(
                    id: b['id'] ?? 'unknown',
                    name: b['name'] ?? '限定祈願',
                    isLimited: true,
                    limitedIds: List<String>.from(b['limited_ids'] ?? []),
                    standardIds: List<String>.from(b['standard_ids'] ?? []),
                    endTime: end,
                  ),
                );
              }
            }
          }
        }
      }
      return banners;
    });
  }

  // Execute gacha pull transaction
  static Future<List<Map<String, dynamic>>> performGachaPull(
    ValhallaBanner banner,
    int pulls,
  ) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) throw Exception("User not logged in");

    final userRef = _db.collection('users').doc(uid);

    // Treat valhalla_record as a collection directly under the user document.
    // This targets the specific banner document to prevent 1MB size limit issues.
    final historyRef = userRef.collection('valhalla_record').doc(banner.id);
    final int totalCost = pulls * 5;

    return await _db.runTransaction((transaction) async {
      final userSnap = await transaction.get(userRef);
      final historySnap = await transaction.get(historyRef);

      // Check Old World Gold balance
      int currentGold = userSnap.data()?['old_world_gold'] ?? 0;
      if (currentGold < totalCost) {
        throw Exception("Insufficient Old World Gold!");
      }

      // Read pity counter from the specific banner document
      int pityCounter = historySnap.data()?['pity_counter'] ?? 0;

      // Dynamically calculate owned fragment IDs directly from the inventory.
      // This Set updates in real-time within the loop to handle consecutive pities.
      final Map<String, dynamic> rawInventory = Map<String, dynamic>.from(
        userSnap.data()?['inventory'] ?? {},
      );
      final Map<String, Set<int>> ownedFragments = {};
      for (final avatarId in [...banner.limitedIds, ...banner.standardIds]) {
        final key = '[avatar_memory]$avatarId';
        final List<dynamic> owned = List<dynamic>.from(rawInventory[key] ?? []);
        ownedFragments[avatarId] = owned.map((e) => (e as num).toInt()).toSet();
      }

      List<Map<String, dynamic>> results = [];
      Map<String, List<int>> inventoryUpdates = {};
      final random = Random();

      for (int i = 0; i < pulls; i++) {
        pityCounter++;
        String pulledAvatarId;
        int fragmentIndex;
        bool isEpic = false;
        bool isPity = false;

        // Pity mechanism logic
        final List<String> pityPool = banner.isLimited
            ? banner.limitedIds
            : banner.standardIds;

        if (pityCounter >= 5 && pityPool.isNotEmpty) {
          isPity = true;
          // Only limited banner pity is considered Epic
          isEpic = banner.isLimited;

          // Filter candidates that have not yet reached 50 fragments
          final candidates = pityPool.where((id) {
            final owned = ownedFragments[id] ?? <int>{};
            return owned.length < 50;
          }).toList();

          if (candidates.isNotEmpty) {
            pulledAvatarId = candidates[random.nextInt(candidates.length)];
            final owned = ownedFragments[pulledAvatarId]!;

            // Find missing fragment indexes to guarantee a new fragment
            final missing = [
              for (int n = 1; n <= 50; n++)
                if (!owned.contains(n)) n,
            ];
            fragmentIndex = missing[random.nextInt(missing.length)];
          } else {
            // Fallback if all avatars in the pity pool are fully collected
            pulledAvatarId = pityPool[random.nextInt(pityPool.length)];
            fragmentIndex = random.nextInt(50) + 1;
          }

          pityCounter = 0; // Reset pity counter
        } else {
          double roll = random.nextDouble();

          if (banner.isLimited && roll < 0.5 && banner.limitedIds.isNotEmpty) {
            pulledAvatarId =
                banner.limitedIds[random.nextInt(banner.limitedIds.length)];
            isEpic = true;
          } else {
            pulledAvatarId =
                banner.standardIds[random.nextInt(banner.standardIds.length)];
            isEpic = false;
          }
          fragmentIndex = random.nextInt(50) + 1;
        }

        results.add({
          'avatarId': pulledAvatarId,
          'fragmentId': fragmentIndex,
          'isEpic': isEpic,
          'isPity': isPity,
          'timestamp': DateTime.now().toIso8601String(),
        });

        final invKey = '[avatar_memory]$pulledAvatarId';
        inventoryUpdates.putIfAbsent(invKey, () => []).add(fragmentIndex);

        // Instantly sync the owned set for subsequent pulls in the same batch
        ownedFragments
            .putIfAbsent(pulledAvatarId, () => <int>{})
            .add(fragmentIndex);
      }

      // Prepare inventory updates
      Map<String, dynamic> inventoryMap = {};
      inventoryUpdates.forEach((key, fragments) {
        inventoryMap[key] = FieldValue.arrayUnion(fragments);
      });

      // Update user inventory and gold
      transaction.set(userRef, {
        'old_world_gold': FieldValue.increment(-totalCost),
        'inventory': inventoryMap,
      }, SetOptions(merge: true));

      // Save pull logs directly to the isolated banner document
      transaction.set(historyRef, {
        'pity_counter': pityCounter,
        'last_pull_time': FieldValue.serverTimestamp(),
        'pull_logs': FieldValue.arrayUnion(results),
      }, SetOptions(merge: true));

      return results;
    });
  }
}
