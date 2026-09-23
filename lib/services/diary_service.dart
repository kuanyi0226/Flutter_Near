import 'dart:convert';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as img;

import '../classes/station.dart';
import 'crash_reporting_service.dart';
import 'location_service.dart';

DateTime diaryTaipeiDate(DateTime value) =>
    value.toUtc().add(const Duration(hours: 8));

String diaryMonthKey(DateTime value) {
  final date = diaryTaipeiDate(value);
  return '${date.year}_${date.month.toString().padLeft(2, '0')}';
}

String diaryDayKey(DateTime value) {
  final date = diaryTaipeiDate(value);
  return '${date.year}${date.month.toString().padLeft(2, '0')}'
      '${date.day.toString().padLeft(2, '0')}';
}

/// 相機畫面和儲存照片共用中央 16:9 取景，固定輸出 1280x720 並移除 EXIF。
List<Object> encodeDiaryPhoto(Uint8List bytes, {double zoom = 1}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw const FormatException('無法讀取這張照片');
  final source = img.bakeOrientation(decoded);
  final safeZoom = zoom.isFinite ? zoom.clamp(1.0, 4.0) : 1.0;
  final frameWidth = math.min(source.width, (source.height * 16 / 9).floor());
  final cropWidth = math.max(1, (frameWidth / safeZoom).floor());
  final cropHeight = math.max(1, (cropWidth * 9 / 16).floor());
  final cropped = img.copyCrop(
    source,
    x: (source.width - cropWidth) ~/ 2,
    y: (source.height - cropHeight) ~/ 2,
    width: cropWidth,
    height: cropHeight,
  );
  final resized = img.copyResize(
    cropped,
    width: 1280,
    height: 720,
    interpolation: img.Interpolation.average,
  );
  final clean = img.Image(width: 1280, height: 720, numChannels: 3);
  img.compositeImage(clean, resized);
  return <Object>[
    Uint8List.fromList(img.encodeJpg(clean, quality: 82)),
    1280,
    720,
  ];
}

class DiaryException implements Exception {
  final String message;
  const DiaryException(this.message);
  @override
  String toString() => message;
}

class DiaryEntry {
  final String id;
  final String monthKey;
  final DateTime capturedAt;
  final String stationId;
  final String stationNameZh;
  final String stationNameEn;
  final double latitude;
  final double longitude;
  final String text;
  final String imageUrl;
  final String storagePath;
  final int imageWidth;
  final int imageHeight;

  const DiaryEntry({
    required this.id,
    required this.monthKey,
    required this.capturedAt,
    required this.stationId,
    required this.stationNameZh,
    required this.stationNameEn,
    required this.latitude,
    required this.longitude,
    required this.text,
    required this.imageUrl,
    required this.storagePath,
    required this.imageWidth,
    required this.imageHeight,
  });

  factory DiaryEntry.fromMap(
    String id,
    String monthKey,
    Map<String, dynamic> data,
  ) {
    final time = data['capturedAt'];
    if (time is! Timestamp ||
        data['stationId'] is! String ||
        data['imageUrl'] is! String ||
        data['storagePath'] is! String) {
      throw const FormatException('日記資料格式不正確');
    }
    return DiaryEntry(
      id: id,
      monthKey: monthKey,
      capturedAt: time.toDate(),
      stationId: data['stationId'] as String,
      stationNameZh: data['stationNameZh'] as String? ?? '',
      stationNameEn: data['stationNameEn'] as String? ?? '',
      latitude: (data['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (data['longitude'] as num?)?.toDouble() ?? 0,
      text: data['text'] as String? ?? '',
      imageUrl: data['imageUrl'] as String,
      storagePath: data['storagePath'] as String,
      imageWidth: (data['imageWidth'] as num?)?.toInt() ?? 16,
      imageHeight: (data['imageHeight'] as num?)?.toInt() ?? 9,
    );
  }
}

class DiaryDraft {
  final String ownerUid;
  final Station station;
  final DateTime capturedAt;
  final Uint8List photo;
  final int imageWidth;
  final int imageHeight;
  final String photoId;
  String? imageUrl;
  bool uploadStarted = false;
  bool committed = false;
  DiaryDraft({
    required this.ownerUid,
    required this.station,
    required this.capturedAt,
    required this.photo,
    required this.imageWidth,
    required this.imageHeight,
  }) : photoId =
           '${DateTime.now().microsecondsSinceEpoch}'
           '${math.Random.secure().nextInt(1000000).toString().padLeft(6, '0')}';
  String get monthKey => diaryMonthKey(capturedAt);
  String get id => '${diaryDayKey(capturedAt)}_${station.id}';
  String get storagePath =>
      'users/$ownerUid/diary/${diaryTaipeiDate(capturedAt).year}/$photoId.jpg';
}

class DiaryCompressedPhoto {
  final Uint8List bytes;
  final int width;
  final int height;
  const DiaryCompressedPhoto(this.bytes, this.width, this.height);
}

class DiaryService {
  static const maximumTextLength = 160;
  static const _environmentChannel = MethodChannel(
    'tw.near.social/diary_camera',
  );
  static final Uri _macFrameUrl = Uri.parse('http://127.0.0.1:48127/frame');
  static const _maximumPhotoBytes = 8 * 1024 * 1024;
  static final photoCache = CacheManager(
    Config(
      'near_diary_photos_v1',
      stalePeriod: const Duration(days: 15),
      maxNrOfCacheObjects: 200,
    ),
  );
  static final Set<String> _cleanedPaths = <String>{};

  static CollectionReference<Map<String, dynamic>> _months(String uid) =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('diary');

  static Future<T> _boundary<T>(
    String operation,
    Future<T> Function() action,
  ) => CrashReportingService.runBoundary(
    feature: 'diary',
    operation: operation,
    shouldReport: (error) =>
        error is! DiaryException &&
        CrashReportingService.shouldReportFirebaseBoundaryError(error),
    action: action,
  );

  static Future<void> requireAtStation(Station station) async {
    final position = await LocationService.getCurrentPosition();
    if (position == null ||
        position.accuracy > 100 ||
        Geolocator.distanceBetween(
              position.latitude,
              position.longitude,
              station.lat,
              station.lon,
            ) >
            station.radius) {
      throw const DiaryException('需要實際位於站點範圍內，才能拍攝或儲存日記。');
    }
  }

  static Future<DiaryCompressedPhoto> compressPhoto(
    Uint8List bytes, {
    double zoom = 1,
  }) => _boundary('compress_photo', () async {
    final encoded = await compute(
      (Uint8List photo) => encodeDiaryPhoto(photo, zoom: zoom),
      bytes,
    );
    return DiaryCompressedPhoto(
      encoded[0] as Uint8List,
      encoded[1] as int,
      encoded[2] as int,
    );
  });

  static bool isSimulatorEnvironment(Map<String, String> environment) =>
      environment.containsKey('SIMULATOR_UDID') ||
      environment.containsKey('IPHONE_SIMULATOR_ROOT');

  static Future<bool> usesMacCamera() async =>
      Platform.isIOS &&
      (isSimulatorEnvironment(Platform.environment) ||
          await _environmentChannel.invokeMethod<bool>('isSimulator') == true);

  /// 模擬器只讀本機鏡頭最新影格；沒有 Storage/Firestore 網路請求。
  static Future<Uint8List> loadMacCameraFrame({Uri? endpoint}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.getUrl(endpoint ?? _macFrameUrl);
      request.headers.set('X-Near-Camera-Client', 'near-ios-simulator');
      final response = await request.close().timeout(
        const Duration(seconds: 4),
      );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw const DiaryException('Mac 鏡頭尚未就緒，請稍後重試。');
      }
      if (response.headers.contentType?.mimeType != 'image/jpeg') {
        throw const DiaryException('Mac 鏡頭傳回的照片格式不正確。');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 4))) {
        bytes.add(chunk);
        if (bytes.length > _maximumPhotoBytes) {
          throw const DiaryException('Mac 鏡頭影格過大，無法使用。');
        }
      }
      final frame = bytes.takeBytes();
      if (frame.length < 4 ||
          frame[0] != 0xff ||
          frame[1] != 0xd8 ||
          frame[frame.length - 2] != 0xff ||
          frame[frame.length - 1] != 0xd9) {
        throw const DiaryException('Mac 鏡頭影格不完整。');
      }
      return frame;
    } on SocketException {
      throw const DiaryException(
        '無法連接 Mac 鏡頭。請先啟動 node tools/diary_mac_camera_bridge.mjs。',
      );
    } on TimeoutException {
      throw const DiaryException('等待 Mac 鏡頭逾時，請確認相機權限。');
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<DiaryEntry>> loadMonth(String uid, String monthKey) =>
      _boundary('load_month', () async {
        final doc = await _months(uid).doc(monthKey).get();
        final raw = doc.data()?['entries'];
        if (raw is! Map) return <DiaryEntry>[];
        final entries = <DiaryEntry>[];
        for (final item in raw.entries) {
          if (item.value is! Map) continue;
          final value = Map<String, dynamic>.from(item.value as Map);
          if (value['deleted'] == true) {
            final path = value['storagePath'];
            if (FirebaseAuth.instance.currentUser?.uid == uid &&
                path is String &&
                !_cleanedPaths.contains(path)) {
              await _deletePhoto(path);
            }
            continue;
          }
          entries.add(DiaryEntry.fromMap(item.key.toString(), monthKey, value));
        }
        entries.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
        return entries;
      });

  static Future<void> save(DiaryDraft draft, String text) =>
      _boundary('save', () async {
        if (FirebaseAuth.instance.currentUser?.uid != draft.ownerUid) {
          throw const DiaryException('登入狀態已改變，請重新拍攝。');
        }
        if (text.trim().length > maximumTextLength) {
          throw const DiaryException('日記最多 160 字。');
        }
        await requireAtStation(draft.station);
        final now = DateTime.now().toUtc();
        final todayKey = diaryDayKey(now);
        if (diaryDayKey(draft.capturedAt) != todayKey) {
          throw const DiaryException('日期已經改變，請重新拍攝今天的照片。');
        }
        final ref = FirebaseStorage.instance.ref(draft.storagePath);
        if (draft.imageUrl == null) {
          // 同一張照片重試時不覆寫，避免回應遺失後產生重複上傳。
          if (draft.uploadStarted) {
            try {
              draft.imageUrl = await ref.getDownloadURL();
            } on FirebaseException catch (error) {
              if (error.code != 'object-not-found') rethrow;
            }
          }
          if (draft.imageUrl == null) {
            draft.uploadStarted = true;
            await ref.putData(
              draft.photo,
              SettableMetadata(
                contentType: 'image/jpeg',
                customMetadata: {'ownerUid': draft.ownerUid},
              ),
            );
            draft.imageUrl = await ref.getDownloadURL();
          }
        }
        final firestore = FirebaseFirestore.instance;
        final monthRef = _months(draft.ownerUid).doc(draft.monthKey);
        final statusRef = firestore
            .collection('stations')
            .doc(draft.station.id)
            .collection('station_status')
            .doc('status');
        await firestore.runTransaction((transaction) async {
          final snapshot = await transaction.get(monthRef);
          final statusSnapshot = await transaction.get(statusRef);
          final data = snapshot.data() ?? <String, dynamic>{};
          final entries = Map<String, dynamic>.from(
            data['entries'] as Map? ?? const {},
          );
          final previous = entries[draft.id];
          if (previous != null) {
            if (previous is Map &&
                previous['deleted'] != true &&
                previous['storagePath'] == draft.storagePath) {
              return;
            }
            throw const DiaryException('今天已經在這座站點留下日記了。');
          }
          final statusData = Map<String, dynamic>.from(
            statusSnapshot.data() ?? const <String, dynamic>{},
          );
          final rawDiaryUsers = statusData['diaryDateKey'] == todayKey
              ? statusData['diaryUserIds']
              : const <dynamic>[];
          final diaryUserIds = rawDiaryUsers is List
              ? rawDiaryUsers.whereType<String>().toList(growable: true)
              : <String>[];
          if (diaryUserIds.contains(draft.ownerUid)) {
            throw const DiaryException('今天已經在這座站點拍照寫過日記了。');
          }
          diaryUserIds.add(draft.ownerUid);

          entries[draft.id] = <String, dynamic>{
            'capturedAt': Timestamp.fromDate(draft.capturedAt),
            'stationId': draft.station.id,
            'stationNameZh': draft.station.nameZh,
            'stationNameEn': draft.station.nameEn,
            'latitude': draft.station.lat,
            'longitude': draft.station.lon,
            'text': text.trim(),
            'imageUrl': draft.imageUrl,
            'storagePath': draft.storagePath,
            'imageWidth': draft.imageWidth,
            'imageHeight': draft.imageHeight,
          };
          // 單月一份文件，接近 Firestore 上限時拒絕追加，保留既有日記。
          final serialized = jsonEncode(
            entries,
            toEncodable: (value) => value is Timestamp
                ? value.millisecondsSinceEpoch
                : value.toString(),
          );
          if (utf8.encode(serialized).length > 800 * 1024) {
            throw const DiaryException('本月日記已達容量上限，無法再新增。');
          }
          statusData['diaryDateKey'] = todayKey;
          statusData['diaryUserIds'] = diaryUserIds;
          transaction.set(statusRef, statusData);
          transaction.set(monthRef, {
            'entries': entries,
            'monthKey': draft.monthKey,
            'lastChangedId': draft.id,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        });
        draft.committed = true;
      });

  static Future<bool> discard(DiaryDraft draft) =>
      _boundary('discard', () async {
        if (!draft.uploadStarted || draft.committed) return true;
        // 寫入回應不明時必須查伺服器，不能誤刪已成功儲存的相片。
        final snapshot = await _months(
          draft.ownerUid,
        ).doc(draft.monthKey).get(const GetOptions(source: Source.server));
        final raw = snapshot.data()?['entries'];
        final entry = raw is Map ? raw[draft.id] : null;
        if (entry is Map &&
            entry['deleted'] != true &&
            entry['storagePath'] == draft.storagePath) {
          draft.committed = true;
          return true;
        }
        return _deletePhoto(draft.storagePath);
      });

  static Future<bool> delete(String uid, DiaryEntry entry) => _boundary(
    'delete',
    () async {
      if (FirebaseAuth.instance.currentUser?.uid != uid) {
        throw const DiaryException('只有本人可以刪除日記。');
      }
      final ref = _months(uid).doc(entry.monthKey);
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(ref);
        final entries = Map<String, dynamic>.from(
          snapshot.data()?['entries'] as Map? ?? const {},
        );
        final previous = entries[entry.id];
        if (previous == null ||
            (previous is Map && previous['deleted'] == true)) {
          return;
        }
        entries[entry.id] = {'deleted': true, 'storagePath': entry.storagePath};
        transaction.set(ref, {
          'entries': entries,
          'monthKey': entry.monthKey,
          'lastChangedId': entry.id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
      final removed = await _deletePhoto(entry.storagePath);
      await photoCache.removeFile(entry.imageUrl);
      return removed;
    },
  );

  static Future<bool> _deletePhoto(String path) async {
    try {
      await FirebaseStorage.instance.ref(path).delete();
      _cleanedPaths.add(path);
      return true;
    } on FirebaseException catch (error, stack) {
      if (error.code == 'object-not-found') {
        _cleanedPaths.add(path);
        return true;
      }
      await CrashReportingService.recordCaughtError(
        error,
        stack,
        feature: 'diary',
        operation: 'delete_photo',
      );
      return false;
    }
  }
}
