import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../classes/artifact.dart';
import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../services/station/radio_service.dart';
import 'studio_instrument_download_dialog.dart';

/// 復古大喇叭唱片機。
///
/// [vinylArtifactIds] 只傳 artifact id；Widget 會透過 RadioService 做
/// SQLite -> Firestore -> SQLite 的 local-first 查表。
class TurntableWidget extends StatefulWidget {
  final List<String> vinylArtifactIds;
  final RadioService radioService;

  const TurntableWidget({
    super.key,
    required this.vinylArtifactIds,
    required this.radioService,
  });

  @override
  State<TurntableWidget> createState() => _TurntableWidgetState();
}

class _TurntableWidgetState extends State<TurntableWidget>
    with TickerProviderStateMixin {
  late final AnimationController _recordRotationController;
  late final AnimationController _armController;

  final List<CraftedArtifact> _vinyls = <CraftedArtifact>[];

  Timer? _progressTimer;
  CraftedArtifact? _insertedVinyl;
  DateTime? _playStartedAt;

  bool _loading = true;
  bool _buffering = false;
  bool _isPlaying = false;
  String? _error;
  int _positionMs = 0;
  int _durationMs = 0;

  String get _vinylImagePath =>
      InventoryDictionary.get(RadioService.miniVinylInventoryKey).imagePath;

  @override
  void initState() {
    super.initState();
    _recordRotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _armController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
      reverseDuration: const Duration(milliseconds: 480),
    );
    unawaited(_loadVinyls());
  }

  @override
  void dispose() {
    _progressTimer?.cancel();
    unawaited(widget.radioService.stopMusicPlayback(stopVoices: true));
    _recordRotationController.dispose();
    _armController.dispose();
    super.dispose();
  }

  Future<void> _loadVinyls() async {
    try {
      final vinyls = await widget.radioService.getVinylArtifacts(
        widget.vinylArtifactIds,
      );
      if (!mounted) return;
      setState(() {
        _vinyls
          ..clear()
          ..addAll(vinyls);
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '唱片資料載入失敗';
      });
    }
  }

  Future<void> _insertVinyl(CraftedArtifact artifact) async {
    if (_insertedVinyl?.id == artifact.id) return;
    await _stopPlayback(clearPosition: true, retractArm: true);
    if (!mounted) return;
    final duration =
        (artifact.craftData['recordedLengthMs'] as num?)?.toInt() ??
        RadioService.vinylMaxDurationMs;
    setState(() {
      _insertedVinyl = artifact;
      _durationMs = duration.clamp(0, RadioService.vinylMaxDurationMs).toInt();
      _positionMs = 0;
    });

    // 像真正唱片機：放上唱片後，唱臂自動落針並開始播放。
    await Future<void>.delayed(const Duration(milliseconds: 90));
    if (mounted) {
      await _startPlayback();
    }
  }

  Future<void> _ejectVinyl() async {
    await _stopPlayback(clearPosition: true, retractArm: true);
    if (!mounted) return;
    setState(() {
      _insertedVinyl = null;
      _positionMs = 0;
      _durationMs = 0;
    });
  }

  Future<void> _togglePlayback() async {
    if (_insertedVinyl == null || _buffering) return;
    if (_isPlaying) {
      await _stopPlayback(clearPosition: true, retractArm: true);
      return;
    }
    await _startPlayback();
  }

  Future<void> _startPlayback() async {
    final artifact = _insertedVinyl;
    if (artifact == null) return;

    setState(() {
      _buffering = true;
      _positionMs = 0;
    });

    try {
      await widget.radioService.stopMusicPlayback(stopVoices: true);
      await _armController.forward();
      if (!mounted) return;

      const startDelay = Duration(milliseconds: 120);
      final started = await widget.radioService.playMusicData(
        artifact.craftData,
        startDelay: startDelay,
        confirmInstrumentDownload: (instruments) =>
            showStudioInstrumentDownloadDialog(context, instruments),
        onCompleted: () {
          if (!mounted) return;
          unawaited(_handlePlaybackCompleted());
        },
      );

      if (!started) {
        await _armController.reverse();
        if (!mounted) return;
        setState(() {
          _buffering = false;
          _isPlaying = false;
        });
        return;
      }

      if (!mounted) return;
      _recordRotationController.repeat();
      _playStartedAt = DateTime.now().add(startDelay);
      _startProgressTimer();

      setState(() {
        _buffering = false;
        _isPlaying = true;
      });
    } catch (e) {
      await widget.radioService.stopMusicPlayback(stopVoices: true);
      await _armController.reverse();
      _recordRotationController.stop();
      if (!mounted) return;
      setState(() {
        _buffering = false;
        _isPlaying = false;
        _positionMs = 0;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('播放失敗：$e'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  void _startProgressTimer() {
    _progressTimer?.cancel();
    _progressTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (!mounted || !_isPlaying) return;
      final startedAt = _playStartedAt;
      if (startedAt == null) return;
      final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
      final next = elapsed.clamp(0, _durationMs).toInt();
      setState(() => _positionMs = next);
    });
  }

  Future<void> _handlePlaybackCompleted() async {
    _progressTimer?.cancel();
    _recordRotationController.stop();
    await _armController.reverse();
    if (!mounted) return;
    setState(() {
      _isPlaying = false;
      _buffering = false;
      _positionMs = 0;
      _playStartedAt = null;
    });
  }

  Future<void> _stopPlayback({
    required bool clearPosition,
    required bool retractArm,
  }) async {
    _progressTimer?.cancel();
    _playStartedAt = null;
    await widget.radioService.stopMusicPlayback(stopVoices: true);
    _recordRotationController.stop();
    if (retractArm) {
      await _armController.reverse();
    }
    if (!mounted) return;
    setState(() {
      _isPlaying = false;
      _buffering = false;
      if (clearPosition) _positionMs = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.9;

    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.backgroundDark,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              children: [
                _buildHeader(context),
                const SizedBox(height: 10),
                Expanded(
                  flex: 6,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      _recordRotationController,
                      _armController,
                    ]),
                    builder: (context, _) {
                      return _GramophoneView(
                        hasVinyl: _insertedVinyl != null,
                        vinylImagePath: _vinylImagePath,
                        recordTurns: _recordRotationController.value,
                        armProgress: _armController.value,
                        isPlaying: _isPlaying,
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                _buildNowPlaying(),
                const SizedBox(height: 10),
                Expanded(flex: 4, child: _buildVinylShelf()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        const Icon(Icons.speaker_rounded, color: Color(0xFFD7B56D)),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            '舊時代唱片機',
            style: TextStyle(
              color: AppColors.titleText,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        IconButton(
          tooltip: '關閉',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, color: AppColors.bodyText),
        ),
      ],
    );
  }

  Widget _buildNowPlaying() {
    final artifact = _insertedVinyl;
    final progress = _durationMs <= 0
        ? 0.0
        : (_positionMs / _durationMs).clamp(0.0, 1.0).toDouble();

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 46,
                height: 46,
                child: artifact == null
                    ? const DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.album_outlined,
                          color: Colors.white24,
                        ),
                      )
                    : _VinylAsset(imagePath: _vinylImagePath, size: 46),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: artifact == null
                    ? const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '唱盤目前是空的',
                            style: TextStyle(
                              color: AppColors.titleText,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 3),
                          Text(
                            '從下方唱片匣選一張黑膠放上唱盤',
                            style: TextStyle(
                              color: AppColors.bodyText,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            artifact.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.titleText,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '製作者：${artifact.creatorName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.bodyText,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
              ),
              if (artifact != null)
                IconButton(
                  tooltip: '取下唱片',
                  onPressed: _buffering ? null : () => unawaited(_ejectVinyl()),
                  icon: const Icon(Icons.eject_rounded),
                  color: AppColors.bodyText,
                ),
              const SizedBox(width: 4),
              FilledButton.icon(
                onPressed: artifact == null || _buffering
                    ? null
                    : () => unawaited(_togglePlayback()),
                icon: _buffering
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.backgroundDark,
                        ),
                      )
                    : Icon(
                        _isPlaying
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                      ),
                label: Text(
                  _buffering
                      ? '準備中'
                      : _isPlaying
                      ? '停止'
                      : '播放',
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: AppColors.backgroundDark,
                  disabledBackgroundColor: Colors.white10,
                  disabledForegroundColor: Colors.white30,
                ),
              ),
            ],
          ),
          if (artifact != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                minHeight: 3,
                value: _isPlaying ? progress : 0,
                color: AppColors.primaryBlue,
                backgroundColor: Colors.white10,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildVinylShelf() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primaryBlue),
      );
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: AppColors.bodyText)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                setState(() {
                  _loading = true;
                  _error = null;
                });
                unawaited(_loadVinyls());
              },
              child: const Text('重新載入'),
            ),
          ],
        ),
      );
    }

    if (_vinyls.isEmpty) {
      return const Center(
        child: Text(
          '目前沒有可播放的黑膠唱片',
          style: TextStyle(color: AppColors.bodyText),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 2, bottom: 8),
          child: Text(
            '唱片匣',
            style: TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.bold,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(
          child: ListView.separated(
            physics: const BouncingScrollPhysics(),
            itemCount: _vinyls.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final artifact = _vinyls[index];
              final inserted = artifact.id == _insertedVinyl?.id;
              return Material(
                color: inserted
                    ? AppColors.primaryBlue.withOpacity(0.10)
                    : AppColors.cardBackground,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: _buffering
                      ? null
                      : () => unawaited(_insertVinyl(artifact)),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 58,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: inserted
                            ? AppColors.primaryBlue
                            : Colors.white10,
                      ),
                    ),
                    child: Row(
                      children: [
                        _VinylAsset(imagePath: _vinylImagePath, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                artifact.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.titleText,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                artifact.stationName.isNotEmpty
                                    ? artifact.stationName
                                    : artifact.creatorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.bodyText,
                                  fontSize: 10,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          inserted ? '已放入' : '放上唱盤',
                          style: TextStyle(
                            color: inserted
                                ? AppColors.primaryBlue
                                : AppColors.bodyText,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _GramophoneView extends StatelessWidget {
  final bool hasVinyl;
  final String vinylImagePath;
  final double recordTurns;
  final double armProgress;
  final bool isPlaying;

  const _GramophoneView({
    required this.hasVinyl,
    required this.vinylImagePath,
    required this.recordTurns,
    required this.armProgress,
    required this.isPlaying,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final platter = math.min(w * 0.43, h * 0.58);
        final left = w * 0.12;
        final top = h * 0.33;
        final recordSize = platter * 0.80;

        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFF111016),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: Colors.white10),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _GramophoneBasePainter(
                    platterCenter: Offset(
                      left + platter / 2,
                      top + platter / 2,
                    ),
                    platterRadius: platter / 2,
                  ),
                ),
              ),
              if (hasVinyl)
                Positioned(
                  left: left + (platter - recordSize) / 2,
                  top: top + (platter - recordSize) / 2,
                  width: recordSize,
                  height: recordSize,
                  child: Transform.rotate(
                    angle: recordTurns * math.pi * 2,
                    child: _VinylAsset(
                      imagePath: vinylImagePath,
                      size: recordSize,
                      showRotationMark: true,
                    ),
                  ),
                ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _ToneArmPainter(
                    platterCenter: Offset(
                      left + platter / 2,
                      top + platter / 2,
                    ),
                    platterRadius: platter / 2,
                    progress: armProgress,
                    active: isPlaying,
                  ),
                ),
              ),
              Positioned(
                left: 14,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white10),
                  ),
                  child: Text(
                    hasVinyl
                        ? (isPlaying ? '33⅓ RPM · PLAYING' : '33⅓ RPM · READY')
                        : 'PLATTER EMPTY',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 9,
                      fontFamily: 'monospace',
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GramophoneBasePainter extends CustomPainter {
  final Offset platterCenter;
  final double platterRadius;

  _GramophoneBasePainter({
    required this.platterCenter,
    required this.platterRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final cabinetRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.035,
        size.height * 0.055,
        size.width * 0.93,
        size.height * 0.89,
      ),
      const Radius.circular(24),
    );

    final wood = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF5A2D1F), Color(0xFF2D1714), Color(0xFF6C3825)],
        stops: [0, 0.55, 1],
      ).createShader(cabinetRect.outerRect);
    canvas.drawRRect(cabinetRect, wood);

    final inner = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFBE8252).withOpacity(0.28);
    canvas.drawRRect(cabinetRect, inner);

    // 木紋
    final grain = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = const Color(0xFFE2B180).withOpacity(0.08);
    for (var i = 0; i < 9; i++) {
      final y = size.height * (0.13 + i * 0.085);
      final path = Path()
        ..moveTo(size.width * 0.07, y)
        ..cubicTo(
          size.width * 0.30,
          y - 8,
          size.width * 0.67,
          y + 10,
          size.width * 0.93,
          y - 3,
        );
      canvas.drawPath(path, grain);
    }

    // 黑色唱盤底座與金屬外圈。
    canvas.drawCircle(
      platterCenter,
      platterRadius * 1.05,
      Paint()..color = const Color(0xFF17171A),
    );
    canvas.drawCircle(
      platterCenter,
      platterRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = const Color(0xFFB9B9B9),
    );
    canvas.drawCircle(
      platterCenter,
      platterRadius * 0.93,
      Paint()..color = const Color(0xFF202024),
    );
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withOpacity(0.07);
    for (var i = 1; i <= 7; i++) {
      canvas.drawCircle(
        platterCenter,
        platterRadius * (0.18 + i * 0.09),
        groove,
      );
    }
    canvas.drawCircle(
      platterCenter,
      3.4,
      Paint()..color = const Color(0xFFD0D0D0),
    );

    // 復古大喇叭：俯視時以黃銅喇叭口與彎曲導音管呈現。
    final hornCenter = Offset(size.width * 0.78, size.height * 0.24);
    final hornOuter = Rect.fromCenter(
      center: hornCenter,
      width: size.width * 0.27,
      height: size.height * 0.25,
    );
    final hornPaint = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.15, -0.15),
        colors: [Color(0xFFFFE39A), Color(0xFFD4A94C), Color(0xFF7D5420)],
      ).createShader(hornOuter);
    canvas.drawOval(hornOuter, hornPaint);
    canvas.drawOval(
      hornOuter.deflate(8),
      Paint()..color = const Color(0xFF5B3A15),
    );
    canvas.drawOval(
      hornOuter.deflate(17),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFFE7C66C).withOpacity(0.55),
    );

    final pipePath = Path()
      ..moveTo(
        hornCenter.dx - size.width * 0.08,
        hornCenter.dy + size.height * 0.06,
      )
      ..cubicTo(
        size.width * 0.68,
        size.height * 0.34,
        size.width * 0.74,
        size.height * 0.45,
        size.width * 0.70,
        size.height * 0.50,
      );
    canvas.drawPath(
      pipePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFB8863C),
    );
    canvas.drawPath(
      pipePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFE8CA77),
    );

    // 速度旋鈕。
    final knob = Offset(size.width * 0.82, size.height * 0.76);
    canvas.drawCircle(knob, 13, Paint()..color = const Color(0xFFC5C5C5));
    canvas.drawCircle(knob, 8, Paint()..color = const Color(0xFF5D5D60));
  }

  @override
  bool shouldRepaint(covariant _GramophoneBasePainter oldDelegate) {
    return oldDelegate.platterCenter != platterCenter ||
        oldDelegate.platterRadius != platterRadius;
  }
}

class _ToneArmPainter extends CustomPainter {
  final Offset platterCenter;
  final double platterRadius;
  final double progress;
  final bool active;

  _ToneArmPainter({
    required this.platterCenter,
    required this.platterRadius,
    required this.progress,
    required this.active,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final pivot = Offset(size.width * 0.73, size.height * 0.56);
    final rest = Offset(size.width * 0.86, size.height * 0.72);
    final playing = Offset(
      platterCenter.dx + platterRadius * 0.48,
      platterCenter.dy - platterRadius * 0.22,
    );
    final target = Offset.lerp(
      rest,
      playing,
      Curves.easeInOut.transform(progress),
    )!;

    canvas.drawCircle(pivot, 18, Paint()..color = const Color(0xFFD3D3D3));
    canvas.drawCircle(pivot, 10, Paint()..color = const Color(0xFF525256));

    final armPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFC9C9CC);
    canvas.drawLine(pivot, target, armPaint);
    canvas.drawLine(
      pivot.translate(-2, -2),
      target.translate(-2, -2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withOpacity(0.45),
    );

    final angle = math.atan2(target.dy - pivot.dy, target.dx - pivot.dx);
    canvas.save();
    canvas.translate(target.dx, target.dy);
    canvas.rotate(angle);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2, -8, 22, 16),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF252529),
    );
    canvas.drawCircle(
      const Offset(18, 0),
      2.8,
      Paint()..color = active ? Colors.redAccent : Colors.white54,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ToneArmPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.active != active ||
        oldDelegate.platterCenter != platterCenter ||
        oldDelegate.platterRadius != platterRadius;
  }
}

class _VinylAsset extends StatelessWidget {
  final String imagePath;
  final double size;
  final bool showRotationMark;

  const _VinylAsset({
    required this.imagePath,
    required this.size,
    this.showRotationMark = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipOval(
            child: imagePath.isEmpty
                ? const _FallbackVinyl()
                : Image.asset(
                    imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const _FallbackVinyl(),
                  ),
          ),
          if (showRotationMark)
            Align(
              alignment: const Alignment(0.0, -0.55),
              child: Container(
                width: math.max(3.0, size * 0.035).toDouble(),
                height: math.max(3.0, size * 0.035).toDouble(),
                decoration: const BoxDecoration(
                  color: Colors.white54,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FallbackVinyl extends StatelessWidget {
  const _FallbackVinyl();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFF111114),
        shape: BoxShape.circle,
      ),
      child: Center(
        child: FractionallySizedBox(
          widthFactor: 0.30,
          heightFactor: 0.30,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              color: AppColors.primaryBlue,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: FractionallySizedBox(
                widthFactor: 0.18,
                heightFactor: 0.18,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
