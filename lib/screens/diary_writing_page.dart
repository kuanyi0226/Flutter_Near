import 'dart:async';

import 'package:camera/camera.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../classes/station.dart';
import '../materials/app_colors.dart';
import '../services/achievement_service.dart';
import '../services/crash_reporting_service.dart';
import '../services/diary_camera_capture.dart';
import '../services/diary_service.dart';
import '../services/guard_service.dart';

class DiaryWritingPage extends StatefulWidget {
  final Station station;
  const DiaryWritingPage({super.key, required this.station});

  @override
  State<DiaryWritingPage> createState() => _DiaryWritingPageState();
}

class _DiaryWritingPageState extends State<DiaryWritingPage>
    with WidgetsBindingObserver {
  final _text = TextEditingController();
  CameraController? _camera;
  Future<void>? _cameraDisposal;
  final _mobileCapture = DiaryCameraCapture();
  Uint8List? _macFrame;
  final _macPreview = ValueNotifier<Uint8List?>(null);
  Timer? _frameTimer;
  Timer? _focusIndicatorTimer;
  DiaryDraft? _draft;
  DiaryDraft? _auditingDraft;
  Future<double>? _photoAuditFuture;
  bool _macCamera = false;
  bool _busy = false;
  bool _saving = false;
  bool _leaving = false;
  bool _canPop = false;
  bool _cameraLoading = true;
  bool _appActive = true;
  bool _focusing = false;
  String? _cameraError;
  double _zoom = 1;
  double _pinchStartZoom = 1;
  double _maximumZoom = 4;
  Offset? _focusIndicator;
  int _macFailures = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(GuardService.preload().catchError((_) {}));
    _startCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appActive = state == AppLifecycleState.resumed;
    if (!_appActive) {
      _frameTimer?.cancel();
      _mobileCapture.clear();
      final camera = _camera;
      _camera = null;
      if (camera != null) {
        _cameraDisposal = _disposeCamera(camera);
        unawaited(_cameraDisposal!);
      }
    } else if (_draft == null) {
      _startCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _frameTimer?.cancel();
    _focusIndicatorTimer?.cancel();
    _mobileCapture.clear();
    final camera = _camera;
    if (camera != null) unawaited(_disposeCamera(camera));
    _macPreview.dispose();
    _text.dispose();
    super.dispose();
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _disposeCamera(CameraController camera) async {
    try {
      if (camera.value.isStreamingImages) await camera.stopImageStream();
    } catch (error, stack) {
      await CrashReportingService.recordCaughtError(
        error,
        stack,
        feature: 'diary',
        operation: 'camera_stop_frames',
      );
    }
    try {
      await camera.dispose();
    } catch (error, stack) {
      await CrashReportingService.recordCaughtError(
        error,
        stack,
        feature: 'diary',
        operation: 'camera_dispose',
      );
    }
  }

  Future<void> _startCamera() async {
    if (!mounted || !_appActive) return;
    _frameTimer?.cancel();
    setState(() {
      _cameraLoading = true;
      _cameraError = null;
      _macFrame = null;
      _macPreview.value = null;
      _mobileCapture.clear();
    });
    CameraController? initializingCamera;
    try {
      // 原生相機資源共用，必須先完成舊鏡頭釋放再建立新的控制器。
      await _cameraDisposal;
      final previous = _camera;
      _camera = null;
      if (previous != null) await _disposeCamera(previous);
      if (!mounted || !_appActive) return;
      _macCamera = await DiaryService.usesMacCamera();
      if (_macCamera) {
        if (mounted && _appActive && _draft == null) await _pollMacFrame();
        return;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw const DiaryException('找不到可用的相機。');
      final selected = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        selected,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: defaultTargetPlatform == TargetPlatform.iOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.yuv420,
      );
      initializingCamera = controller;
      await controller.initialize();
      await controller.lockCaptureOrientation(DeviceOrientation.portraitUp);
      await controller.setFlashMode(FlashMode.off);
      final maxZoom = await controller.getMaxZoomLevel();
      if (!mounted || !_appActive) {
        await _disposeCamera(controller);
        return;
      }
      _camera = controller;
      await _startMobileFrames(controller);
      if (!mounted || !_appActive || !identical(_camera, controller)) return;
      setState(() {
        _maximumZoom = maxZoom.clamp(1.0, 4.0);
        _zoom = 1;
        _cameraLoading = false;
      });
    } catch (error, stack) {
      if (initializingCamera != null) {
        if (identical(_camera, initializingCamera)) _camera = null;
        await _disposeCamera(initializingCamera);
      }
      if (error is! DiaryException) {
        await CrashReportingService.recordCaughtError(
          error,
          stack,
          feature: 'diary',
          operation: 'camera_preview',
        );
      }
      if (mounted) {
        setState(() {
          _cameraLoading = false;
          _cameraError = error is DiaryException
              ? error.message
              : '無法開啟相機，請檢查權限後重試。';
        });
      }
    }
  }

  Future<void> _startMobileFrames(CameraController camera) async {
    _mobileCapture.clear();
    await camera.startImageStream((frame) {
      if (mounted &&
          _appActive &&
          !_busy &&
          _draft == null &&
          identical(_camera, camera)) {
        _mobileCapture.update(frame);
      }
    });
  }

  Future<void> _pollMacFrame() async {
    if (!mounted || !_appActive || _draft != null || !_macCamera || _busy) {
      return;
    }
    try {
      final frame = await DiaryService.loadMacCameraFrame();
      if (!mounted || !_appActive || _draft != null || _busy) return;
      _macFrame = frame;
      _macPreview.value = frame;
      _macFailures = 0;
      if (_cameraLoading || _cameraError != null) {
        setState(() {
          _cameraLoading = false;
          _cameraError = null;
        });
      }
    } catch (error) {
      _macFailures++;
      if (mounted && (_macFrame == null || _macFailures >= 3)) {
        setState(() {
          _cameraLoading = false;
          _cameraError = error is DiaryException
              ? error.message
              : 'Mac 鏡頭無法預覽。';
          _macFrame = null;
          _macPreview.value = null;
        });
      }
    }
    if (mounted && _appActive && _draft == null && !_busy) {
      _frameTimer = Timer(const Duration(milliseconds: 120), _pollMacFrame);
    }
  }

  void _changeZoom(double value) {
    if (_draft != null || _cameraLoading || _busy) return;
    final zoom = value.clamp(1.0, _maximumZoom);
    if ((zoom - _zoom).abs() < 0.01) return;
    setState(() => _zoom = zoom);
    final camera = _camera;
    if (camera != null) {
      unawaited(
        camera.setZoomLevel(zoom).catchError((Object _, StackTrace _) {
          if (mounted && _zoom == zoom) setState(() => _zoom = 1);
        }),
      );
    }
  }

  Future<void> _focusAt(Offset localPosition, Size previewSize) async {
    if (_draft != null ||
        _busy ||
        _focusing ||
        _cameraLoading ||
        _macCamera ||
        previewSize.isEmpty) {
      return;
    }
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) return;

    if (!camera.value.focusPointSupported) {
      _message('此鏡頭不支援點選對焦。');
      return;
    }
    final point = diaryFocusPoint(
      localPosition,
      previewSize,
      camera.value.aspectRatio,
    );
    _focusing = true;
    try {
      await camera.setFocusPoint(point);
      // iOS 的 locked 會在指定位置執行一次自動對焦，而非只移動框框。
      await camera.setFocusMode(FocusMode.locked);
      if (!mounted || !_appActive || _busy || !identical(_camera, camera)) {
        return;
      }
      _focusIndicatorTimer?.cancel();
      setState(() => _focusIndicator = localPosition);
      _focusIndicatorTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) setState(() => _focusIndicator = null);
      });
    } catch (error, stack) {
      if (!mounted || !_appActive || !identical(_camera, camera)) return;
      await CrashReportingService.recordCaughtError(
        error,
        stack,
        feature: 'diary',
        operation: 'camera_focus',
      );
      _message('對焦失敗，請再點一下拍照區域。');
    } finally {
      _focusing = false;
    }
  }

  Future<void> _takePhoto() async {
    if (_busy || _draft != null || _cameraLoading) return;
    final capturedAt = DateTime.now().toUtc();
    final frameAtTap = _macCamera ? _macFrame : null;
    final camera = _camera;
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final mobileFrameAtTap = _macCamera || camera == null
        ? null
        : _mobileCapture.capture(
            rotation: isAndroid ? camera.description.sensorOrientation : 0,
            mirror:
                isAndroid &&
                camera.description.lensDirection == CameraLensDirection.front,
          );
    if (_macCamera) _frameTimer?.cancel();
    _focusIndicatorTimer?.cancel();
    setState(() {
      _busy = true;
      _focusIndicator = null;
    });
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw const DiaryException('請先登入。');
      final Uint8List photo;
      if (_macCamera) {
        photo = frameAtTap ?? (throw const DiaryException('Mac 鏡頭尚未就緒。'));
      } else {
        if (camera == null || !camera.value.isInitialized) {
          throw const DiaryException('相機尚未就緒。');
        }
        if (mobileFrameAtTap == null) {
          throw const DiaryException('相機畫面尚未就緒，請再試一次。');
        }
        await camera.stopImageStream();
        try {
          await camera.pausePreview();
        } on CameraException {
          // 不支援暫停的裝置仍使用已固定的幀，不重新觸發快門。
        }
        photo = await compute(encodeDiaryCameraFrame, mobileFrameAtTap);
      }
      final compressed = await DiaryService.compressPhoto(
        photo,
        zoom: _macCamera ? _zoom : 1,
      );
      if (!mounted) return;
      final draft = DiaryDraft(
        ownerUid: uid,
        station: widget.station,
        capturedAt: capturedAt,
        photo: compressed.bytes,
        imageWidth: compressed.width,
        imageHeight: compressed.height,
      );
      setState(() => _draft = draft);
      _preparePhoto(draft);
      _frameTimer?.cancel();
      _mobileCapture.clear();
    } catch (error, stack) {
      if (error is! DiaryException) {
        await CrashReportingService.recordCaughtError(
          error,
          stack,
          feature: 'diary',
          operation: 'camera_shutter',
        );
      }
      _message(error is DiaryException ? error.message : '無法拍照，請確認相機權限後重試。');
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        if (_macCamera && _draft == null) _pollMacFrame();
        if (!_macCamera &&
            _draft == null &&
            _appActive &&
            camera != null &&
            identical(_camera, camera)) {
          try {
            await camera.resumePreview();
            if (!camera.value.isStreamingImages) {
              await _startMobileFrames(camera);
            }
          } catch (error, stack) {
            await CrashReportingService.recordCaughtError(
              error,
              stack,
              feature: 'diary',
              operation: 'camera_resume',
            );
            if (mounted && _appActive) await _startCamera();
          }
        }
      }
    }
  }

  void _preparePhoto(DiaryDraft draft) {
    _auditingDraft = draft;
    final audit = GuardService.simplePhotoAudit(draft.photo);
    _photoAuditFuture = audit;
    unawaited(audit.then<void>((_) {}, onError: (_) {}));
  }

  Future<void> _retake() async {
    if (_busy || _draft == null) return;
    _auditingDraft = null;
    setState(() => _busy = true);
    try {
      if (!await DiaryService.discard(_draft!)) {
        throw const DiaryException('上一張照片尚未清除，請稍後再試。');
      }
      if (!mounted) return;
      setState(() {
        _draft = null;
        _auditingDraft = null;
        _photoAuditFuture = null;
        _zoom = 1;
        _busy = false;
        if (_macCamera) {
          _macFrame = null;
          _macPreview.value = null;
          _cameraLoading = true;
        }
      });
      if (_macCamera) {
        _pollMacFrame();
      } else if (_camera != null && _appActive) {
        try {
          await _camera!.resumePreview();
          await _camera!.setZoomLevel(1);
          await _camera!.setFocusMode(FocusMode.auto);
          await _startMobileFrames(_camera!);
        } catch (_) {
          await _startCamera();
        }
      } else {
        await _startCamera();
      }
    } catch (error) {
      _message(error is DiaryException ? error.message : '無法重新拍照，請稍後再試。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy || _draft == null) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _saving = true;
    });
    try {
      final draft = _draft!;
      if (!identical(_auditingDraft, draft) || _photoAuditFuture == null) {
        _preparePhoto(draft);
      }
      final nsfwScore = await _photoAuditFuture!;
      if (!mounted || !identical(_draft, draft)) return;
      if (nsfwScore > GuardService.nsfwThreshold) {
        setState(() {
          _draft = null;
          _auditingDraft = null;
          _photoAuditFuture = null;
          _zoom = 1;
          _busy = false;
          _saving = false;
          if (_macCamera) {
            _macFrame = null;
            _macPreview.value = null;
            _cameraLoading = true;
          }
        });
        if (_macCamera) {
          _pollMacFrame();
        } else if (_camera != null && _appActive) {
          try {
            await _camera!.resumePreview();
            await _camera!.setZoomLevel(1);
            await _camera!.setFocusMode(FocusMode.auto);
            await _startMobileFrames(_camera!);
          } catch (_) {
            await _startCamera();
          }
        } else {
          await _startCamera();
        }
        _message('照片含敏感畫面，請重新拍攝');
        return;
      }
      await DiaryService.save(draft, _text.text);
      await AchievementService.trackProgress(
        achievementId: 'travel_diary_count',
        count: 1,
      );
      if (!mounted) return;
      setState(() => _canPop = true);
      _message('日記儲存成功');
      Navigator.pop(context, true);
    } on GuardException catch (error) {
      _auditingDraft = null;
      _photoAuditFuture = null;
      _message('儲存日記時發生錯誤：${error.message}');
    } catch (error) {
      final detail = error is DiaryException ? error.message : error.toString();
      _message('儲存日記時發生錯誤：$detail');
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _saving = false;
        });
      }
    }
  }

  Future<void> _leave() async {
    if (_busy || _leaving) return;
    _leaving = true;
    try {
      if (_draft != null || _text.text.trim().isNotEmpty) {
        final discard = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.cardBackground,
            title: const Text('離開這篇日記？'),
            content: const Text('尚未儲存的照片與文字將不會保留。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('繼續編寫'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('離開'),
              ),
            ],
          ),
        );
        if (discard != true || !mounted) return;
        if (_draft != null) {
          _auditingDraft = null;
          try {
            if (!await DiaryService.discard(_draft!)) {
              _message('暫時無法確認照片狀態，請連線後再試。');
              return;
            }
          } catch (_) {
            _message('暫時無法確認照片狀態，請連線後再試。');
            return;
          }
        }
      }
      if (!mounted) return;
      setState(() => _canPop = true);
      Navigator.pop(context, false);
    } finally {
      _leaving = false;
    }
  }

  Widget _cameraFrame() {
    if (_draft != null) {
      return Image.memory(
        _draft!.photo,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    }
    if (_macCamera && _macFrame != null) {
      return ValueListenableBuilder<Uint8List?>(
        valueListenable: _macPreview,
        builder: (context, frame, _) => ClipRect(
          child: Transform.scale(
            scale: _zoom,
            child: frame == null
                ? const ColoredBox(color: Colors.black)
                : Image.memory(frame, fit: BoxFit.cover, gaplessPlayback: true),
          ),
        ),
      );
    }
    final camera = _camera;
    if (camera != null && camera.value.isInitialized) {
      return LayoutBuilder(
        builder: (context, size) {
          // CameraPreview 在直向裝置是 9:16；用 cover 與輸出的中心裁切一致。
          final portraitWidth = size.maxHeight / camera.value.aspectRatio;
          return ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: portraitWidth,
                height: size.maxHeight,
                child: CameraPreview(camera),
              ),
            ),
          );
        },
      );
    }
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: _cameraLoading
            ? const CircularProgressIndicator()
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      _cameraError ?? '相機無法使用',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.bodyText),
                    ),
                  ),
                  TextButton(onPressed: _startCamera, child: const Text('重試')),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _canPop,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _leave();
    },
    child: Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        foregroundColor: AppColors.titleText,
        title: const Text('留下旅行日記'),
        leading: IconButton(
          onPressed: _busy ? null : _leave,
          icon: const Icon(Icons.close),
        ),
        actions: [
          TextButton(
            onPressed: _busy || _draft == null ? null : _save,
            child: const Text('儲存'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
          children: [
            Text(
              widget.station.nameZh,
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (widget.station.nameEn.isNotEmpty)
              Text(
                widget.station.nameEn,
                style: const TextStyle(
                  color: AppColors.bodyText,
                  fontSize: 13,
                  height: 1.7,
                ),
              ),
            const SizedBox(height: 20),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                  onTapUp: (details) =>
                      _focusAt(details.localPosition, constraints.biggest),
                  onScaleStart: (_) => _pinchStartZoom = _zoom,
                  onScaleUpdate: (details) =>
                      _changeZoom(_pinchStartZoom * details.scale),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _cameraFrame(),
                        if (_focusIndicator case final point?)
                          Positioned(
                            left: point.dx - 18,
                            top: point.dy - 18,
                            child: IgnorePointer(
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: _draft == null
                  ? Semantics(
                      label: '拍照',
                      button: true,
                      child: IconButton.filled(
                        onPressed:
                            _busy || _cameraLoading || _cameraError != null
                            ? null
                            : _takePhoto,
                        icon: const Icon(Icons.camera_alt_outlined, size: 28),
                        iconSize: 32,
                        padding: const EdgeInsets.all(16),
                      ),
                    )
                  : TextButton.icon(
                      onPressed: _busy ? null : _retake,
                      icon: const Icon(Icons.refresh),
                      label: const Text('重新拍攝'),
                    ),
            ),
            const SizedBox(height: 24),
            TextField(
              controller: _text,
              enabled: !_busy,
              minLines: 3,
              maxLines: 6,
              maxLength: DiaryService.maximumTextLength,
              style: const TextStyle(color: AppColors.titleText, height: 1.5),
              decoration: InputDecoration(
                hintText: '寫下此刻心情…',
                hintStyle: const TextStyle(color: AppColors.bodyText),
                filled: true,
                fillColor: AppColors.cardBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            if (_saving)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    SizedBox(width: 10),
                    Text(
                      '日記儲存中...',
                      style: TextStyle(color: AppColors.bodyText),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
