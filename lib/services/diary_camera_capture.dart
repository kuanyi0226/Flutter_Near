import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/painting.dart';
import 'package:image/image.dart' as img;

/// 點擊座標須還原到 BoxFit.cover 裁切前的直向預覽。
Offset diaryFocusPoint(Offset tap, Size viewport, double cameraAspectRatio) {
  final fitted = applyBoxFit(
    BoxFit.cover,
    Size(1, cameraAspectRatio),
    viewport,
  );
  final source = fitted.source;
  final x = (1 - source.width) / 2 + (tap.dx / viewport.width) * source.width;
  final y =
      (cameraAspectRatio - source.height) / 2 +
      (tap.dy / viewport.height) * source.height;
  return Offset(x.clamp(0.0, 1.0), (y / cameraAspectRatio).clamp(0.0, 1.0));
}

/// 快門只選擇已收到的幀；後續轉檔不得重新向相機取得照片。
class DiaryCameraCapture {
  CameraImage? _latest;
  DateTime? _receivedAt;

  void update(CameraImage frame, {DateTime? receivedAt}) {
    _latest = frame;
    _receivedAt = receivedAt ?? DateTime.now();
  }

  void clear() {
    _latest = null;
    _receivedAt = null;
  }

  DiaryCameraFrame? capture({
    required int rotation,
    required bool mirror,
    DateTime? now,
  }) {
    final frame = _latest;
    final receivedAt = _receivedAt;
    if (frame == null ||
        receivedAt == null ||
        (now ?? DateTime.now()).difference(receivedAt) >
            const Duration(milliseconds: 500)) {
      return null;
    }
    return DiaryCameraFrame(
      width: frame.width,
      height: frame.height,
      format: frame.format.group,
      planes: [
        for (final plane in frame.planes)
          DiaryCameraPlane(
            bytes: Uint8List.fromList(plane.bytes),
            rowStride: plane.bytesPerRow,
            pixelStride: plane.bytesPerPixel ?? 1,
          ),
      ],
      rotation: rotation,
      mirror: mirror,
    );
  }
}

class DiaryCameraPlane {
  final Uint8List bytes;
  final int rowStride;
  final int pixelStride;

  const DiaryCameraPlane({
    required this.bytes,
    required this.rowStride,
    required this.pixelStride,
  });
}

class DiaryCameraFrame {
  final int width;
  final int height;
  final ImageFormatGroup format;
  final List<DiaryCameraPlane> planes;
  final int rotation;
  final bool mirror;

  const DiaryCameraFrame({
    required this.width,
    required this.height,
    required this.format,
    required this.planes,
    required this.rotation,
    required this.mirror,
  });
}

Uint8List encodeDiaryCameraFrame(DiaryCameraFrame frame) {
  if (frame.width <= 0 || frame.height <= 0 || frame.planes.isEmpty) {
    throw const FormatException('相機預覽幀不完整');
  }
  img.Image image;
  if (frame.format == ImageFormatGroup.bgra8888) {
    final plane = frame.planes.single;
    image = img.Image.fromBytes(
      width: frame.width,
      height: frame.height,
      bytes: plane.bytes.buffer,
      bytesOffset: plane.bytes.offsetInBytes,
      rowStride: plane.rowStride,
      order: img.ChannelOrder.bgra,
    );
  } else if (frame.format == ImageFormatGroup.yuv420 &&
      frame.planes.length == 3) {
    final yPlane = frame.planes[0];
    final uPlane = frame.planes[1];
    final vPlane = frame.planes[2];
    image = img.Image(width: frame.width, height: frame.height);
    for (var y = 0; y < frame.height; y++) {
      for (var x = 0; x < frame.width; x++) {
        final luminance =
            yPlane.bytes[y * yPlane.rowStride + x * yPlane.pixelStride];
        final u =
            uPlane.bytes[(y ~/ 2) * uPlane.rowStride +
                (x ~/ 2) * uPlane.pixelStride] -
            128;
        final v =
            vPlane.bytes[(y ~/ 2) * vPlane.rowStride +
                (x ~/ 2) * vPlane.pixelStride] -
            128;
        final luma = 1.164383 * (luminance - 16);
        image.setPixelRgb(
          x,
          y,
          (luma + 1.596027 * v).round().clamp(0, 255),
          (luma - 0.391762 * u - 0.812968 * v).round().clamp(0, 255),
          (luma + 2.017232 * u).round().clamp(0, 255),
        );
      }
    }
  } else {
    throw const FormatException('不支援的相機預覽格式');
  }
  if (frame.rotation != 0) {
    image = img.copyRotate(image, angle: frame.rotation);
  }
  if (frame.mirror) image = img.flipHorizontal(image);
  // 只作為送入既有 JPEG 壓縮流程的暫存，不必再花時間壓縮 PNG。
  return Uint8List.fromList(img.encodePng(image, level: 0));
}
