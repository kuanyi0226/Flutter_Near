// lib/services/station/station_law_service.dart
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../crash_reporting_service.dart';
import '../station_service.dart';

/// 提案類型。
///
/// 之後若要新增新的投票事項，請新增 enum 值，並在：
/// 1. [StationLawService.propose...] 中建立對應資料
/// 2. Widget 中新增對應表單與卡片
/// 3. Cloud Functions 中新增通過後的處理器
enum StationProposalType { generalLaw, stampAmendment, repealLaw }

extension StationProposalTypeX on StationProposalType {
  String get firestoreValue {
    switch (this) {
      case StationProposalType.generalLaw:
        return 'general_law';
      case StationProposalType.stampAmendment:
        return 'stamp_amendment';
      case StationProposalType.repealLaw:
        return 'repeal_law';
    }
  }
}

/// 紀念章提案所需資料。
class StampProposalDraft {
  final String stationNameZh;
  final Uint8List sourceImageBytes;
  final int themeColorValue;
  final bool applyBinaryProcessing;
  final int threshold;

  const StampProposalDraft({
    required this.stationNameZh,
    required this.sourceImageBytes,
    required this.themeColorValue,
    this.applyBinaryProcessing = true,
    this.threshold = 150,
  });
}

class StationLawService {
  static const int minimumVotesToPass = 5;

  final String stationId;
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  StationLawService({
    required this.stationId,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance;

  DocumentReference<Map<String, dynamic>> get _registryDoc => _db
      .collection('stations')
      .doc(stationId)
      .collection('laws')
      .doc('registry');

  Stream<DocumentSnapshot<Map<String, dynamic>>> streamLaws() {
    return _registryDoc.snapshots();
  }

  /// 僅在 Widget 初始化時讀取一次公民資格。
  Future<bool> checkCitizenship(String userId) async {
    try {
      final doc = await _db
          .collection('stations')
          .doc(stationId)
          .collection('mascot')
          .doc('current')
          .get();

      if (!doc.exists) return false;

      final fedHistory =
          doc.data()?['fedHistory'] as Map<dynamic, dynamic>? ?? const {};
      final feeds = (fedHistory[userId] as num?)?.toInt() ?? 0;
      return feeds >= 10;
    } catch (_) {
      return false;
    }
  }

  /// 從 StationService 的本地 JSON 快取取得站點中文名稱。
  ///
  /// 不再為了名稱讀取 Firestore，因此不會增加 Firebase usage。
  Future<String> getStationNameZh() async {
    try {
      await StationService.ensureLoaded();
      final station = StationService.getStationById(stationId);
      final nameZh = station?.nameZh.trim() ?? '';

      if (nameZh.isNotEmpty) {
        return nameZh;
      }
    } catch (error) {
      debugPrint('[StationLawService] StationService 取得站點名稱失敗：$error');
    }

    return stationId;
  }

  /// 一般法律與罷黜法律沿用原本的提案流程。
  Future<void> proposeLaw({
    required String userId,
    required String userName,
    required String title,
    required String content,
    bool isRepeal = false,
    String? targetLawId,
  }) async {
    final type = isRepeal
        ? StationProposalType.repealLaw
        : StationProposalType.generalLaw;

    await _createProposalWithItemTransaction(
      userId: userId,
      proposal: _buildBaseProposal(
        proposalType: type,
        userId: userId,
        userName: userName,
        title: title,
        content: content,
        isRepeal: isRepeal,
        targetLawId: targetLawId,
      ),
    );
  }

  /// 建立「紀念章修改條例」。
  ///
  /// 流程：
  /// 1. 在 Flutter 本機將圖片縮放為 256×256。
  /// 2. 依設定轉成高對比、單色、透明背景的印章 PNG。
  /// 3. 上傳到 stamps/voting/。
  /// 4. 以 Transaction 扣除共鳴議案並寫入 registry。
  ///
  /// 若第 4 步失敗，會刪除剛上傳的暫存圖片，避免孤兒檔案。
  Future<void> proposeStampAmendment({
    required String userId,
    required String userName,
    required String title,
    required String content,
    required StampProposalDraft draft,
  }) async {
    final now = DateTime.now();
    final proposalId = _newProposalId(
      prefix: 'stamp',
      userId: userId,
      now: now,
    );

    final processedBytes = processStampImage(
      sourceBytes: draft.sourceImageBytes,
      themeColorValue: draft.themeColorValue,
      applyBinaryProcessing: draft.applyBinaryProcessing,
      threshold: draft.threshold,
    );

    final votingPath = 'stamps/voting/${stationId}_$proposalId.png';
    final ref = _storage.ref(votingPath);

    try {
      await ref.putData(
        processedBytes,
        SettableMetadata(
          contentType: 'image/png',
          cacheControl: 'public,max-age=3600',
          customMetadata: <String, String>{
            'stationId': stationId,
            'proposalId': proposalId,
            'proposalType': StationProposalType.stampAmendment.firestoreValue,
          },
        ),
      );

      final proposal =
          _buildBaseProposal(
            proposalId: proposalId,
            proposalType: StationProposalType.stampAmendment,
            userId: userId,
            userName: userName,
            title: title,
            content: content,
            isRepeal: false,
          )..addAll(<String, dynamic>{
            'stamp': <String, dynamic>{
              'votingStoragePath': votingPath,
              'themeColor': draft.themeColorValue,
              'stationNameZh': draft.stationNameZh,
              'exampleDate': '20260901',
              'width': 256,
              'height': 256,
              'binaryProcessed': draft.applyBinaryProcessing,
              'threshold': draft.threshold,
            },
          });

      await _createProposalWithItemTransaction(
        userId: userId,
        proposal: proposal,
      );
    } catch (error, stackTrace) {
      try {
        await ref.delete();
      } catch (_) {
        // 不覆蓋原始錯誤。
      }
      if (CrashReportingService.shouldReportFirebaseBoundaryError(error)) {
        await CrashReportingService.recordCaughtError(
          error,
          stackTrace,
          feature: 'station_law',
          operation: 'propose_stamp_upload_transaction',
        );
      }
      rethrow;
    }
  }

  /// 在本機把圖片處理成 256×256 PNG。
  ///
  /// [applyBinaryProcessing] 為 true 時：
  /// - 先轉灰階
  /// - 使用 [threshold] 產生高對比二元遮罩
  /// - 深色區域套用 [themeColorValue]
  /// - 淺色區域變透明
  ///
  /// 為 false 時仍會縮放並依亮度套用主題色透明度，保持單色印章外觀。
  Uint8List processStampImage({
    required Uint8List sourceBytes,
    required int themeColorValue,
    required bool applyBinaryProcessing,
    int threshold = 150,
  }) {
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw Exception('無法解析選擇的圖片，請改用 JPG 或 PNG。');
    }

    final oriented = img.bakeOrientation(decoded);
    final resized = img.copyResizeCropSquare(oriented, size: 256);
    final output = img.Image(width: 256, height: 256, numChannels: 4);

    final red = (themeColorValue >> 16) & 0xFF;
    final green = (themeColorValue >> 8) & 0xFF;
    final blue = themeColorValue & 0xFF;
    final normalizedThreshold = threshold.clamp(1, 254);

    for (var y = 0; y < 256; y++) {
      for (var x = 0; x < 256; x++) {
        final pixel = resized.getPixel(x, y);
        final luminance = (0.299 * pixel.r + 0.587 * pixel.g + 0.114 * pixel.b)
            .round();

        if (applyBinaryProcessing) {
          final alpha = luminance < normalizedThreshold ? 255 : 0;
          output.setPixelRgba(x, y, red, green, blue, alpha);
        } else {
          final alpha = (255 - luminance).clamp(0, 255);
          output.setPixelRgba(x, y, red, green, blue, alpha);
        }
      }
    }

    return Uint8List.fromList(img.encodePng(output, level: 9));
  }

  /// 投票。沿用單一 registry document，避免每張卡片產生額外 listener。
  Future<void> voteLaw({
    required String lawId,
    required String userId,
    required bool support,
  }) async {
    final voteField = support ? 'supportVotes' : 'opposeVotes';

    await _registryDoc.set(<String, dynamic>{
      'laws': <String, dynamic>{
        lawId: <String, dynamic>{
          voteField: FieldValue.increment(1),
          'votedUsers': FieldValue.arrayUnion(<String>[userId]),
        },
      },
    }, SetOptions(merge: true));
  }

  /// 投票時間結束後結算。
  ///
  /// 所有類型都必須：
  /// - 總投票人數至少 5
  /// - 支持票大於反對票
  ///
  /// 紀念章條例通過後不會進入 active，而是進入
  /// `approved_pending_finalize`，交由 Cloud Functions 搬移 Storage 圖片，
  /// 並更新 stations/{stationId}/laws/stamp。
  Future<void> settleLawIfExpired(
    String lawId,
    Map<String, dynamic> lawData,
  ) async {
    final support = (lawData['supportVotes'] as num?)?.toInt() ?? 0;
    final oppose = (lawData['opposeVotes'] as num?)?.toInt() ?? 0;
    final totalVotes = support + oppose;

    final isRepeal = lawData['isRepeal'] == true;
    final targetLawId = lawData['targetLawId'] as String? ?? '';
    final proposalType =
        lawData['proposalType'] as String? ??
        (isRepeal
            ? StationProposalType.repealLaw.firestoreValue
            : StationProposalType.generalLaw.firestoreValue);

    final passed = totalVotes >= minimumVotesToPass && support > oppose;

    String newStatus;
    if (!passed) {
      newStatus = totalVotes < minimumVotesToPass
          ? 'rejected_insufficient_votes'
          : 'rejected';
    } else if (proposalType ==
        StationProposalType.stampAmendment.firestoreValue) {
      newStatus = 'approved_pending_finalize';
    } else if (isRepeal) {
      newStatus = 'repealed_success';
    } else {
      newStatus = 'active';
    }

    final updates = <String, dynamic>{
      lawId: <String, dynamic>{
        'status': newStatus,
        'settledAt': FieldValue.serverTimestamp(),
        'totalVotes': totalVotes,
        'minimumVotesRequired': minimumVotesToPass,
      },
    };

    if (isRepeal && passed && targetLawId.isNotEmpty) {
      updates[targetLawId] = <String, dynamic>{'status': 'repealed'};
    }

    await _registryDoc.set(<String, dynamic>{
      'laws': updates,
    }, SetOptions(merge: true));
  }

  Map<String, dynamic> _buildBaseProposal({
    String? proposalId,
    required StationProposalType proposalType,
    required String userId,
    required String userName,
    required String title,
    required String content,
    required bool isRepeal,
    String? targetLawId,
  }) {
    final now = DateTime.now();
    final lawId =
        proposalId ?? _newProposalId(prefix: 'law', userId: userId, now: now);

    final noticeEndTime = now.add(const Duration(days: 7));
    final votingEndTime = noticeEndTime.add(const Duration(days: 3));

    return <String, dynamic>{
      'id': lawId,
      'proposalType': proposalType.firestoreValue,
      'title': title,
      'content': content,
      'proposerId': userId,
      'proposerName': userName,
      'isRepeal': isRepeal,
      'targetLawId': targetLawId ?? '',
      'status': 'pending',
      'proposeTime': Timestamp.fromDate(now),
      'noticeEndTime': Timestamp.fromDate(noticeEndTime),
      'votingEndTime': Timestamp.fromDate(votingEndTime),
      'supportVotes': 0,
      'opposeVotes': 0,
      'votedUsers': <String>[],
      'minimumVotesRequired': minimumVotesToPass,
    };
  }

  Future<void> _createProposalWithItemTransaction({
    required String userId,
    required Map<String, dynamic> proposal,
  }) async {
    final userRef = _db.collection('users').doc(userId);
    String? errorMessage;

    await _db.runTransaction((transaction) async {
      final userDoc = await transaction.get(userRef);
      if (!userDoc.exists) {
        errorMessage = '找不到使用者資料';
        return;
      }

      final inventory =
          userDoc.data()?['inventory'] as Map<String, dynamic>? ?? const {};
      final proposalCount =
          (inventory['[item]resonance_proposal'] as num?)?.toInt() ?? 0;

      if (proposalCount < 1) {
        errorMessage = '缺乏道具 [共鳴議案]，無法進行提案。';
        return;
      }

      transaction.set(userRef, <String, dynamic>{
        'inventory': <String, dynamic>{
          '[item]resonance_proposal': FieldValue.increment(-1),
        },
      }, SetOptions(merge: true));

      transaction.set(_registryDoc, <String, dynamic>{
        'laws': <String, dynamic>{proposal['id'] as String: proposal},
      }, SetOptions(merge: true));
    });

    if (errorMessage != null) {
      throw Exception(errorMessage);
    }
  }

  String _newProposalId({
    required String prefix,
    required String userId,
    required DateTime now,
  }) {
    final random = Random.secure()
        .nextInt(0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0');
    final shortUser = userId.length <= 5 ? userId : userId.substring(0, 5);
    return '${prefix}_${now.millisecondsSinceEpoch}_${shortUser}_$random';
  }
}
