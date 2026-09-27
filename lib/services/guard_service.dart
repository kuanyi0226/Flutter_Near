import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:nsfw_detect/nsfw_detect.dart';

import 'crash_reporting_service.dart';

class GuardException implements Exception {
  final String message;
  const GuardException(this.message);

  @override
  String toString() => message;
}

/// 前端內容檢查的共用入口。
///
/// 目前只提供簡單照片檢查；後續文字、影片檢查可沿用此服務，
/// 避免各功能自行管理模型生命週期與錯誤處理。
class GuardService {
  GuardService._();

  // 依 iOS OpenNSFW2 實測校準：明確裸露樣本可能只落在 0.44～0.70，
  // 正常自拍則低於 0.01。使用 0.35 優先攔截裸露內容，同時保留差距。
  static const double nsfwThreshold = 0.35;
  static const String _androidModelId = 'near_open_nsfw2_v1';
  static const String _androidFallbackUrl =
      'https://firebasestorage.googleapis.com/v0/b/'
      'near-6dcb3.firebasestorage.app/o/'
      'resources%2Fmodels%2FOpenNSFW2%2Fandroid%2FOpenNSFW2-v1.tflite'
      '?alt=media&token=167ffebe-40c5-4d17-9ec3-16df3a0253c6';
  static const String _iosFallbackUrl =
      'https://firebasestorage.googleapis.com/v0/b/'
      'near-6dcb3.firebasestorage.app/o/'
      'resources%2Fmodels%2FOpenNSFW2%2Fios%2FOpenNSFW2-v1.mlmodelc.zip'
      '?alt=media&token=d925fbc1-e341-4171-870a-1b0db5f0023f';
  static const MethodChannel _androidModelChannel = MethodChannel(
    'tw.near.app/open_nsfw2_model',
  );
  static Future<void>? _preloadFuture;
  static String _photoModelId = ModelIds.openNsfw2;
  static bool _modelReady = false;

  /// 提前準備隨 App 安裝的 OpenNSFW2，不在預載階段啟動網路下載。
  static Future<void> preload() {
    if (_modelReady) return Future<void>.value();
    final existing = _preloadFuture;
    if (existing != null) return existing;
    final created = _initializeModel(allowStorageFallback: false);
    _preloadFuture = created;
    return created;
  }

  static Future<void> _ensureModelForAudit() async {
    try {
      await preload();
      return;
    } catch (_) {
      // install-time 模型缺失或損壞時，實際需要評分才啟動 Storage 備援。
    }
    if (_modelReady) return;
    final existing = _preloadFuture;
    if (existing != null) {
      await existing;
      return;
    }
    final created = _initializeModel(allowStorageFallback: true);
    _preloadFuture = created;
    await created;
  }

  static Future<void> _initializeModel({
    required bool allowStorageFallback,
  }) async {
    try {
      try {
        final modelId = await _prepareInstalledModel();
        await _preloadModel(modelId);
        _photoModelId = modelId;
      } catch (_) {
        if (!allowStorageFallback || !_supportsStorageFallback) rethrow;
        final modelId = await _prepareStorageFallbackModel();
        await _preloadModel(modelId);
        _photoModelId = modelId;
      }
      _modelReady = true;
    } catch (_) {
      _modelReady = false;
      _preloadFuture = null;
      rethrow;
    }
  }

  static bool get _supportsStorageFallback =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<String> _prepareInstalledModel() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return ModelIds.openNsfw2;
    }
    final path = await _androidModelChannel.invokeMethod<String>(
      'prepareBundledModel',
    );
    if (path == null || path.isEmpty) {
      throw const GuardException('裝置端照片模型無法使用。');
    }
    await _registerAndroidModel(path);
    return _androidModelId;
  }

  static Future<String> _prepareStorageFallbackModel() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      final path = await _androidModelChannel.invokeMethod<String>(
        'downloadFallbackModel',
        <String, Object?>{'url': _androidFallbackUrl},
      );
      if (path == null || path.isEmpty) {
        throw const GuardException('裝置端照片模型無法使用。');
      }
      await _registerAndroidModel(path);
      return _androidModelId;
    }

    await NsfwDetector.instance.setModelUrl(
      ModelIds.openNsfw2,
      _iosFallbackUrl,
    );
    final downloaded = await NsfwDetector.instance.downloadModel(
      ModelIds.openNsfw2,
      url: _iosFallbackUrl,
    );
    if (!downloaded) {
      throw const GuardException('裝置端照片模型無法使用。');
    }
    return ModelIds.openNsfw2;
  }

  static Future<void> _registerAndroidModel(String path) async {
    await NsfwDetector.instance.registerModel(
      ModelRegistration(
        id: _androidModelId,
        displayName: 'OpenNSFW2',
        assetPath: path,
        inputSize: 224,
        kind: ModelKind.classifier,
        classLabels: const <String>['safe', 'nudity'],
        version: '1.0',
        metadata: const <String, Object?>{
          'outputSize': 2,
          'framework': 'TFLite',
        },
      ),
    );
  }

  static Future<void> _preloadModel(String modelId) async {
    await NsfwDetector.instance.init(
      NsfwInitOptions(
        preloadModels: <String>[modelId],
        downloadIfMissing: const <String>[],
        tolerateModelErrors: false,
        defaultThreshold: nsfwThreshold,
      ),
    );
  }

  /// 簡單照片檢查：回傳目前平台模型的 NSFW 信心分數（0.0～1.0）。
  static Future<double> simplePhotoAudit(Uint8List photo) async {
    try {
      await _ensureModelForAudit();
      final modelId = _photoModelId;

      // 分類模型會把整張照片縮至 224×224；寬幅照片中的局部裸露可能因此
      // 變得太小而漏判。先掃描原圖，再掃描四個互相重疊的局部視野，取最高
      // 分數。所有推論仍在裝置端完成，不會增加 Storage 上傳。
      final views = _buildAuditViews(photo);
      var highestScore = 0.0;
      for (var index = 0; index < views.length; index++) {
        final result = await NsfwDetector.instance.scanBytes(
          views[index],
          modelId: modelId,
          confidenceThreshold: nsfwThreshold,
        );
        if (result.status != ScanStatus.completed) {
          throw GuardException(result.errorMessage ?? '照片內容檢查未完成。');
        }

        final score = math.max(
          result.confidenceFor(NsfwCategory.nudity),
          result.confidenceFor(NsfwCategory.explicitNudity),
        );
        highestScore = math.max(highestScore, score);

        if (kDebugMode) {
          final labels = result.labels
              .map(
                (label) =>
                    '${label.category.name}=${label.confidence.toStringAsFixed(6)}',
              )
              .join(', ');
          debugPrint(
            '[GuardService] model=$modelId view=${index + 1}/${views.length} '
            'nsfw_score=${score.toStringAsFixed(6)} labels=[$labels]',
          );
        }

        if (highestScore > nsfwThreshold) break;
      }

      if (kDebugMode) {
        debugPrint(
          '[GuardService] model=$modelId final_nsfw_score='
          '${highestScore.toStringAsFixed(6)} threshold=$nsfwThreshold',
        );
      }
      return highestScore;
    } on GuardException {
      rethrow;
    } catch (error, stackTrace) {
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'guard',
        operation: 'simple_photo_audit',
      );
      final detail = error.toString().trim();
      throw GuardException(detail.isEmpty ? '無法處理照片。' : detail);
    }
  }

  static List<Uint8List> _buildAuditViews(Uint8List photo) {
    final decoded = img.decodeImage(photo);
    if (decoded == null) return <Uint8List>[photo];

    final source = img.bakeOrientation(decoded);
    final cropWidth = math.max(1, (source.width * 0.68).round());
    final cropHeight = math.max(1, (source.height * 0.68).round());
    if (cropWidth >= source.width && cropHeight >= source.height) {
      return <Uint8List>[photo];
    }

    final maxX = source.width - cropWidth;
    final maxY = source.height - cropHeight;
    final positions = <(int, int)>[(0, 0), (maxX, 0), (0, maxY), (maxX, maxY)];
    final views = <Uint8List>[photo];
    for (final (x, y) in positions) {
      final crop = img.copyCrop(
        source,
        x: x,
        y: y,
        width: cropWidth,
        height: cropHeight,
      );
      views.add(Uint8List.fromList(img.encodeJpg(crop, quality: 88)));
    }
    return views;
  }
}
