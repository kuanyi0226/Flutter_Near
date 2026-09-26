import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:nsfw_detect/nsfw_detect.dart';

import 'crash_reporting_service.dart';

class GuardException implements Exception {
  final String message;
  const GuardException(this.message);

  @override
  String toString() => message;
}

/// 前端內容審核的共用入口。
///
/// 目前只提供 OpenNSFW2 簡單照片審核；後續文字、影片審核可沿用此服務，
/// 避免各功能自行管理模型生命週期與錯誤處理。
class GuardService {
  GuardService._();

  // 依 iOS OpenNSFW2 實測校準：明確裸露樣本可能只落在 0.44～0.70，
  // 正常自拍則低於 0.01。使用 0.35 優先攔截裸露內容，同時保留差距。
  static const double nsfwThreshold = 0.35;
  static Future<void>? _preloadFuture;

  /// 提前準備 OpenNSFW2。iOS 使用內建模型；Android 缺少模型時會下載一次。
  static Future<void> preload() {
    final existing = _preloadFuture;
    if (existing != null) return existing;
    final created = _initializeModel();
    _preloadFuture = created;
    return created;
  }

  static Future<void> _initializeModel() async {
    try {
      await NsfwDetector.instance.init(
        const NsfwInitOptions(
          preloadModels: <String>[ModelIds.openNsfw2],
          downloadIfMissing: <String>[ModelIds.openNsfw2],
          tolerateModelErrors: false,
          defaultThreshold: nsfwThreshold,
        ),
      );
    } catch (_) {
      _preloadFuture = null;
      rethrow;
    }
  }

  /// 簡單照片審核：回傳 OpenNSFW2 的 NSFW 信心分數（0.0～1.0）。
  static Future<double> simplePhotoAudit(Uint8List photo) async {
    try {
      await preload();

      // OpenNSFW2 會把整張照片縮至 224×224；寬幅照片中的局部裸露可能因此
      // 變得太小而漏判。先掃描原圖，再掃描四個互相重疊的局部視野，取最高
      // 分數。所有推論仍在裝置端完成，不會增加 Storage 上傳。
      final views = _buildAuditViews(photo);
      var highestScore = 0.0;
      for (var index = 0; index < views.length; index++) {
        final result = await NsfwDetector.instance.scanBytes(
          views[index],
          modelId: ModelIds.openNsfw2,
          confidenceThreshold: nsfwThreshold,
        );
        if (result.status != ScanStatus.completed) {
          throw GuardException(result.errorMessage ?? '圖片審核失敗，請稍後再試。');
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
            '[GuardService] OpenNSFW2 view=${index + 1}/${views.length} '
            'nsfw_score=${score.toStringAsFixed(6)} labels=[$labels]',
          );
        }

        if (highestScore > nsfwThreshold) break;
      }

      if (kDebugMode) {
        debugPrint(
          '[GuardService] OpenNSFW2 final_nsfw_score='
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
      throw const GuardException('圖片審核失敗，請稍後再試。');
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
