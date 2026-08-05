// lib/screens/init_page.dart

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../home_page.dart';
import '../../materials/app_colors.dart';
import '../../materials/init_lines.dart';
import '../../services/station_service.dart';

class InitPage extends StatefulWidget {
  static const String backgroundAsset = 'assets/img/init_background.webp';

  const InitPage({super.key});

  @override
  State<InitPage> createState() => _InitPageState();
}

class _InitPageState extends State<InitPage> {
  final Random _random = Random();

  double _targetProgress = 0;

  String _status = '正在準備倖存者網路';

  late String _hint;

  bool _isLoading = true;
  bool _showOverlay = true;
  bool _hasError = false;

  String _errorMessage = '';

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
      _targetProgress = 0.01;
      _status = '正在確認網路連線';
      _hint = InitLines.random(_random);
    });

    try {
      final online = await _hasInternetConnection();

      if (!online) {
        throw const _InitFailure('目前無法連接網路，請確認 Wi-Fi 或行動網路後重試。');
      }

      if (!_isCurrent(token)) return;

      /*
       * init_background.webp 應該已經在 AuthPage 的
       * _AuthenticatedInitGate 中完成 precacheImage。
       *
       * 因此這裡不再重新解碼背景，避免進入 InitPage 後
       * 才出現背景圖片。
       */
      _setProgress(0.08, '初始化畫面已就緒');

      await StationService.ensureLoaded(
        forceReload: true,
        onProgress: (stationProgress, status) {
          if (!_isCurrent(token)) return;

          /*
           * StationService 回傳的 0～1，
           * 映射至初始化頁面的 8%～86%。
           */
          final mapped = 0.08 + stationProgress.clamp(0.0, 1.0) * 0.78;

          _setProgress(mapped, status);
        },
      );

      if (!_isCurrent(token)) return;

      _setProgress(0.88, '正在預熱首頁資源');

      await _precachePromoAssets();

      /*
       * HomePage 從 InitPage 建立時就已經存在於遮罩後方。
       *
       * 等待至少兩個 frame，讓首頁及 PromoCarouselWidget
       * 完成 build、layout 與圖片解碼。
       */
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;

      if (!_isCurrent(token)) return;

      _setProgress(0.97, '即將進入 near');

      await Future<void>.delayed(const Duration(milliseconds: 380));

      if (!_isCurrent(token)) return;

      _setProgress(1.0, '連線完成');

      /*
       * 稍微保留完成畫面，讓 100% 不會一閃而過。
       */
      await Future<void>.delayed(const Duration(milliseconds: 420));

      if (!_isCurrent(token) || !mounted) return;

      setState(() {
        _isLoading = false;
        _showOverlay = false;
      });
    } catch (error) {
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
        _status = '連線中斷';
      });
    }
  }

  bool _isCurrent(int token) {
    return mounted && token == _runToken;
  }

  void _setProgress(double value, String status) {
    if (!mounted) return;

    setState(() {
      /*
       * 不允許進度倒退，避免進度條突然向左縮短。
       */
      _targetProgress = max(_targetProgress, value.clamp(0.0, 1.0));

      _status = status;
    });
  }

  Future<bool> _hasInternetConnection() async {
    try {
      final result = await InternetAddress.lookup(
        'firebase.google.com',
      ).timeout(const Duration(seconds: 6));

      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on Object {
      return false;
    }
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

            /*
         * 自動預載常見 promo、carousel、banner
         * 資料夾中的圖片。
         */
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
      /*
       * Promo 圖片預載失敗不應該阻擋進入首頁。
       */
      debugPrint('Promo image precache skipped: $error');

      debugPrintStack(stackTrace: stackTrace);
    }
  }

  @override
  void dispose() {
    /*
     * 讓正在執行中的舊初始化流程失效。
     */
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
            /*
             * HomePage 一開始就存在於載入遮罩後方，
             * 避免完成載入後才第一次建立首頁。
             */
            IgnorePointer(ignoring: _showOverlay, child: const HomePage()),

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

        /*
         * 下方漸暗，增加提示字、狀態與進度條的可讀性。
         */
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
            /*
             * SafeArea 已經處理底部 Home Indicator，
             * 因此這裡不用再重複加入 MediaQuery bottom padding。
             */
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
  /*
   * 燈塔光源的淡青色。
   */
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
          /*
           * 遊戲提示：
           *
           * 1. 佔滿可用寬度。
           * 2. FittedBox 使用 center。
           * 3. Text 使用 TextAlign.center。
           * 4. 固定一行，過長時縮小，不換行。
           */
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

          /*
           * 外層淡青色邊框讓進度條在深色背景上更清楚。
           */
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
                  /*
                   * 未完成部分。
                   */
                  const ColoredBox(color: _progressTrack),

                  /*
                   * 已完成部分。
                   */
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

          /*
           * 保留少量底部空間，避免進度條過度貼近螢幕邊緣。
           */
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
