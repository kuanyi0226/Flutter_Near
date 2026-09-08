// lib/screens/init_page.dart

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show FontFeature;

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../home_page.dart';
import '../../materials/app_colors.dart';
import '../../materials/init_lines.dart';
import '../../limited_time_events/core/limited_time_event_manager.dart';
import '../../services/crash_reporting_service.dart';
import '../../services/init_content_cache_service.dart';
import '../../services/interest_service.dart';
import '../../services/firmament_service.dart';
import '../../services/station_service.dart';
import 'tutorial_page.dart';

class InitPage extends StatefulWidget {
  static const String backgroundAsset = 'assets/img/init_background.webp';

  final bool showTutorial;

  const InitPage({super.key, this.showTutorial = false});

  @override
  State<InitPage> createState() => _InitPageState();
}

class _InitPageState extends State<InitPage> {
  static const String _beginnerTutorialRemoteConfigKey = 'beginner_tutorial';
  static const int _maxTutorialImageBytes = 20 * 1024 * 1024;
  static const int _maxInterestQuestionBankBytes = 5 * 1024 * 1024;

  final Random _random = Random();

  double _targetProgress = 0;
  String _status = '正在準備倖存者網路';
  late String _hint;

  bool _isLoading = true;
  bool _showOverlay = true;
  bool _hasError = false;

  bool _showTutorialLayer = false;
  bool _tutorialVisible = false;

  String _errorMessage = '';
  BeginnerTutorialData? _tutorialData;
  Map<String, Uint8List> _tutorialImagesByPageId = const <String, Uint8List>{};

  final Completer<void> _homeReadyCompleter = Completer<void>();

  int _runToken = 0;

  @override
  void initState() {
    super.initState();

    _hint = InitLines.random(_random);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startInitialization();
    });
  }

  Future<void> _startInitialization() async {
    final token = ++_runToken;

    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _showOverlay = true;
      _hasError = false;
      _errorMessage = '';
      _tutorialData = null;
      _tutorialImagesByPageId = const <String, Uint8List>{};
      _showTutorialLayer = false;
      _tutorialVisible = false;
      _targetProgress = 0.0;
      _status = '正在確認網路連線';
      _hint = InitLines.random(_random);
    });

    try {
      // Remote Config 只在 Init 流程 fetch 一次。StationService 與
      // LimitedTimeEventManager 共用同一份已 activate 的記憶體設定。
      final remoteConfig = FirebaseRemoteConfig.instance;
      await remoteConfig.setDefaults(<String, Object>{
        'all_stations': '[]',
        OfficialMarketService.remoteConfigKey:
            OfficialMarketService.fallbackJson,
        LimitedTimeEventManager.remoteConfigKey:
            '{"schemaVersion":1,"events":[]}',
        InitContentVersions.remoteConfigKey:
            InitContentVersions.defaultRemoteConfigJson,
        _beginnerTutorialRemoteConfigKey:
            '{"schemaVersion":1,"worldview":[],"features":[]}',
        'badge_info':
            '{"schemaVersion":1,"badges":[{"id":"2026_first_light","nameZh":"創始之光","nameEn":"First Light","description":"參與封測，是NEAR的第一批倖存者"}]}',
        'profile_card_styles': '{"schemaVersion":1,"styles":[]}',
        'profile_store_links':
            '{"schemaVersion":1,"redirectUrl":"https://near-6dcb3.web.app/download","androidStoreUrl":"https://play.google.com/store/apps/details?id=tw.near.app","iosStoreUrl":"https://apps.apple.com/tw/search?term=NEAR"}',
      });

      _setProgress(0.05, '正在同步資料版本');
      var remoteDataAvailable = false;
      try {
        await remoteConfig.fetchAndActivate();
        remoteDataAvailable = true;
        _setProgress(0.08, '資料版本同步完成');
      } catch (error, stackTrace) {
        debugPrint('Init Remote Config fetch failed: $error');
        debugPrintStack(stackTrace: stackTrace);
        _setProgress(0.08, '網路暫時不可用，改用本機資料');
      }

      if (!_isCurrent(token)) return;

      final versions = _readContentVersions(
        remoteConfig,
        remoteDataAvailable: remoteDataAvailable,
      );

      await _initializeLimitedTimeEvents(
        remoteConfig: remoteConfig,
        contentVersion: versions.limitedTimeEvents,
        remoteDataAvailable: remoteDataAvailable,
      );

      _setProgress(0.10, '限時活動設定已就緒');

      await _initializeBadgeInfo(
        remoteConfig: remoteConfig,
        contentVersion: versions.badgeInfo,
        remoteDataAvailable: remoteDataAvailable,
      );

      await _initializeOfficialMarket(
        remoteConfig: remoteConfig,
        contentVersion: versions.officialMarket,
        remoteDataAvailable: remoteDataAvailable,
      );

      await _initializeInterestQuestionBank(
        contentVersion: versions.interestQuestions,
        remoteDataAvailable: remoteDataAvailable,
      );

      _setProgress(0.14, '興趣題庫已就緒');

      await StationService.ensureLoaded(
        forceReload: true,
        activatedRemoteConfig: remoteConfig,
        contentVersion: versions.stations,
        remoteDataAvailable: remoteDataAvailable,
        onProgress: (stationProgress, status) {
          if (!_isCurrent(token)) return;

          final end = widget.showTutorial ? 0.76 : 0.86;
          final mapped = 0.10 + stationProgress.clamp(0.0, 1.0) * (end - 0.10);

          _setProgress(mapped, status);
        },
      );

      if (!_isCurrent(token)) return;

      if (widget.showTutorial) {
        _setProgress(0.77, '正在接收倖存者引導資料');

        final tutorial = _readBeginnerTutorial(remoteConfig);
        final pages = tutorial.pages;
        final totalImages = pages.length;

        if (totalImages == 0) {
          throw const _InitFailure('新手引導沒有可顯示的頁面。');
        }

        final images = await _loadTutorialImages(
          tutorial: tutorial,
          token: token,
          onFileLoaded: (loadedCount) {
            final mapped = 0.77 + (loadedCount / totalImages.toDouble()) * 0.13;
            _setProgress(mapped, '正在讀取新手指引 $loadedCount / $totalImages');
          },
        );

        if (!_isCurrent(token)) return;

        _tutorialData = tutorial;
        _tutorialImagesByPageId = images;

        // 圖片已並行下載；解碼預熱也一起並行，避免逐張等待。
        await Future.wait(
          images.values.map(
            (bytes) => precacheImage(MemoryImage(bytes), context),
          ),
        );

        if (!_isCurrent(token)) return;

        setState(() {
          _showTutorialLayer = true;
          _tutorialVisible = true;
        });
      }

      _setProgress(widget.showTutorial ? 0.91 : 0.88, '正在預熱首頁資源');

      await _precachePromoAssets();

      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;

      if (!_isCurrent(token)) return;

      _setProgress(0.97, widget.showTutorial ? '新手引導準備完成' : '即將進入 near');

      await Future<void>.delayed(const Duration(milliseconds: 360));

      if (!_isCurrent(token)) return;

      _setProgress(1.0, '連線完成');

      await Future<void>.delayed(const Duration(milliseconds: 460));

      if (!_isCurrent(token) || !mounted) return;

      setState(() {
        _isLoading = false;
        _showOverlay = false;
      });

      if (!widget.showTutorial) {
        // 等待初始化遮罩淡出完成後，才允許 HomePage 顯示興趣面板。
        await Future<void>.delayed(const Duration(milliseconds: 760));
        if (!_isCurrent(token)) return;
        await WidgetsBinding.instance.endOfFrame;
        _completeHomeReady();
      }
    } catch (error, stackTrace) {
      debugPrint('InitPage initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_isCurrent(token) || !mounted) return;

      final message = switch (error) {
        _InitFailure failure => failure.message,
        StationInitializationException stationError => stationError.message,
        _ => '初始化失敗，請確認網路連線後重試。',
      };

      setState(() {
        _isLoading = false;
        _hasError = true;
        _errorMessage = message;
        _status = '等待重新連線';
        _targetProgress = 0.0;
      });
    }
  }

  BeginnerTutorialData _readBeginnerTutorial(
    FirebaseRemoteConfig remoteConfig,
  ) {
    final raw = remoteConfig.getString(_beginnerTutorialRemoteConfigKey).trim();

    try {
      return BeginnerTutorialData.fromRemoteConfigJson(raw);
    } catch (error, stackTrace) {
      debugPrint('Invalid beginner_tutorial Remote Config: $error');
      debugPrintStack(stackTrace: stackTrace);
      throw const _InitFailure('新手引導設定格式錯誤，請稍後重試。');
    }
  }

  Future<Map<String, Uint8List>> _loadTutorialImages({
    required BeginnerTutorialData tutorial,
    required int token,
    required ValueChanged<int> onFileLoaded,
  }) async {
    final pages = tutorial.pages;
    var loadedCount = 0;

    // Firebase Storage 沒有這批圖片的單一 bundle 檔，因此這裡用 Future.wait
    // 同時發出所有圖片下載，不再逐張 await。
    final entries = await Future.wait(
      pages.map((page) async {
        if (!_isCurrent(token)) {
          throw const _InitFailure('初始化流程已取消。');
        }

        try {
          final bytes = await FirebaseStorage.instance
              .ref(page.imagePath)
              .getData(_maxTutorialImageBytes)
              .timeout(const Duration(seconds: 20));

          if (bytes == null || bytes.isEmpty) {
            throw _InitFailure('新手指引圖片為空：${page.imagePath}');
          }

          loadedCount += 1;
          onFileLoaded(loadedCount);

          return MapEntry<String, Uint8List>(page.id, bytes);
        } on TimeoutException {
          throw const _InitFailure('讀取新手指引逾時，請重新連線後再試。');
        } on FirebaseException catch (error) {
          debugPrint(
            'Tutorial image download failed: '
            'path=${page.imagePath}, code=${error.code}',
          );
          throw const _InitFailure('無法讀取新手指引資源，請稍後重試。');
        }
      }),
    );

    if (!_isCurrent(token)) {
      throw const _InitFailure('初始化流程已取消。');
    }

    return Map<String, Uint8List>.unmodifiable(
      Map<String, Uint8List>.fromEntries(entries),
    );
  }

  Future<void> _finishTutorial() async {
    if (!mounted || !_showTutorialLayer) return;

    setState(() {
      _tutorialVisible = false;
    });

    await Future<void>.delayed(const Duration(milliseconds: 650));

    if (!mounted) return;

    setState(() {
      _showTutorialLayer = false;
      _tutorialData = null;
      _tutorialImagesByPageId = const <String, Uint8List>{};
    });

    await WidgetsBinding.instance.endOfFrame;
    _completeHomeReady();
  }

  void _completeHomeReady() {
    if (!_homeReadyCompleter.isCompleted) {
      _homeReadyCompleter.complete();
    }
  }

  bool _isCurrent(int token) {
    return mounted && token == _runToken;
  }

  InitContentVersions _readContentVersions(
    FirebaseRemoteConfig remoteConfig, {
    required bool remoteDataAvailable,
  }) {
    if (!remoteDataAvailable) return const InitContentVersions();

    try {
      return InitContentVersions.fromRemoteConfig(
        remoteConfig.getString(InitContentVersions.remoteConfigKey),
      );
    } catch (error, stackTrace) {
      // 版本清單錯誤時退回舊行為：重新解析／下載遠端內容，不使用版本命中快取。
      debugPrint('Invalid init content versions: $error');
      debugPrintStack(stackTrace: stackTrace);
      unawaited(
        CrashReportingService.recordCaughtError(
          error,
          stackTrace,
          feature: 'init_content',
          operation: 'parse_version_config',
        ),
      );
      return const InitContentVersions();
    }
  }

  Future<void> _initializeInterestQuestionBank({
    required String? contentVersion,
    required bool remoteDataAvailable,
  }) async {
    InterestBank.resetToFallback();

    if (remoteDataAvailable && contentVersion != null) {
      final matchingCache = await InitContentCacheService.readExact(
        dataset: InitContentCacheService.interestQuestionsDataset,
        version: contentVersion,
      );
      if (_tryInitializeInterestQuestionBank(matchingCache)) return;
    } else if (!remoteDataAvailable) {
      final lastSuccess = await InitContentCacheService.readLatest(
        InitContentCacheService.interestQuestionsDataset,
      );
      if (_tryInitializeInterestQuestionBank(lastSuccess)) return;
    }

    try {
      final bytes = await FirebaseStorage.instance
          .ref(InterestService.questionBankStoragePath)
          .getData(_maxInterestQuestionBankBytes);
      if (bytes == null || bytes.isEmpty) {
        throw const FormatException('Storage interest question bank is empty');
      }

      final storageJson = utf8.decode(bytes);
      if (!_tryInitializeInterestQuestionBank(storageJson)) {
        throw const FormatException(
          'Storage interest question bank is invalid',
        );
      }

      try {
        await InitContentCacheService.write(
          dataset: InitContentCacheService.interestQuestionsDataset,
          version: contentVersion,
          payload: storageJson,
        );
      } catch (error, stackTrace) {
        debugPrint('Interest question bank cache write skipped: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
      return;
    } catch (error, stackTrace) {
      debugPrint('Interest question bank Storage load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      unawaited(
        CrashReportingService.recordCaughtError(
          error,
          stackTrace,
          feature: 'interest_questions',
          operation: 'load_question_bank_from_storage',
        ),
      );
    }

    try {
      final bundledJson = await rootBundle.loadString(
        'assets/data/interests/question_bank.json',
      );
      if (_tryInitializeInterestQuestionBank(bundledJson)) return;
    } catch (error, stackTrace) {
      debugPrint('Bundled interest question bank load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    // Keep the embedded fallback so an invalid downloaded payload never blocks
    // the rest of the app initialization.
    InterestBank.resetToFallback();
  }

  Future<void> _initializeBadgeInfo({
    required FirebaseRemoteConfig remoteConfig,
    required String? contentVersion,
    required bool remoteDataAvailable,
  }) async {
    if (remoteDataAvailable && contentVersion != null) {
      final matchingCache = await InitContentCacheService.readExact(
        dataset: InitContentCacheService.badgeInfoDataset,
        version: contentVersion,
      );
      if (_isValidBadgeInfo(matchingCache)) return;
    } else {
      final lastSuccess = await InitContentCacheService.readLatest(
        InitContentCacheService.badgeInfoDataset,
      );
      if (_isValidBadgeInfo(lastSuccess)) return;
    }

    final remoteJson = remoteConfig.getString('badge_info').trim();
    if (!_isValidBadgeInfo(remoteJson)) return;

    try {
      await InitContentCacheService.write(
        dataset: InitContentCacheService.badgeInfoDataset,
        version: contentVersion,
        payload: remoteJson,
      );
    } catch (error, stackTrace) {
      debugPrint('Badge info cache write skipped: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  bool _isValidBadgeInfo(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;

    try {
      final decoded = jsonDecode(raw);
      final dynamic entries = decoded is List
          ? decoded
          : decoded is Map
          ? decoded['badges']
          : null;
      return entries is List;
    } catch (_) {
      return false;
    }
  }

  bool _tryInitializeInterestQuestionBank(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    try {
      InterestBank.initializeFromJson(raw);
      return true;
    } catch (error, stackTrace) {
      debugPrint('Invalid interest question bank: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  Future<void> _initializeOfficialMarket({
    required FirebaseRemoteConfig remoteConfig,
    required String? contentVersion,
    required bool remoteDataAvailable,
  }) async {
    OfficialMarketService.reset();

    if (remoteDataAvailable && contentVersion != null) {
      final matchingCache = await InitContentCacheService.readExact(
        dataset: InitContentCacheService.officialMarketDataset,
        version: contentVersion,
      );
      if (_tryInitializeOfficialMarket(matchingCache)) return;
    } else if (!remoteDataAvailable) {
      final lastSuccess = await InitContentCacheService.readLatest(
        InitContentCacheService.officialMarketDataset,
      );
      if (_tryInitializeOfficialMarket(lastSuccess)) return;
    }

    try {
      final remoteJson = remoteConfig
          .getString(OfficialMarketService.remoteConfigKey)
          .trim();
      if (!_tryInitializeOfficialMarket(remoteJson)) {
        throw const FormatException('official_market 內容不合法');
      }
      await InitContentCacheService.write(
        dataset: InitContentCacheService.officialMarketDataset,
        version: contentVersion,
        payload: remoteJson,
      );
      return;
    } catch (error, stackTrace) {
      debugPrint('Official market remote data unavailable: $error');
      debugPrintStack(stackTrace: stackTrace);

      final lastSuccess = await InitContentCacheService.readLatest(
        InitContentCacheService.officialMarketDataset,
      );
      if (_tryInitializeOfficialMarket(lastSuccess)) return;

      OfficialMarketService.initializeFromJson(
        OfficialMarketService.fallbackJson,
      );
      unawaited(
        CrashReportingService.recordCaughtError(
          error,
          stackTrace,
          feature: 'official_market',
          operation: 'initialize_without_cache',
        ),
      );
    }
  }

  bool _tryInitializeOfficialMarket(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;
    try {
      OfficialMarketService.initializeFromJson(raw);
      return true;
    } catch (error, stackTrace) {
      debugPrint('Invalid official market config: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  Future<void> _initializeLimitedTimeEvents({
    required FirebaseRemoteConfig remoteConfig,
    required String? contentVersion,
    required bool remoteDataAvailable,
  }) async {
    if (remoteDataAvailable && contentVersion != null) {
      final matchingCache = await InitContentCacheService.readExact(
        dataset: InitContentCacheService.limitedTimeEventsDataset,
        version: contentVersion,
      );
      if (_tryInitializeLimitedTimeEvents(matchingCache)) return;
    } else if (!remoteDataAvailable) {
      final lastSuccess = await InitContentCacheService.readLatest(
        InitContentCacheService.limitedTimeEventsDataset,
      );
      if (_tryInitializeLimitedTimeEvents(lastSuccess)) return;
    }

    final remoteJson = remoteConfig
        .getString(LimitedTimeEventManager.remoteConfigKey)
        .trim();
    try {
      LimitedTimeEventManager.instance.initializeFromRemoteConfigJson(
        remoteJson,
      );
      try {
        await InitContentCacheService.write(
          dataset: InitContentCacheService.limitedTimeEventsDataset,
          version: contentVersion,
          payload: remoteJson,
        );
      } catch (error, stackTrace) {
        debugPrint('Limited Time Event cache write skipped: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    } catch (remoteError, remoteStackTrace) {
      debugPrint('Limited Time Event remote config invalid: $remoteError');
      debugPrintStack(stackTrace: remoteStackTrace);

      final lastSuccess = await InitContentCacheService.readLatest(
        InitContentCacheService.limitedTimeEventsDataset,
      );
      if (_tryInitializeLimitedTimeEvents(lastSuccess)) return;
      await CrashReportingService.recordCaughtError(
        remoteError,
        remoteStackTrace,
        feature: 'limited_time_events',
        operation: 'parse_remote_config_without_cache',
      );
      rethrow;
    }
  }

  bool _tryInitializeLimitedTimeEvents(String? raw) {
    if (raw == null || raw.trim().isEmpty) return false;

    try {
      LimitedTimeEventManager.instance.initializeFromRemoteConfigJson(raw);
      return true;
    } catch (error, stackTrace) {
      debugPrint('Limited Time Event cache invalid: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  void _setProgress(double value, String status) {
    if (!mounted) return;

    setState(() {
      _targetProgress = max(_targetProgress, value.clamp(0.0, 1.0));
      _status = status;
    });
  }

  Future<void> _precachePromoAssets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);

      final assetPaths = manifest
          .listAssets()
          .where((path) {
            final lower = path.toLowerCase();

            final isImage =
                lower.endsWith('.png') ||
                lower.endsWith('.jpg') ||
                lower.endsWith('.jpeg') ||
                lower.endsWith('.webp');

            return isImage &&
                (lower.contains('/promo') ||
                    lower.contains('/carousel') ||
                    lower.contains('/banner'));
          })
          .toList(growable: false);

      for (final path in assetPaths) {
        if (!mounted) return;
        await precacheImage(AssetImage(path), context);
      }
    } catch (error, stackTrace) {
      debugPrint('Promo image precache skipped: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  @override
  void dispose() {
    _runToken++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: Stack(
          fit: StackFit.expand,
          children: [
            IgnorePointer(
              ignoring: _showOverlay || _showTutorialLayer,
              child: HomePage(
                initialInterestSurveyReady: _homeReadyCompleter.future,
              ),
            ),

            if (_showTutorialLayer &&
                _tutorialData != null &&
                _tutorialImagesByPageId.isNotEmpty)
              IgnorePointer(
                ignoring: !_tutorialVisible || _showOverlay,
                child: AnimatedOpacity(
                  opacity: _tutorialVisible ? 1 : 0,
                  duration: const Duration(milliseconds: 620),
                  curve: Curves.easeInOutCubic,
                  child: TutorialPage(
                    tutorial: _tutorialData!,
                    imageBytesByPageId: _tutorialImagesByPageId,
                    onFinished: _finishTutorial,
                  ),
                ),
              ),

            IgnorePointer(
              ignoring: !_showOverlay,
              child: AnimatedOpacity(
                opacity: _showOverlay ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 760),
                curve: Curves.easeInOutCubic,
                child: _InitOverlay(
                  backgroundAsset: InitPage.backgroundAsset,
                  progress: _targetProgress,
                  status: _status,
                  hint: _hint,
                  isLoading: _isLoading,
                  hasError: _hasError,
                  errorMessage: _errorMessage,
                  onRetry: _startInitialization,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InitOverlay extends StatelessWidget {
  final String backgroundAsset;
  final double progress;
  final String status;
  final String hint;
  final bool isLoading;
  final bool hasError;
  final String errorMessage;
  final VoidCallback onRetry;

  const _InitOverlay({
    required this.backgroundAsset,
    required this.progress,
    required this.status,
    required this.hint,
    required this.isLoading,
    required this.hasError,
    required this.errorMessage,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          backgroundAsset,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          gaplessPlayback: true,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color(0x18000000),
                Color(0x40000000),
                Color(0xEB000000),
              ],
              stops: <double>[0.0, 0.58, 1.0],
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
            child: Column(
              children: [
                const Spacer(),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: hasError
                      ? _ErrorPanel(
                          key: const ValueKey<String>('error'),
                          message: errorMessage,
                          onRetry: onRetry,
                        )
                      : const SizedBox.shrink(key: ValueKey<String>('normal')),
                ),
                if (hasError) const SizedBox(height: 26),
                if (!hasError)
                  _BottomLoadingPanel(
                    progress: progress,
                    status: status,
                    hint: hint,
                    isLoading: isLoading,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BottomLoadingPanel extends StatelessWidget {
  static const Color _lighthouseCyan = Color(0xFFBCEDE8);
  static const Color _lighthouseCyanBright = Color(0xFFD9FFFA);
  static const Color _progressTrack = Color(0x4D9CB4BB);

  final double progress;
  final String status;
  final String hint;
  final bool isLoading;

  const _BottomLoadingPanel({
    required this.progress,
    required this.status,
    required this.hint,
    required this.isLoading,
  });

  @override
  Widget build(BuildContext context) {
    final percentage = (progress.clamp(0.0, 1.0) * 100).round();

    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: double.infinity,
            height: 26,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Text(
                  hint,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFF0F5FA),
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.15,
                    height: 1.1,
                    shadows: <Shadow>[
                      Shadow(color: Color(0xCC000000), blurRadius: 8),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  child: Align(
                    key: ValueKey<String>(status),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFD4DEE8),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.1,
                        shadows: <Shadow>[
                          Shadow(color: Color(0xCC000000), blurRadius: 6),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Text(
                '$percentage%',
                style: const TextStyle(
                  color: _lighthouseCyanBright,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  shadows: <Shadow>[
                    Shadow(color: Color(0xCC69DCD2), blurRadius: 10),
                    Shadow(color: Color(0xCC000000), blurRadius: 4),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            height: 10,
            padding: const EdgeInsets.all(1),
            decoration: BoxDecoration(
              color: const Color(0x73070D12),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: _lighthouseCyan.withOpacity(0.32),
                width: 1,
              ),
              boxShadow: const <BoxShadow>[
                BoxShadow(
                  color: Color(0x66000000),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: _progressTrack),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: progress.clamp(0.0, 1.0)),
                      duration: const Duration(milliseconds: 560),
                      curve: Curves.easeOutCubic,
                      builder: (context, animatedProgress, child) {
                        return FractionallySizedBox(
                          widthFactor: animatedProgress.clamp(0.0, 1.0),
                          heightFactor: 1,
                          alignment: Alignment.centerLeft,
                          child: child,
                        );
                      },
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.centerLeft,
                            end: Alignment.centerRight,
                            colors: <Color>[
                              Color(0xFF82D8D2),
                              _lighthouseCyan,
                              _lighthouseCyanBright,
                            ],
                            stops: <double>[0.0, 0.72, 1.0],
                          ),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: Color(0xCC8DE9E1),
                              blurRadius: 12,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isLoading) const SizedBox(height: 2),
        ],
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorPanel({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xE0161A22),
        border: Border.all(color: Colors.white.withOpacity(0.15)),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x88000000),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.signal_wifi_connected_no_internet_4_rounded,
            color: Colors.white,
            size: 34,
          ),
          const SizedBox(height: 10),
          const Text(
            '無法完成初始化',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFCED7E5),
              fontSize: 13,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('重新連線'),
            ),
          ),
        ],
      ),
    );
  }
}

class _InitFailure implements Exception {
  final String message;

  const _InitFailure(this.message);

  @override
  String toString() => message;
}
