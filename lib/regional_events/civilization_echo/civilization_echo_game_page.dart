import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../materials/guardian_info.dart';
import '../../materials/inventory_dictionary.dart';
import '../../limited_time_events/core/limited_time_event_manager.dart';
import '../../limited_time_events/core/limited_time_event_reward.dart';
import '../../services/achievement_service.dart';
import '../regional_event_service.dart';
import '../../widgets/bgm_player.dart';
import 'civilization_echo_audio.dart';
import 'civilization_echo_controller.dart';
import 'civilization_echo_models.dart';
import 'civilization_echo_painter.dart';
import 'civilization_echo_service.dart';

class CivilizationEchoGamePage extends StatefulWidget {
  final CivilizationEchoRun run;
  final CivilizationEchoService service;

  const CivilizationEchoGamePage({
    super.key,
    required this.run,
    required this.service,
  });

  @override
  State<CivilizationEchoGamePage> createState() =>
      _CivilizationEchoGamePageState();
}

class _CivilizationEchoGamePageState extends State<CivilizationEchoGamePage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final CivilizationEchoController _controller;
  late final AnimationController _gameLoop;
  late final CivilizationEchoAudio _audio;
  Duration _lastElapsed = Duration.zero;
  ui.Image? _background;
  List<ui.Image?> _characterSprites = const [];
  List<ui.Image?> _objectSprites = const [];
  List<ui.Image?> _effectSprites = const [];
  List<ui.Image?> _animalSprites = const [];
  Map<String, ui.Image?> _sceneEffectSprites = const {};
  List<ui.Image> _guardianFrames = const [];
  List<Duration> _guardianFrameDurations = const [];
  bool _assetsReady = false;
  int _stageAssetLoadToken = 0;
  bool _showBriefing = true;
  bool _showJoystickHint = false;
  Timer? _joystickHintTimer;
  bool _settling = false;
  bool _allowPop = false;
  String? _settlementError;
  CivilizationEchoResult? _result;
  LimitedTimeEventRewardSummary _limitedTimeEventRewards =
      const LimitedTimeEventRewardSummary();

  String get _currentBgmAsset {
    final isFinalStage =
        widget.run.stageIndex == widget.run.dungeon.stages.length - 1;
    return isFinalStage
        ? widget.run.dungeon.finalBgmAsset
        : widget.run.dungeon.normalBgmAsset;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _audio = CivilizationEchoAudio(character: widget.run.character);
    unawaited(_audio.initialize());
    _controller = CivilizationEchoController(
      run: widget.run,
      onCue: (cue) => unawaited(_audio.playCue(cue)),
    );
    _gameLoop =
        AnimationController(vsync: this, duration: const Duration(hours: 1))
          ..addListener(_tick)
          ..repeat();
    unawaited(_loadAssets());
  }

  Future<void> _loadAssets() async {
    await _loadSelectedGuardianAnimation();

    final actionAssets = CivilizationCharacterAction.values
        .map(widget.run.character.action)
        .map((action) => action.assetPath)
        .toList(growable: false);
    final effectAssets = CivilizationSkillType.values
        .map(widget.run.character.skill)
        .map((skill) => widget.run.character.visual(skill.visualId)?.assetPath)
        .whereType<String>()
        .toList(growable: false);
    final animalAssets = widget.run.dungeon.natureEventSpriteAssets;
    final assetPaths = <String>[
      ...actionAssets,
      ...effectAssets,
      ...animalAssets,
    ];
    final images = await Future.wait(assetPaths.map(_loadImage));
    if (!mounted) {
      for (final image in images) {
        image?.dispose();
      }
      return;
    }
    var offset = 0;
    _characterSprites = images
        .skip(offset)
        .take(actionAssets.length)
        .toList(growable: false);
    offset += actionAssets.length;
    _effectSprites = images
        .skip(offset)
        .take(effectAssets.length)
        .toList(growable: false);
    offset += effectAssets.length;
    _animalSprites = images
        .skip(offset)
        .take(animalAssets.length)
        .toList(growable: false);
    await _loadStageAssets();
  }

  Future<void> _loadSelectedGuardianAnimation() async {
    const selectedPrefix = '[selected]';
    final guardianIds = AppData.stationUser?.guardian_ids ?? const <String>[];

    String? selectedGuardianId;
    for (final rawId in guardianIds) {
      if (!rawId.startsWith(selectedPrefix)) continue;
      final id = rawId.substring(selectedPrefix.length).trim();
      if (id.isNotEmpty) {
        selectedGuardianId = id;
        break;
      }
    }

    if (selectedGuardianId == null) return;
    final guardian = GuardianDictionary.guardians[selectedGuardianId];
    if (guardian == null || guardian.imagePath.isEmpty) return;

    ui.Codec? codec;
    final loadedFrames = <ui.Image>[];
    final loadedDurations = <Duration>[];

    try {
      final data = await rootBundle.load(guardian.imagePath);
      codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        allowUpscaling: false,
      );

      for (var index = 0; index < codec.frameCount; index++) {
        final frame = await codec.getNextFrame();
        loadedFrames.add(frame.image);
        loadedDurations.add(
          frame.duration > Duration.zero
              ? frame.duration
              : const Duration(milliseconds: 100),
        );
      }
    } catch (_) {
      for (final frame in loadedFrames) {
        frame.dispose();
      }
      return;
    } finally {
      codec?.dispose();
    }

    if (!mounted) {
      for (final frame in loadedFrames) {
        frame.dispose();
      }
      return;
    }

    _guardianFrames = List<ui.Image>.unmodifiable(loadedFrames);
    _guardianFrameDurations = List<Duration>.unmodifiable(loadedDurations);
  }

  Future<void> _loadStageAssets() async {
    final token = ++_stageAssetLoadToken;
    if (mounted && _assetsReady) setState(() => _assetsReady = false);

    final stage = widget.run.stage;
    final types = _controller.objects
        .map((object) => object.definition.type)
        .toSet()
        .toList(growable: false);
    final spritePaths = <String>[];
    final loadedTypes = <PurifiableObjectType>[];
    for (final type in types) {
      final path = widget.run.dungeon.objectSpriteFor(type);
      if (path == null) continue;
      loadedTypes.add(type);
      spritePaths.add(path);
    }
    final sceneVisualIds = <String>{
      for (final eventId in stage.recoveryEventIds)
        if (widget.run.dungeon.recoveryEvents[eventId] case final event?)
          event.sceneEffectId,
      for (final hazardId in stage.hazardIds)
        widget.run.dungeon.hazardFor(hazardId).visualId,
    };
    final loadedSceneVisualIds = <String>[];
    final sceneSpritePaths = <String>[];
    for (final visualId in sceneVisualIds) {
      final path = widget.run.dungeon.sceneEffectSpriteFor(visualId);
      if (path == null) continue;
      loadedSceneVisualIds.add(visualId);
      sceneSpritePaths.add(path);
    }
    final paths = <String>[
      widget.run.dungeon.backgroundFor(stage),
      ...spritePaths,
      ...sceneSpritePaths,
    ];
    final images = await Future.wait(paths.map(_loadImage));
    if (!mounted || token != _stageAssetLoadToken) {
      for (final image in images) {
        image?.dispose();
      }
      return;
    }

    _background?.dispose();
    for (final image in _objectSprites) {
      image?.dispose();
    }
    for (final image in _sceneEffectSprites.values) {
      image?.dispose();
    }
    final objectSprites = List<ui.Image?>.filled(
      PurifiableObjectType.values.length,
      null,
      growable: false,
    );
    for (var index = 0; index < loadedTypes.length; index++) {
      objectSprites[loadedTypes[index].index] = images[index + 1];
    }
    final sceneEffectSprites = <String, ui.Image?>{};
    final sceneOffset = 1 + loadedTypes.length;
    for (var index = 0; index < loadedSceneVisualIds.length; index++) {
      sceneEffectSprites[loadedSceneVisualIds[index]] =
          images[sceneOffset + index];
    }
    setState(() {
      _background = images.first;
      _objectSprites = objectSprites;
      _sceneEffectSprites = Map.unmodifiable(sceneEffectSprites);
      _assetsReady = true;
    });
  }

  Future<ui.Image?> _loadImage(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        allowUpscaling: false,
      );
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  void _tick() {
    final elapsed = _gameLoop.lastElapsedDuration ?? Duration.zero;
    final delta = elapsed - _lastElapsed;
    _lastElapsed = elapsed;
    if (delta.isNegative) return;
    final seconds = delta.inMicroseconds / Duration.microsecondsPerSecond;
    _controller.update(seconds.clamp(0.0, 1 / 30).toDouble());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _lastElapsed = _gameLoop.lastElapsedDuration ?? Duration.zero;
      if (!_showBriefing &&
          !_controller.interrupted &&
          !_controller.stageCompletionVisible &&
          _result == null) {
        _controller.start();
      }
      unawaited(_audio.resume());
    } else {
      _controller.pause();
      unawaited(_audio.pause());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _joystickHintTimer?.cancel();
    _gameLoop.dispose();
    _controller.dispose();
    unawaited(_audio.dispose());
    _background?.dispose();
    for (final image in [
      ..._characterSprites,
      ..._objectSprites,
      ..._effectSprites,
      ..._animalSprites,
      ..._sceneEffectSprites.values,
      ..._guardianFrames,
    ]) {
      image?.dispose();
    }
    if (_result == null) widget.run.temporaryInventory.clear();
    super.dispose();
  }

  void _startStage() {
    _joystickHintTimer?.cancel();
    setState(() {
      _showBriefing = false;
      _showJoystickHint = true;
    });
    _joystickHintTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted) return;
      setState(() => _showJoystickHint = false);
    });
    _lastElapsed = _gameLoop.lastElapsedDuration ?? Duration.zero;
    _controller.start();
  }

  Future<bool> _confirmExit() async {
    if (_result != null) return true;
    _controller.pause();
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: const Text('讓回響先停在這裡？'),
        content: const Text(
          '現在離開將失去本次文明回響取得的暫存素材與經驗。',
          style: TextStyle(color: AppColors.bodyText, height: 1.55),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('繼續淨化'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('安靜離開'),
          ),
        ],
      ),
    );
    if (leave == true) {
      widget.run.temporaryInventory.clear();
      return true;
    }
    if (mounted &&
        !_showBriefing &&
        !_controller.interrupted &&
        !_controller.stageCompletionVisible) {
      _controller.start();
    }
    return false;
  }

  Future<void> _exit() async {
    if (await _confirmExit() && mounted) {
      setState(() => _allowPop = true);
      Navigator.pop(context);
    }
  }

  void _nextStage() {
    _joystickHintTimer?.cancel();
    _controller.advanceStage();
    setState(() {
      _showBriefing = true;
      _showJoystickHint = false;
      _settlementError = null;
    });
    unawaited(_loadStageAssets());
  }

  Future<void> _showBag() {
    _controller.pause();
    final items = widget.run.temporaryInventory.quantities.entries.toList(
      growable: false,
    );
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardBackground,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .68,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Row(
                  children: [
                    Icon(Icons.spa_rounded, color: AppColors.accentPink),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '本次回響',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  '素材與經驗只會在結算後一次封存。',
                  style: TextStyle(color: AppColors.bodyText, height: 1.45),
                ),
              ),
              const Divider(height: 24),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    '還沒有留下可帶回的素材。',
                    style: TextStyle(color: AppColors.bodyText),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      final item = InventoryDictionary.get(entry.key);
                      return ListTile(
                        leading: _SafeItemImage(item: item),
                        title: Text(item.nameZh),
                        trailing: Text(
                          '× ${entry.value}',
                          style: const TextStyle(
                            color: AppColors.accentPink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '本次文明經驗　${widget.run.experience}',
                    style: const TextStyle(color: AppColors.bodyText),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() {
      if (!mounted ||
          _showBriefing ||
          _controller.interrupted ||
          _controller.stageCompletionVisible) {
        return;
      }
      _controller.start();
    });
  }

  Future<void> _settle() async {
    if (_settling) return;

    setState(() {
      _settling = true;
      _settlementError = null;
    });

    // 結算時只暫停遊戲邏輯。BGM 元件保持掛載，避免按下結算後音樂消失。
    // 不在這裡 dispose/移除 BgmPlayer，也不停止整個遊戲 AnimationController。
    _controller.pause();
    await _audio.silence();

    try {
      // 不再額外包 20 秒 timeout。Service 的 Callable timeout 是 45 秒，
      // 並會對暫時性錯誤自動重試一次。
      final result = await widget.service.settle(widget.run);

      var limitedTimeEventRewards = const LimitedTimeEventRewardSummary();
      final userId = AppData.stationUser?.uid ?? '';
      if (!result.alreadyClaimed && userId.isNotEmpty) {
        AchievementService.trackProgress(
          achievementId: 'civilization_echo_complete_count',
          count: 1,
        );
        limitedTimeEventRewards = await LimitedTimeEventManager.instance
            .grantRegionalEventCompletionRewards(userId);
        await LimitedTimeEventManager.instance.recordSocialAction(
          action: LimitedTimeEventSocialAction.civilizationEcho,
          userId: userId,
        );
      }

      if (!mounted) return;

      setState(() {
        _result = result;
        _limitedTimeEventRewards = limitedTimeEventRewards;
      });
    } on RegionalEventException catch (error) {
      if (!mounted) return;

      setState(() {
        _settlementError = error.message;
      });
    } catch (error, stackTrace) {
      debugPrint('文明回響結算發生未預期錯誤：$error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _settlementError = '結算發生未預期錯誤，暫存素材仍保留，請稍後重試。';
      });
    } finally {
      if (mounted) {
        setState(() {
          _settling = false;
        });
      }
    }
  }

  Future<void> _returnToRegionalEvent() async {
    if (_result == null || _allowPop || !mounted) return;

    // 只有使用者按下「返回區域事件」後才允許頁面離開。
    // 頁面真正被 pop 時，BgmPlayer 與 CivilizationEchoAudio 才會在
    // dispose() 中停止播放並釋放原生音訊資源。
    setState(() => _allowPop = true);

    // 等待 PopScope 先以 canPop=true 重建，避免程式主動 pop 被攔截。
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    Navigator.of(context).pop(_result);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;

        // 結算完成後禁止系統返回鍵或返回手勢直接離開。
        // 必須按結果頁的「返回區域事件」，BGM 才會停止並釋放。
        if (_result != null) return;

        final navigator = Navigator.of(context);
        if (await _confirmExit() && mounted) {
          setState(() => _allowPop = true);
          await WidgetsBinding.instance.endOfFrame;
          if (mounted) navigator.pop();
        }
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // BGM 放在遊戲頁與結算結果頁共同的最外層。
          // 設定 _result 後不會被移除，因此結算成功到按下返回按鈕前
          // 都會持續播放同一首 BGM。
          BgmPlayer(
            key: ValueKey(_currentBgmAsset),
            assetPath: _currentBgmAsset,
            volume: .32,
            replayDelay: Duration.zero,
            crossFadeDuration: const Duration(milliseconds: 700),
          ),
          if (_result != null)
            _CivilizationResultView(
              result: _result!,
              limitedTimeEventRewards: _limitedTimeEventRewards,
              title: widget.run.dungeon.resultTitle,
              onDone: () => unawaited(_returnToRegionalEvent()),
            )
          else
            Scaffold(
              backgroundColor: AppColors.backgroundDark,
              body: SafeArea(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!_assetsReady)
                      const Center(child: CircularProgressIndicator())
                    else
                      RepaintBoundary(
                        child: CustomPaint(
                          painter: CivilizationEchoPainter(
                            controller: _controller,
                            background: _background,
                            characterSprites: _characterSprites,
                            objectSprites: _objectSprites,
                            effectSprites: _effectSprites,
                            animalSprites: _animalSprites,
                            sceneEffectSprites: _sceneEffectSprites,
                            guardianFrames: _guardianFrames,
                            guardianFrameDurations: _guardianFrameDurations,
                            repaint: _controller.sceneRepaint,
                          ),
                        ),
                      ),
                    AnimatedBuilder(
                      animation: _controller.hudRepaint,
                      builder: (context, _) => _buildHud(),
                    ),
                    AnimatedBuilder(
                      animation: _controller.hudRepaint,
                      builder: (context, _) => _buildControls(),
                    ),
                    AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) => _buildStateOverlays(),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStateOverlays() {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_showBriefing)
          _StageBriefing(stage: _controller.stage, onStart: _startStage),
        if (_controller.interrupted)
          _InterruptionOverlay(
            onContinue: _controller.resumeAfterInterruption,
            onLeave: _exit,
          ),
        if (_controller.stageCompletionVisible)
          _StageCompleteOverlay(
            finalStage: _controller.runCompleted,
            text: _controller.stage.completionText,
            stageTitle: widget.run.dungeon.stageCompleteTitle,
            finalTitle: widget.run.dungeon.finalCompleteTitle,
            nextStageLabel: widget.run.dungeon.nextStageLabel,
            settling: _settling,
            error: _settlementError,
            onContinue: _controller.runCompleted ? _settle : _nextStage,
          ),
        if (_controller.recoveryMessage case final message?)
          _RecoveryEventToast(message: message),
      ],
    );
  }

  Widget _buildHud() {
    final stability =
        (_controller.stability / widget.run.character.maxStability)
            .clamp(0, 1)
            .toDouble();
    final stageNumber = widget.run.stageIndex + 1;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              decoration: BoxDecoration(
                color: AppColors.backgroundDark.withValues(alpha: .83),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: AppColors.primaryBlue.withValues(alpha: .32),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: '離開副本',
                    visualDensity: VisualDensity.compact,
                    onPressed: _exit,
                    icon: const Icon(Icons.close_rounded),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '$stageNumber / ${widget.run.dungeon.stages.length}　${_controller.stage.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.titleText,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            const Text(
                              '共鳴穩定度',
                              style: TextStyle(
                                color: AppColors.bodyText,
                                fontSize: 10,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: LinearProgressIndicator(
                                value: stability,
                                minHeight: 5,
                                backgroundColor: AppColors.bodyText.withValues(
                                  alpha: .18,
                                ),
                                color: stability < .34
                                    ? AppColors.accentPink
                                    : AppColors.primaryBlue,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        tooltip: '本次回響',
                        onPressed: _showBag,
                        icon: const Icon(Icons.backpack_rounded),
                      ),
                      if (widget.run.temporaryInventory.totalQuantity > 0)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            color: AppColors.accentPink,
                            child: Text(
                              '${widget.run.temporaryInventory.totalQuantity}',
                              style: const TextStyle(
                                color: AppColors.backgroundDark,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (_showJoystickHint)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  '點擊螢幕召喚移動搖桿',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.primaryBlue, fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildControls() {
    final ordinarySkill = widget.run.character.skill(
      CivilizationSkillType.ordinary,
    );
    final ordinaryUsesTap =
        ordinarySkill.delivery == CivilizationSkillDelivery.travelingWave;
    final specialSkill = widget.run.character.skill(
      CivilizationSkillType.special,
    );
    final ritualSkill = widget.run.character.skill(
      CivilizationSkillType.grandRitual,
    );

    final specialTotal = specialSkill.cooldown.inMilliseconds / 1000;
    final specialReady = specialTotal <= 0
        ? 1.0
        : 1 - (_controller.specialCooldown / specialTotal);
    final ritualProgress = ritualSkill.chargeCost <= 0
        ? 1.0
        : (_controller.ritualCharge / ritualSkill.chargeCost)
              .clamp(0.0, 1.0)
              .toDouble();

    final controlsDisabled =
        _showBriefing ||
        _controller.interrupted ||
        _controller.stageCompletionVisible ||
        _result != null;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth < 380 || constraints.maxHeight < 690;

        final ordinarySize = compact ? 82.0 : 96.0;
        final specialSize = compact ? 56.0 : 64.0;
        final ritualSize = compact ? 52.0 : 60.0;

        final right = compact ? 12.0 : 16.0;
        final bottom = compact ? 14.0 : 18.0;

        return IgnorePointer(
          ignoring: controlsDisabled,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 全畫面遊戲區皆可召喚動態搖桿。
              // 上方保留 HUD 的關閉與背包按鈕，不攔截它們的點擊。
              Positioned(
                left: 0,
                right: 0,
                top: compact ? 84 : 92,
                bottom: 0,
                child: _DynamicMovementJoystick(
                  onDirectionChanged: _controller.setMovement,
                ),
              ),

              // 普通攻擊：右下角最大按鈕。
              Positioned(
                right: right,
                bottom: bottom,
                child: _HoldButton(
                  icon: Icons.spa_rounded,
                  label: ordinarySkill.name,
                  onStart: ordinaryUsesTap
                      ? null
                      : _controller.beginOrdinaryPurification,
                  onEnd: ordinaryUsesTap
                      ? null
                      : _controller.endOrdinaryPurification,
                  onTap: ordinaryUsesTap
                      ? _controller.useOrdinaryPurification
                      : null,
                  enabled: !ordinaryUsesTap || !_controller.ordinaryWaveActive,
                  size: ordinarySize,
                  accent: true,
                ),
              ),

              // 大儀式：普通攻擊左側。
              Positioned(
                right: right + ordinarySize + (compact ? 12 : 15),
                bottom: bottom + (ordinarySize - ritualSize) * .12,
                child: _SkillButton(
                  icon: Icons.auto_awesome_rounded,
                  label: ritualSkill.name,
                  progress: ritualProgress,
                  enabled: _controller.ritualReady,
                  onTap: _controller.useGrandRitual,
                  size: ritualSize,
                ),
              ),

              // 技能：普通攻擊左上方。
              Positioned(
                right: right + ordinarySize + (compact ? 3 : 5),
                bottom: bottom + ordinarySize - (compact ? 4 : 6),
                child: _SkillButton(
                  icon: Icons.filter_vintage_rounded,
                  label: specialSkill.name,
                  progress: specialReady.clamp(0.0, 1.0).toDouble(),
                  enabled: _controller.specialCooldown <= 0,
                  onTap: _controller.useSpecial,
                  size: specialSize,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StageBriefing extends StatelessWidget {
  final CivilizationStageDefinition stage;
  final VoidCallback onStart;

  const _StageBriefing({required this.stage, required this.onStart});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.backgroundDark.withValues(alpha: .82),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 430),
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: AppColors.accentPink.withValues(alpha: .42),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Text(
                  stage.name,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  stage.objective,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onStart,
                    label: const Text('進入'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InterruptionOverlay extends StatelessWidget {
  final VoidCallback onContinue;
  final VoidCallback onLeave;

  const _InterruptionOverlay({required this.onContinue, required this.onLeave});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.backgroundDark.withValues(alpha: .88),
      child: Center(
        child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.all(22),
          constraints: const BoxConstraints(maxWidth: 420),
          color: AppColors.cardBackground,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.motion_photos_paused_rounded,
                color: AppColors.accentPink,
                size: 42,
              ),
              const SizedBox(height: 14),
              const Text(
                '文明回響暫時中斷',
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              const Text(
                '風暴回震只是讓共鳴失去穩定。已淨化的物件、素材與小地圖進度都還保留著。',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.bodyText, height: 1.55),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onContinue,
                  child: const Text('重新調整呼吸'),
                ),
              ),
              TextButton(onPressed: onLeave, child: const Text('安靜離開')),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecoveryEventToast extends StatelessWidget {
  final String message;

  const _RecoveryEventToast({required this.message});

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 88,
      left: 24,
      right: 24,
      child: IgnorePointer(
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 430),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.backgroundDark.withValues(alpha: .86),
              border: Border.all(
                color: AppColors.primaryBlue.withValues(alpha: .46),
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 12,
                height: 1.45,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StageCompleteOverlay extends StatelessWidget {
  final bool finalStage;
  final String text;
  final bool settling;
  final String? error;
  final VoidCallback onContinue;
  final String stageTitle;
  final String finalTitle;
  final String nextStageLabel;

  const _StageCompleteOverlay({
    required this.finalStage,
    required this.text,
    required this.settling,
    required this.error,
    required this.onContinue,
    required this.stageTitle,
    required this.finalTitle,
    required this.nextStageLabel,
  });

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.backgroundDark.withValues(alpha: .74),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(22),
            constraints: const BoxConstraints(maxWidth: 430),
            decoration: BoxDecoration(
              color: AppColors.cardBackground.withValues(alpha: .94),
              border: Border.all(
                color: AppColors.accentPink.withValues(alpha: .5),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Text(
                  finalStage ? finalTitle : stageTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    height: 1.55,
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.accentPink,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: settling ? null : onContinue,
                    icon: settling
                        ? const SizedBox.square(
                            dimension: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            finalStage
                                ? Icons.inventory_2_rounded
                                : Icons.arrow_forward_rounded,
                          ),
                    label: Text(finalStage ? '結算物資' : nextStageLabel),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DynamicMovementJoystick extends StatefulWidget {
  final ValueChanged<double> onDirectionChanged;

  const _DynamicMovementJoystick({required this.onDirectionChanged});

  @override
  State<_DynamicMovementJoystick> createState() =>
      _DynamicMovementJoystickState();
}

class _DynamicMovementJoystickState extends State<_DynamicMovementJoystick> {
  static const double _baseSize = 112;
  static const double _knobSize = 48;
  static const double _maximumKnobDistance = 34;
  static const double _directionDeadZone = 10;

  int? _activePointer;
  Offset? _baseCenter;
  Offset _knobOffset = Offset.zero;
  double _lastDirection = 0;

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;

    _activePointer = event.pointer;
    _baseCenter = event.localPosition;
    _knobOffset = Offset.zero;
    _setDirection(0);
    setState(() {});
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer || _baseCenter == null) return;

    final delta = event.localPosition - _baseCenter!;
    final clampedOffset = delta.distance <= _maximumKnobDistance
        ? delta
        : Offset.fromDirection(delta.direction, _maximumKnobDistance);

    // 只判斷左右方向，不使用拖曳距離控制速度。
    // Controller 收到的永遠是 -1、0、1，因此實際速度固定使用
    // civilization_echo_characters.dart 中角色的 moveSpeed。
    final direction = delta.dx.abs() < _directionDeadZone
        ? 0.0
        : delta.dx.isNegative
        ? -1.0
        : 1.0;

    _knobOffset = clampedOffset;
    _setDirection(direction);
    setState(() {});
  }

  void _handlePointerEnd(PointerEvent event) {
    if (event.pointer != _activePointer) return;

    _activePointer = null;
    _baseCenter = null;
    _knobOffset = Offset.zero;
    _setDirection(0);
    setState(() {});
  }

  void _setDirection(double direction) {
    if (_lastDirection == direction) return;
    _lastDirection = direction;
    widget.onDirectionChanged(direction);
  }

  @override
  void dispose() {
    if (_lastDirection != 0) {
      widget.onDirectionChanged(0);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: _handlePointerEnd,
      onPointerCancel: _handlePointerEnd,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (_baseCenter != null)
            Positioned(
              left: _baseCenter!.dx - _baseSize / 2,
              top: _baseCenter!.dy - _baseSize / 2,
              child: IgnorePointer(
                child: SizedBox.square(
                  dimension: _baseSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: _baseSize,
                        height: _baseSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.backgroundDark.withValues(
                            alpha: .28,
                          ),
                          border: Border.all(
                            color: AppColors.primaryBlue.withValues(alpha: .42),
                            width: 1.5,
                          ),
                        ),
                      ),
                      Container(
                        width: _baseSize * .66,
                        height: _baseSize * .66,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.titleText.withValues(alpha: .13),
                          ),
                        ),
                      ),
                      Transform.translate(
                        offset: _knobOffset,
                        child: Container(
                          width: _knobSize,
                          height: _knobSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.cardBackground.withValues(
                              alpha: .58,
                            ),
                            border: Border.all(
                              color: AppColors.primaryBlue.withValues(
                                alpha: .52,
                              ),
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            _lastDirection < 0
                                ? Icons.chevron_left_rounded
                                : _lastDirection > 0
                                ? Icons.chevron_right_rounded
                                : Icons.drag_handle_rounded,
                            color: AppColors.titleText.withValues(alpha: .72),
                            size: 28,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _HoldButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onStart;
  final VoidCallback? onEnd;
  final VoidCallback? onTap;
  final double size;
  final bool accent;
  final bool enabled;

  const _HoldButton({
    required this.icon,
    required this.label,
    this.onStart,
    this.onEnd,
    this.onTap,
    this.size = 54,
    this.accent = false,
    this.enabled = true,
  }) : assert(
         (onTap != null && onStart == null && onEnd == null) ||
             (onTap == null && onStart != null && onEnd != null),
       );

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Listener(
        onPointerDown: enabled && onStart != null ? (_) => onStart!() : null,
        onPointerUp: enabled && onEnd != null ? (_) => onEnd!() : null,
        onPointerCancel: enabled && onEnd != null ? (_) => onEnd!() : null,
        child: Semantics(
          button: true,
          label: label,
          enabled: enabled,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 140),
            opacity: enabled ? 1 : .58,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.backgroundDark.withValues(alpha: .84),
                border: Border.all(
                  color: accent
                      ? AppColors.accentPink
                      : AppColors.primaryBlue.withValues(alpha: .66),
                  width: accent ? 2.5 : 1.5,
                ),
                boxShadow: const [
                  BoxShadow(color: AppColors.softShadow, blurRadius: 10),
                ],
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    color: accent ? AppColors.accentPink : AppColors.titleText,
                    size: size * .38,
                  ),
                  if (size >= 60)
                    Text(
                      label,
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 8,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final double progress;
  final bool enabled;
  final VoidCallback onTap;
  final double size;

  const _SkillButton({
    required this.icon,
    required this.label,
    required this.progress,
    required this.enabled,
    required this.onTap,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: GestureDetector(
        onTap: enabled ? onTap : null,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: progress,
                strokeWidth: 3,
                backgroundColor: AppColors.bodyText.withValues(alpha: .22),
                color: enabled
                    ? AppColors.accentPink
                    : AppColors.primaryBlue.withValues(alpha: .5),
              ),
              Container(
                margin: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.backgroundDark.withValues(alpha: .84),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: enabled ? AppColors.titleText : AppColors.bodyText,
                      size: size * .31,
                    ),
                    Text(
                      label,
                      maxLines: 1,
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 7,
                      ),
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
}

class _CivilizationResultView extends StatelessWidget {
  final CivilizationEchoResult result;
  final LimitedTimeEventRewardSummary limitedTimeEventRewards;
  final VoidCallback onDone;
  final String title;

  const _CivilizationResultView({
    required this.result,
    required this.limitedTimeEventRewards,
    required this.onDone,
    required this.title,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 27, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    result.alreadyClaimed
                        ? '這次回響已結算過，沒有重複加入素材與經驗。'
                        : '暫存素材與文明經驗已結算。',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 20),
                  for (final reward in result.rewards.entries)
                    Card(
                      color: AppColors.cardBackground,
                      child: ListTile(
                        leading: _SafeItemImage(
                          item: InventoryDictionary.get(reward.key),
                        ),
                        title: Text(InventoryDictionary.get(reward.key).nameZh),
                        trailing: Text(
                          '× ${reward.value}',
                          style: const TextStyle(
                            color: AppColors.accentPink,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  if (limitedTimeEventRewards.sourceWasHandled)
                    Card(
                      color: AppColors.cardBackground,
                      child: ListTile(
                        leading: Icon(
                          limitedTimeEventRewards.isNotEmpty
                              ? Icons.local_florist_rounded
                              : Icons.hourglass_empty_rounded,
                          color: limitedTimeEventRewards.isNotEmpty
                              ? AppColors.accentPink
                              : AppColors.bodyText,
                        ),
                        title: const Text('限時活動素材'),
                        subtitle: Text(
                          limitedTimeEventRewards.isNotEmpty
                              ? limitedTimeEventRewards.displayText
                              : '本次未獲得',
                          style: TextStyle(
                            color: limitedTimeEventRewards.isNotEmpty
                                ? AppColors.accentPink
                                : AppColors.bodyText,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  Card(
                    color: AppColors.cardBackground,
                    child: ListTile(
                      leading: const Icon(
                        Icons.auto_awesome_rounded,
                        color: AppColors.primaryBlue,
                      ),
                      title: const Text('文明經驗'),
                      trailing: Text(
                        '+${result.experienceAwarded}',
                        style: const TextStyle(
                          color: AppColors.primaryBlue,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onDone,
                      child: const Text('返回區域事件'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SafeItemImage extends StatelessWidget {
  final InventoryItemDef item;

  const _SafeItemImage({required this.item});

  @override
  Widget build(BuildContext context) {
    final fallback = const ColoredBox(
      color: AppColors.cardBackground,
      child: Icon(Icons.widgets_rounded, color: AppColors.primaryBlue),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox.square(
        dimension: 44,
        child: item.imagePath.isEmpty
            ? fallback
            : Image.asset(
                item.imagePath,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
