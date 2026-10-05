import 'dart:async';

import 'package:flutter/material.dart';

import '../../classes/artifact.dart';
import '../../materials/app_colors.dart';
import '../../materials/collectable_catalog.dart';
import '../../services/station/radio_service.dart';
import '../bgm_player.dart';
import '../studio_instrument_download_dialog.dart';

/// 收藏品資訊框的唯一入口。collectableId 可直接傳 inventory key。
class CollectableInfoWidget extends StatefulWidget {
  final String collectableId;
  final RadioService radioService;
  final CraftedArtifact? fallbackArtifact;
  final ScaffoldMessengerState? messenger;

  const CollectableInfoWidget({
    super.key,
    required this.collectableId,
    required this.radioService,
    this.messenger,
    this.fallbackArtifact,
  });

  @override
  State<CollectableInfoWidget> createState() => _CollectableInfoWidgetState();
}

class _CollectableInfoWidgetState extends State<CollectableInfoWidget> {
  CraftedArtifact? _artifact;
  bool _isLoading = true;
  bool _isPlaying = false;
  bool _isPreparingPreview = false;
  bool _bgmPausedForPreview = false;
  String? _error;

  ScaffoldMessengerState get _messenger =>
      widget.messenger ?? ScaffoldMessenger.of(context);

  @override
  void initState() {
    super.initState();
    _loadArtifact();
  }

  @override
  void dispose() {
    unawaited(widget.radioService.stopMusicPlayback(stopVoices: true));
    if (_bgmPausedForPreview) {
      unawaited(BgmPlayer.resumeAfterForegroundAudio());
    }
    super.dispose();
  }

  Future<void> _resumeBackgroundMusic() async {
    if (!_bgmPausedForPreview) return;
    _bgmPausedForPreview = false;
    await BgmPlayer.resumeAfterForegroundAudio();
  }

  void _handlePreviewCompleted() {
    unawaited(_resumeBackgroundMusic());
    if (!mounted) return;
    setState(() {
      _isPreparingPreview = false;
      _isPlaying = false;
    });
  }

  Future<void> _loadArtifact() async {
    final ref = CollectableRef.parse(widget.collectableId);
    if (!ref.isArtifactBacked || ref.artifactId == null) {
      if (!mounted) return;
      setState(() {
        _artifact = widget.fallbackArtifact;
        _isLoading = false;
        _error = widget.fallbackArtifact == null ? '這件收藏品沒有可查詢的製品資料。' : null;
      });
      return;
    }

    try {
      // RadioService 內部固定採 SQLite first -> Firestore -> SQLite cache。
      final artifact = await widget.radioService.getArtifact(ref.artifactId!);
      if (!mounted) return;
      setState(() {
        _artifact = artifact ?? widget.fallbackArtifact;
        _isLoading = false;
        _error = _artifact == null ? '目前無法取得收藏品資料。' : null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _artifact = widget.fallbackArtifact;
        _isLoading = false;
        _error = _artifact == null ? '讀取收藏品資料失敗：$error' : null;
      });
    }
  }

  Future<void> _togglePreview() async {
    final artifact = _artifact;
    if (artifact == null || artifact.craftType != 'vinyl') return;
    if (_isPreparingPreview) return;
    if (_isPlaying) {
      await widget.radioService.stopMusicPlayback(stopVoices: true);
      await _resumeBackgroundMusic();
      if (mounted) setState(() => _isPlaying = false);
      return;
    }

    setState(() => _isPreparingPreview = true);
    _bgmPausedForPreview = true;
    await BgmPlayer.pauseForForegroundAudio();
    if (!mounted) {
      await _resumeBackgroundMusic();
      return;
    }
    try {
      final started = await widget.radioService.playMusicData(
        artifact.craftData,
        confirmInstrumentDownload: (instruments) =>
            showStudioInstrumentDownloadDialog(context, instruments),
        onCompleted: _handlePreviewCompleted,
      );
      if (!started) await _resumeBackgroundMusic();
      if (!mounted) return;
      setState(() {
        _isPreparingPreview = false;
        _isPlaying = started;
      });
    } catch (error) {
      await _resumeBackgroundMusic();
      if (!mounted) return;
      setState(() {
        _isPreparingPreview = false;
        _isPlaying = false;
      });
      _messenger.showSnackBar(
        SnackBar(
          content: Text('試聽失敗：$error'),
          backgroundColor: AppColors.cardBackground,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = CollectableRef.parse(widget.collectableId);
    final title = CollectableCatalog.typeLabelForKey(widget.collectableId);
    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.primaryBlue.withOpacity(0.35)),
      ),
      title: Row(
        children: [
          Icon(
            CollectableCatalog.iconForKey(widget.collectableId),
            color: AppColors.primaryBlue,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '$title資訊',
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded, color: AppColors.bodyText),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 410, maxHeight: 560),
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primaryBlue),
              )
            : _error != null
            ? _CollectableError(error: _error!, ref: ref)
            : SingleChildScrollView(
                child: CollectableInfoPanel(
                  collectableKey: widget.collectableId,
                  artifact: _artifact,
                  onPreview: _artifact?.craftType == 'vinyl'
                      ? _togglePreview
                      : null,
                  isPlaying: _isPlaying,
                  isPreparingPreview: _isPreparingPreview,
                ),
              ),
      ),
    );
  }
}

Future<void> showCollectableInfoDialog({
  required BuildContext context,
  required String collectableId,
  required RadioService radioService,
  CraftedArtifact? fallbackArtifact,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  await showDialog<void>(
    context: context,
    builder: (_) => CollectableInfoWidget(
      collectableId: collectableId,
      radioService: radioService,
      messenger: messenger,
      fallbackArtifact: fallbackArtifact,
    ),
  );
}

/// 同一份資訊內容也給背包與聊天室收藏品選擇器使用。
class CollectableInfoPanel extends StatelessWidget {
  final String collectableKey;
  final CraftedArtifact? artifact;
  final VoidCallback? onPreview;
  final bool isPlaying;
  final bool isPreparingPreview;

  const CollectableInfoPanel({
    super.key,
    required this.collectableKey,
    required this.artifact,
    this.onPreview,
    this.isPlaying = false,
    this.isPreparingPreview = false,
  });

  String _dateText(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}.'
        '${local.month.toString().padLeft(2, '0')}.'
        '${local.day.toString().padLeft(2, '0')}';
  }

  int _intData(String key) => (artifact?.craftData[key] as num?)?.toInt() ?? 0;

  String _ageText(DateTime value) {
    final days = DateTime.now()
        .difference(value.toLocal())
        .inDays
        .clamp(0, 1 << 30);
    if (days < 365) return '$days 日';
    return '${days ~/ 365}年${days % 365}日';
  }

  @override
  Widget build(BuildContext context) {
    final value = artifact;
    final imagePath = CollectableCatalog.imagePathForKey(collectableKey);
    final icon = CollectableCatalog.iconForKey(collectableKey);
    final wineColor = CollectableCatalog.colorFromArtifact(value);

    if (value == null) {
      return Text(
        '這是一件${CollectableCatalog.typeLabelForKey(collectableKey)}。\n'
        '製品資料目前無法取得。',
        style: const TextStyle(color: AppColors.bodyText, height: 1.5),
      );
    }

    final common = <String>[
      '製作者：${value.creatorName}',
      if (value.stationName.isNotEmpty) '製作站點：${value.stationName}',
      if (value.stationName.isEmpty && value.stationId.isNotEmpty)
        '製作站點：${value.stationId}',
      '製作日期：${_dateText(value.createdAt)}',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 88,
              height: 88,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.backgroundDark,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: (wineColor ?? AppColors.primaryBlue).withOpacity(.4),
                ),
              ),
              child: imagePath.isNotEmpty
                  ? Image.asset(
                      imagePath,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) =>
                          Icon(icon, color: AppColors.primaryBlue, size: 42),
                    )
                  : Icon(
                      icon,
                      color: wineColor ?? AppColors.primaryBlue,
                      size: 42,
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ArtifactName(text: value.name),
                  const SizedBox(height: 9),
                  ...common.map(_metaRow),
                ],
              ),
            ),
          ],
        ),
        if (value.craftType == 'brew') ...[
          const SizedBox(height: 15),
          _section(
            title: '酒液資料',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: wineColor ?? AppColors.bodyText.withOpacity(.24),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Text(
                      '封存 ${_ageText(value.createdAt)}',
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 9),
                _metaRow('濃烈度：${_intData('intensity')}'),
                _metaRow('釀造時間：${_intData('brewHours')} 小時'),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    _chip('甜', _intData('sweetness')),
                    _chip('香', _intData('aroma')),
                    _chip('酸', _intData('acidity')),
                    _chip('醇', _intData('body')),
                    _chip('澀', _intData('tannin')),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (onPreview != null) ...[
          const SizedBox(height: 15),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: isPreparingPreview ? null : onPreview,
              icon: isPreparingPreview
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryBlue,
                      ),
                    )
                  : Icon(
                      isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                    ),
              label: Text(
                isPreparingPreview
                    ? '載入中…'
                    : isPlaying
                    ? '停止試聽'
                    : '試聽黑膠',
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _section({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withOpacity(.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AppColors.titleText,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 9),
          child,
        ],
      ),
    );
  }

  Widget _metaRow(String value) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      value,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
    ),
  );

  Widget _chip(String label, int value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.primaryBlue.withOpacity(.22)),
    ),
    child: Text(
      '$label $value',
      style: const TextStyle(
        color: AppColors.titleText,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

class _ArtifactName extends StatefulWidget {
  final String text;

  const _ArtifactName({required this.text});

  @override
  State<_ArtifactName> createState() => _ArtifactNameState();
}

class _ArtifactNameState extends State<_ArtifactName>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _style = TextStyle(
    color: AppColors.titleText,
    fontSize: 18,
    fontWeight: FontWeight.w900,
  );
  static const double _gap = 32;
  static const double _pixelsPerSecond = 30;
  final _viewportKey = GlobalKey();
  late final AnimationController _controller;
  double _textWidth = 0;
  double _lineHeight = 0;
  bool _overflow = false;
  bool _measurementScheduled = false;
  bool _tickerEnabled = true;
  bool _foreground = true;

  String get _text => widget.text.replaceAll(RegExp(r'[\r\n]+'), ' ');

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncAnimation();
    _scheduleMeasurement();
  }

  @override
  void didUpdateWidget(covariant _ArtifactName oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _controller.reset();
      _scheduleMeasurement();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_overflow && _foreground && _tickerEnabled) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  void _scheduleMeasurement() {
    if (_measurementScheduled) return;
    _measurementScheduled = true;
    // 對話框會查詢內容的 intrinsic width，因此在版面完成後量測。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted) return;
      final viewport = _viewportKey.currentContext?.findRenderObject();
      if (viewport is! RenderBox || !viewport.hasSize) return;
      final painter = TextPainter(
        text: TextSpan(
          text: _text,
          style: DefaultTextStyle.of(context).style.merge(_style),
        ),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      final width = painter.width;
      final height = painter.height;
      painter.dispose();
      final overflow = viewport.size.width > 0 && width > viewport.size.width;
      if (_textWidth != width ||
          _lineHeight != height ||
          _overflow != overflow) {
        _controller.stop();
        _controller.value = 0;
        _controller.duration = Duration(
          milliseconds: ((width + _gap) / _pixelsPerSecond * 1000).round(),
        );
        setState(() {
          _textWidth = width;
          _lineHeight = height;
          _overflow = overflow;
        });
      }
      _syncAnimation();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  Widget _label() => Text(
    _text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.clip,
    style: _style,
  );

  @override
  Widget build(BuildContext context) {
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) {
        _scheduleMeasurement();
        return false;
      },
      child: SizeChangedLayoutNotifier(
        child: ClipRect(
          key: _viewportKey,
          child: !_overflow
              ? SizedBox(width: double.infinity, child: _label())
              : Semantics(
                  label: _text,
                  child: ExcludeSemantics(
                    child: SizedBox(
                      width: double.infinity,
                      height: _lineHeight,
                      child: AnimatedBuilder(
                        animation: _controller,
                        builder: (context, child) => Transform.translate(
                          offset: Offset(
                            -_controller.value * (_textWidth + _gap),
                            0,
                          ),
                          child: child,
                        ),
                        child: OverflowBox(
                          alignment: Alignment.centerLeft,
                          minWidth: _textWidth * 2 + _gap,
                          maxWidth: _textWidth * 2 + _gap,
                          child: Row(
                            textDirection: TextDirection.ltr,
                            children: [
                              SizedBox(width: _textWidth, child: _label()),
                              const SizedBox(width: _gap),
                              SizedBox(width: _textWidth, child: _label()),
                            ],
                          ),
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

class _CollectableError extends StatelessWidget {
  final String error;
  final CollectableRef ref;

  const _CollectableError({required this.error, required this.ref});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 150,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          CollectableCatalog.iconForKey(ref.inventoryKey),
          color: AppColors.bodyText,
          size: 36,
        ),
        const SizedBox(height: 10),
        Text(
          error,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.bodyText),
        ),
      ],
    ),
  );
}
