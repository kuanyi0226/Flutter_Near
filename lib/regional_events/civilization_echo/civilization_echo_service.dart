import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../materials/app_data.dart';
import '../../services/crash_reporting_service.dart';
import '../regional_event_service.dart';
import 'civilization_echo_characters.dart';
import 'civilization_echo_config.dart';
import 'civilization_echo_models.dart';

const int civilizationEchoDailyLimit = 3;

class CivilizationEchoDailyStatus {
  final int completedCount;

  const CivilizationEchoDailyStatus({required this.completedCount});

  int get remainingCount => (civilizationEchoDailyLimit - completedCount)
      .clamp(0, civilizationEchoDailyLimit)
      .toInt();

  bool get canStart => remainingCount > 0;

  factory CivilizationEchoDailyStatus.fromMap(Object? value) {
    final data = value is Map
        ? Map<String, dynamic>.from(value)
        : const <String, dynamic>{};

    return CivilizationEchoDailyStatus(
      completedCount: ((data['completedCount'] as num?)?.toInt() ?? 0)
          .clamp(0, civilizationEchoDailyLimit)
          .toInt(),
    );
  }
}

class CivilizationEchoService {
  final String stationId;
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;
  final math.Random _random = math.Random.secure();

  bool _settling = false;

  CivilizationEchoService({
    required this.stationId,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       // civilization_echo_functions.ts 未指定 region，會部署到預設
       // us-central1，因此 Flutter 端也使用預設 instance。
       _functions = functions ?? FirebaseFunctions.instance;

  CivilizationDungeonDefinition get assignedDungeon =>
      CivilizationEchoCatalog.forStationId(stationId);

  Future<CivilizationEchoDailyStatus> loadDailyStatus({
    required String dateKey,
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再查看文明回響。');
    }

    final snapshot = await _firestore
        .collection('users')
        .doc(uid)
        .collection('regional_event')
        .doc(dateKey)
        .get();

    final daily = snapshot.data() ?? const <String, dynamic>{};
    return CivilizationEchoDailyStatus.fromMap(daily['civilizationEcho']);
  }

  CivilizationEchoRun createRun({
    required String dateKey,
    required CivilizationEchoDailyStatus dailyStatus,
    required String selectedCharacterId,
    CivilizationDungeonDefinition? dungeon,
  }) {
    if (!dailyStatus.canStart) {
      throw const RegionalEventException('今天的三次文明回響都已完成，明天再回應新的文明訊號。');
    }

    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const RegionalEventException('請先登入再回應文明訊號。');
    }

    final selectedDungeon = dungeon ?? assignedDungeon;
    if (selectedDungeon.id != assignedDungeon.id) {
      throw const RegionalEventException('這個站點沒有偵測到該文明回響副本。');
    }

    final character = CivilizationEchoCharacterCatalog.tryById(
      selectedCharacterId,
    );
    if (character == null) {
      throw const RegionalEventException('已選文明角色資料無效，請重新登入後再試。');
    }

    // runId 與 seed 只留在本機遊戲流程使用，不會上傳到 Function。
    final nonce =
        '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(1 << 30)}';
    final runId =
        'echo_${dateKey.replaceAll('-', '')}_'
        '${_stableHash(stationId).toRadixString(16)}_$nonce';

    return CivilizationEchoRun(
      runId: runId,
      seed: _stableHash('$uid|$stationId|$runId'),
      dateKey: dateKey,
      stationId: stationId,
      dungeon: selectedDungeon,
      character: character,
    );
  }

  /// 第一次選定角色時只執行一次 users/{uid} update。
  Future<void> saveCharacterSelection(String characterId) async {
    final character = CivilizationEchoCharacterCatalog.tryById(characterId);
    if (character == null) {
      throw const RegionalEventException('無法辨識這個文明角色。');
    }

    final firebaseUid = _auth.currentUser?.uid;
    final localUser = AppData.stationUser;
    if (firebaseUid == null ||
        localUser == null ||
        localUser.uid != firebaseUid) {
      throw const RegionalEventException('請重新登入後再選擇文明角色。');
    }

    if (localUser.civilizationEchoCharacter != null) {
      if (localUser.civilizationEchoCharacter == characterId) return;
      throw const RegionalEventException('文明角色選定後無法更換。');
    }

    try {
      await _firestore.collection('users').doc(firebaseUid).update({
        'civilization_echo_character': characterId,
      });

      final currentUser = AppData.stationUser;
      if (currentUser != null && currentUser.uid == firebaseUid) {
        AppData.stationUser = currentUser.copyWith(
          civilizationEchoCharacter: characterId,
        );
      }
    } on FirebaseException catch (error) {
      throw RegionalEventException(
        error.code == 'permission-denied'
            ? '角色可能已在其他裝置選定，請重新登入確認。'
            : '角色資料儲存失敗，請檢查網路後再試。',
      );
    }
  }

  /// 將本局暫存物資交給 Callable Function 寫入使用者 inventory。
  ///
  /// 只上傳 stationId、本局實際取得的 rewards 與本局 experience；
  /// 不上傳 characterId、runId 或 seed。
  Future<CivilizationEchoResult> settle(CivilizationEchoRun run) async {
    if (_settling || run.settling) {
      throw RegionalEventException('${run.dungeon.name}的回響正在封存，請不要重複點擊。');
    }

    if (!run.completed) {
      throw RegionalEventException('${run.dungeon.name}尚未完成淨化，現在不能結算。');
    }

    if (_auth.currentUser == null) {
      throw const RegionalEventException('請先登入再封存文明回響。');
    }

    if (run.stationId != stationId) {
      throw const RegionalEventException('文明回響站點資料不一致。');
    }

    _settling = true;
    run.settling = true;

    try {
      final callable = _functions.httpsCallable(
        'settleCivilizationEcho',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
      );

      final rewards = run.temporaryInventory.quantities;
      if (rewards.isEmpty) {
        throw const RegionalEventException('沒有可結算的物資。');
      }

      final response = await CrashReportingService.runBoundary(
        feature: 'civilization_echo',
        operation: 'settle_function',
        shouldReport: CrashReportingService.shouldReportFirebaseBoundaryError,
        action: () => callable.call<dynamic>({
          'stationId': stationId,
          'rewards': rewards,
          'experience': run.experience,
        }),
      );

      final raw = response.data;
      if (raw is! Map) {
        throw const RegionalEventException('結算服務回傳格式不正確。');
      }

      final data = Map<String, dynamic>.from(raw);
      return CivilizationEchoResult.fromMap({
        // 舊模型仍要求 runId；伺服器已不保存或回傳 runId。
        'runId': '',
        'rewards': data['rewards'] ?? const <String, int>{},
        'experienceAwarded': data['experienceAwarded'] ?? 0,
        'totalExperience': data['totalExperience'] ?? 0,
        'alreadyClaimed': data['alreadyClaimed'] == true,
      });
    } on FirebaseFunctionsException catch (error) {
      throw RegionalEventException(_functionErrorMessage(error));
    } on RegionalEventException {
      rethrow;
    } catch (error, stackTrace) {
      debugPrint('文明回響 Function 結算錯誤：$error');
      debugPrintStack(stackTrace: stackTrace);
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'civilization_echo',
        operation: 'parse_settlement_response',
      );
      throw const RegionalEventException('文明回響結算發生異常，請確認網路後再試。');
    } finally {
      _settling = false;
      run.settling = false;
    }
  }

  static String _functionErrorMessage(FirebaseFunctionsException error) {
    final fallback = switch (error.code) {
      'unauthenticated' => '請重新登入後再結算。',
      'invalid-argument' => '文明回響結算資料不正確。',
      'not-found' => '找不到使用者資料。',
      'failed-precondition' => '目前無法結算這次文明回響。',
      'resource-exhausted' => '今天的文明回響次數已用完。',
      'deadline-exceeded' || 'unavailable' => '結算服務暫時沒有回應，請稍後重試。',
      _ => '文明回響結算失敗，請稍後重試。',
    };

    final message = error.message?.trim();
    return message == null || message.isEmpty ? fallback : message;
  }

  static int _stableHash(String value) {
    var hash = 0x811C9DC5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    return hash;
  }
}
