import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:near/screens/firmament_station_page.dart';
import 'package:near/widgets/promo_carousel_widget.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../materials/guardian_info.dart'; // 顏色統一從這裡來，詳見 design.md
import '../materials/init_lines.dart';
import '../services/interest_service.dart';
import '../widgets/interest_widgets.dart';
import './screens/station_selection_page.dart'; // 確保路徑正確
import './screens/home_drawer_page.dart';
import 'screens/workshop_page.dart'; // 引入你的 Drawer 頁面

class HomePage extends StatefulWidget {
  final Future<void>? initialInterestSurveyReady;

  const HomePage({super.key, this.initialInterestSurveyReady});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static bool _interestSurveyFlowActive = false;
  bool _interestSurveyCheckInProgress = false;

  @override
  void initState() {
    super.initState();

    final initialInterestSurveyReady = widget.initialInterestSurveyReady;
    if (initialInterestSurveyReady != null) {
      unawaited(
        initialInterestSurveyReady.then((_) {
          if (mounted) unawaited(_maybeShowInterestSurvey());
        }),
      );
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_maybeShowInterestSurvey());
    });
  }

  Future<void> _maybeShowInterestSurvey() async {
    if (_interestSurveyCheckInProgress || _interestSurveyFlowActive) return;
    _interestSurveyCheckInProgress = true;
    _interestSurveyFlowActive = true;

    try {
      await _runInterestSurveyFlow();
    } finally {
      _interestSurveyCheckInProgress = false;
      _interestSurveyFlowActive = false;
    }
  }

  Future<void> _runInterestSurveyFlow() async {
    final uid = AppData.stationUser?.uid;
    if (uid == null || uid.isEmpty) return;
    final service = InterestService();
    if (!await service.getBoolSetting(uid, InterestService.surveyEnabledKey)) {
      return;
    }

    // SQLite 是興趣調查的主要來源；先確認是否已經選過至少一個興趣。
    final selected = await service.getSelectedCategories(uid);
    if (selected.isEmpty) {
      // 尚未選過興趣時，每次進入 Home 都要重新提供選擇。
      await service.reserveTodayPrompt(uid, 'categories');
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.cardBackground,
        builder: (sheetContext) => InterestSurveySheet(
          uid: uid,
          questions: const <InterestQuestion>[],
          initialCategories: selected,
          onComplete: (categoryIds, answers) => service.saveSurvey(
            uid: uid,
            categoryIds: categoryIds,
            answers: answers,
          ),
        ),
      );
      return;
    }

    // 已選過興趣後，每天最多顯示一次三題；當所有題目回答完後停止顯示。
    if (await service.hasShownToday(uid)) return;
    final questions = await service.selectQuestions(uid);
    if (questions.isEmpty) return;
    await service.reserveTodayPrompt(uid, 'questions');
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardBackground,
      builder: (sheetContext) => InterestSurveySheet(
        uid: uid,
        questions: questions,
        initialCategories: selected,
        onComplete: (categoryIds, answers) => service.saveSurvey(
          uid: uid,
          categoryIds: categoryIds,
          answers: answers,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      drawer: const HomeDrawerPage(), // ⬅️ 保持原有邏輯：將 Drawer 綁定到左側
      body: Stack(
        children: [
          // 背景：細網格 + 暗角，營造終端機介面的氛圍
          Positioned.fill(
            child: CustomPaint(painter: _BackgroundGridPainter()),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 24.0,
                vertical: 20.0,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Top Bar：Menu + App Name + 訊號狀態 ──
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Builder(
                                builder: (context) => IconButton(
                                  icon: const Icon(
                                    Icons.menu_rounded,
                                    color: AppColors.primaryBlue,
                                    size: 30,
                                  ),
                                  padding: EdgeInsets.zero,
                                  alignment: Alignment.centerLeft,
                                  onPressed: () {
                                    Scaffold.of(context).openDrawer();
                                  },
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Text(
                                'near.',
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.primaryBlue,
                                  letterSpacing: -1.0,
                                ),
                              ),
                              const Spacer(),
                              // 右上角的訊號狀態燈，暗示「介面正在運作」
                              const _PulsingDot(
                                color: Color.fromARGB(255, 94, 164, 54),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'ONLINE',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 11,
                                  letterSpacing: 1.5,
                                  color: AppColors.primaryBlue.withOpacity(
                                    0.85,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // ── Illustration / Hero Banner ──
                          _HudFrame(
                            color: AppColors.primaryBlue,
                            child: PromoCarouselWidget(),
                          ),
                          const SizedBox(height: 16),

                          // ── Welcome Text ──
                          const Text(
                            '與鄰近的人相遇',
                            style: TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.bold,
                              color: AppColors.titleText,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '分享所聞、提問題，或者，只說句Hi',
                            style: TextStyle(
                              fontSize: 16,
                              color: AppColors.bodyText,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const _InitLinePanel(),

                          const Spacer(),
                          const SizedBox(height: 15),

                          // ── Call to Action Button - 搜尋附近站點（主要按鈕）──
                          _PrimaryGlowButton(
                            icon: Icons.radar,
                            label: '搜尋附近站點',
                            onPressed: () {
                              Navigator.push(
                                context,
                                PageRouteBuilder<void>(
                                  transitionDuration: const Duration(
                                    milliseconds: 220,
                                  ),
                                  reverseTransitionDuration: Duration.zero,
                                  pageBuilder:
                                      (
                                        context,
                                        animation,
                                        secondaryAnimation,
                                      ) => const StationSelectionPage(),
                                  transitionsBuilder:
                                      (
                                        context,
                                        animation,
                                        secondaryAnimation,
                                        child,
                                      ) {
                                        return FadeTransition(
                                          opacity: CurvedAnimation(
                                            parent: animation,
                                            curve: Curves.easeOut,
                                          ),
                                          child: child,
                                        );
                                      },
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 16),

                          // ── 個人工作坊 Button（終端機外框按鈕）──
                          _TerminalActionButton(
                            tag: 'WKS',
                            icon: Icons.construction_rounded,
                            label: '個人工作坊',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const WorkshopPage(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 16),

                          // ── 蒼穹空間站（終端機外框按鈕）──
                          _TerminalActionButton(
                            tag: 'FSS',
                            icon: Icons.satellite_alt_rounded,
                            label: '蒼穹空間站',
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const FirmamentStationPage(),
                                ),
                              );
                            },
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 只顯示 guardian_list 中帶有 [selected] 前綴的守護神。
          // 使用單一文件 listener；未裝備時不建立漂浮動畫。
          const Positioned.fill(
            child: IgnorePointer(child: _EquippedGuardianOverlay()),
          ),
        ],
      ),
    );
  }
}

class _InitLinePanel extends StatefulWidget {
  const _InitLinePanel();

  @override
  State<_InitLinePanel> createState() => _InitLinePanelState();
}

class _InitLinePanelState extends State<_InitLinePanel>
    with WidgetsBindingObserver {
  static const Duration _displayDuration = Duration(seconds: 7);

  late final List<String> _lines;
  Timer? _timer;
  int _currentIndex = 0;
  bool? _tickerModeEnabled;
  bool _isAppActive = true;
  double _horizontalDragDistance = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lines = List<String>.of(InitLines.values)..shuffle(math.Random());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;
    _timer?.cancel();
    if (_isAppActive) _scheduleNextLine();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (_tickerModeEnabled == enabled) return;

    final wasEnabled = _tickerModeEnabled;
    _tickerModeEnabled = enabled;
    _timer?.cancel();

    if (!enabled || _lines.isEmpty) return;
    if (wasEnabled == false) {
      _lines.shuffle(math.Random());
      _currentIndex = 0;
    }
    _scheduleNextLine();
  }

  void _scheduleNextLine() {
    _timer?.cancel();
    if (!_isAppActive || _tickerModeEnabled != true || _lines.length <= 1) {
      return;
    }
    _timer = Timer(_displayDuration, () {
      if (!mounted || _tickerModeEnabled != true) return;
      _showRelativeLine(1);
    });
  }

  void _showRelativeLine(int offset) {
    if (_lines.isEmpty) return;
    setState(() {
      _currentIndex = (_currentIndex + offset) % _lines.length;
    });
    _scheduleNextLine();
  }

  void _handleHorizontalDragStart(DragStartDetails details) {
    _horizontalDragDistance = 0;
  }

  void _handleHorizontalDragUpdate(DragUpdateDetails details) {
    _horizontalDragDistance += details.delta.dx;
  }

  void _handleHorizontalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final dragDistance = _horizontalDragDistance;
    _horizontalDragDistance = 0;

    final direction = dragDistance.abs() >= 28
        ? dragDistance
        : velocity.abs() >= 300
        ? velocity
        : 0.0;
    if (direction == 0) return;

    _showRelativeLine(direction.isNegative ? 1 : -1);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_lines.isEmpty) return const SizedBox(height: 60);

    return SizedBox(
      height: 60,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.cardBackground.withValues(alpha: .56),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: AppColors.primaryBlue.withValues(alpha: .2),
          ),
          boxShadow: const [
            BoxShadow(
              color: AppColors.softShadow,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Semantics(
          label: '提示台詞，左右滑動切換',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: _handleHorizontalDragStart,
            onHorizontalDragUpdate: _handleHorizontalDragUpdate,
            onHorizontalDragEnd: _handleHorizontalDragEnd,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: LayoutBuilder(
                builder: (context, constraints) => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: SizedBox(
                    key: ValueKey(_lines[_currentIndex]),
                    width: constraints.maxWidth,
                    height: constraints.maxHeight,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: constraints.maxWidth,
                        child: Text(
                          _lines[_currentIndex],
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.titleText,
                            fontSize: 13,
                            height: 1.35,
                          ),
                        ),
                      ),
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

class _EquippedGuardianOverlay extends StatelessWidget {
  const _EquippedGuardianOverlay();

  static const String _selectedPrefix = '[selected]';

  @override
  Widget build(BuildContext context) {
    // 建立 TickerMode 相依性。從其他頁面返回首頁時會重新 build，
    // 並直接使用 GuardianPage 已同步完成的 AppData，不再讀 Firestore。
    TickerMode.of(context);

    final guardianIds = AppData.stationUser?.guardian_ids ?? const <String>[];

    String? selectedGuardianId;
    for (final rawId in guardianIds) {
      if (!rawId.startsWith(_selectedPrefix)) continue;

      final id = rawId.substring(_selectedPrefix.length).trim();
      if (id.isNotEmpty) {
        selectedGuardianId = id;
        break;
      }
    }

    if (selectedGuardianId == null) {
      return const SizedBox.shrink();
    }

    final guardian = GuardianDictionary.guardians[selectedGuardianId];
    if (guardian == null || guardian.imagePath.isEmpty) {
      return const SizedBox.shrink();
    }

    return _FloatingGuardian(
      key: ValueKey(selectedGuardianId),
      assetPath: guardian.imagePath,
    );
  }
}

class _FloatingGuardian extends StatefulWidget {
  final String assetPath;
  final double size;

  const _FloatingGuardian({
    super.key,
    required this.assetPath,
    this.size = 120,
  });

  @override
  State<_FloatingGuardian> createState() => _FloatingGuardianState();
}

class _FloatingGuardianState extends State<_FloatingGuardian>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final math.Random _random = math.Random();

  late final AnimationController _controller;
  Animation<Offset>? _positionAnimation;
  Timer? _nextMoveTimer;

  Size _availableSize = Size.zero;
  Offset _currentPosition = const Offset(24, 180);
  Offset _targetPosition = const Offset(24, 180);

  bool _isMoving = false;
  bool _facesRight = true;
  bool _isAppActive = true;
  bool _hasInitialPosition = false;
  bool? _lastTickerModeEnabled;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _controller = AnimationController(vsync: this)
      ..addListener(() {
        final animation = _positionAnimation;
        if (!mounted || animation == null) return;

        setState(() {
          _currentPosition = animation.value;
        });
      })
      ..addStatusListener((status) {
        if (status != AnimationStatus.completed || !mounted) return;

        _currentPosition = _targetPosition;
        _isMoving = false;
        _scheduleNextMove();
      });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;

    if (!_isAppActive) {
      _nextMoveTimer?.cancel();

      if (_isMoving) {
        final animation = _positionAnimation;
        if (animation != null) {
          _currentPosition = animation.value;
          _targetPosition = _currentPosition;
        }
      }

      _controller.stop();
      _isMoving = false;
      return;
    }

    _controller.stop();
    _isMoving = false;
    _scheduleNextMove(delay: const Duration(milliseconds: 500));
  }

  void _handleTickerModeChanged(bool enabled) {
    if (!mounted) return;

    if (!enabled) {
      _nextMoveTimer?.cancel();

      // 路由被其他頁面蓋住時，TickerMode 會暫停 AnimationController。
      // 若保留 _isMoving=true，回到首頁後 _startRandomMove 會一直被擋住。
      if (_isMoving) {
        final animation = _positionAnimation;
        if (animation != null) {
          _currentPosition = animation.value;
          _targetPosition = _currentPosition;
        }

        _controller.stop();
        _isMoving = false;
      }
      return;
    }

    // 回到首頁時重新排程。即使先前動畫被系統暫停，也能再次開始移動。
    _controller.stop();
    _isMoving = false;
    _scheduleNextMove(delay: const Duration(milliseconds: 350));
  }

  bool get _canAnimate {
    if (!_isAppActive || !mounted) return false;
    final route = ModalRoute.of(context);
    return route == null || route.isCurrent;
  }

  void _initializePositionIfNeeded() {
    if (_hasInitialPosition || _availableSize == Size.zero) return;

    final maxX = math.max(0.0, _availableSize.width - widget.size);
    final maxY = math.max(0.0, _availableSize.height - widget.size);

    _currentPosition = Offset(maxX * 0.72, maxY * 0.35);
    _targetPosition = _currentPosition;
    _hasInitialPosition = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scheduleNextMove(delay: const Duration(seconds: 1));
      }
    });
  }

  void _scheduleNextMove({Duration? delay}) {
    _nextMoveTimer?.cancel();

    _nextMoveTimer = Timer(
      delay ?? Duration(milliseconds: 900 + _random.nextInt(2300)),
      () {
        if (!mounted) return;

        if (!_canAnimate) {
          _scheduleNextMove(delay: const Duration(milliseconds: 700));
          return;
        }

        _startRandomMove();
      },
    );
  }

  void _startRandomMove() {
    if (_availableSize == Size.zero || !_hasInitialPosition || _isMoving) {
      return;
    }

    final maxX = math.max(0.0, _availableSize.width - widget.size);
    final maxY = math.max(0.0, _availableSize.height - widget.size);
    final minY = math.min(80.0, maxY);

    final next = Offset(
      _random.nextDouble() * maxX,
      minY + _random.nextDouble() * math.max(0.0, maxY - minY),
    );

    final distance = (next - _currentPosition).distance;
    if (distance < 48) {
      _scheduleNextMove(delay: const Duration(milliseconds: 350));
      return;
    }

    _facesRight = next.dx >= _currentPosition.dx;
    _targetPosition = next;
    _isMoving = true;

    final durationMs = (distance * 11).clamp(1800, 4800).round();

    _positionAnimation =
        Tween<Offset>(begin: _currentPosition, end: _targetPosition).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeInOutSine),
        );

    _controller
      ..duration = Duration(milliseconds: durationMs)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nextMoveTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tickerModeEnabled = TickerMode.of(context);

    if (_lastTickerModeEnabled != tickerModeEnabled) {
      _lastTickerModeEnabled = tickerModeEnabled;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _handleTickerModeChanged(tickerModeEnabled);
        }
      });
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final nextSize = Size(constraints.maxWidth, constraints.maxHeight);

        if (_availableSize != nextSize) {
          _availableSize = nextSize;
          _initializePositionIfNeeded();
        }

        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned(
              left: _currentPosition.dx,
              top: _currentPosition.dy,
              width: widget.size,
              height: widget.size,
              child: RepaintBoundary(
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 260),
                  scale: _isMoving ? 1.0 : 0.96,
                  curve: Curves.easeInOut,
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.diagonal3Values(
                      _facesRight ? 1.0 : -1.0,
                      1.0,
                      1.0,
                    ),
                    child: Image.asset(
                      widget.assetPath,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BackgroundGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.backgroundDark,
    );

    final gridPaint = Paint()
      ..color = AppColors.bodyText.withOpacity(0.12)
      ..strokeWidth = 0.6;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final vignette = Paint()
      ..shader = RadialGradient(
        center: Alignment.center,
        radius: 1.1,
        colors: [Colors.transparent, Colors.black.withOpacity(0.55)],
        stops: const [0.55, 1.0],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, vignette);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// HUD 觀景窗外框：四角描邊 + 半透明底板，用來包裹 PromoCarouselWidget，
/// 讓輪播看起來像是監視器的即時畫面。
class _HudFrame extends StatelessWidget {
  final Widget child;
  final Color color;

  const _HudFrame({required this.child, this.color = AppColors.primaryBlue});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(0.4),
        border: Border.all(color: color.withOpacity(0.4), width: 1),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipRect(child: child),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _CornerBracketsPainter(color)),
            ),
          ),
        ],
      ),
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  final Color color;
  _CornerBracketsPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const len = 16.0;

    canvas.drawLine(const Offset(0, 0), const Offset(len, 0), paint);
    canvas.drawLine(const Offset(0, 0), const Offset(0, len), paint);

    canvas.drawLine(Offset(size.width, 0), Offset(size.width - len, 0), paint);
    canvas.drawLine(Offset(size.width, 0), Offset(size.width, len), paint);

    canvas.drawLine(Offset(0, size.height), Offset(len, size.height), paint);
    canvas.drawLine(
      Offset(0, size.height),
      Offset(0, size.height - len),
      paint,
    );

    canvas.drawLine(
      Offset(size.width, size.height),
      Offset(size.width - len, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width, size.height),
      Offset(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 緩慢呼吸的狀態燈，整個頁面唯一的動畫元素，代表「介面仍在運作」。
class _PulsingDot extends StatefulWidget {
  final Color color;
  const _PulsingDot({this.color = AppColors.primaryBlue});

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(
        begin: 0.3,
        end: 1.0,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.color,
          boxShadow: [
            BoxShadow(
              color: widget.color.withOpacity(0.8),
              blurRadius: 6,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}

/// 主要 CTA：科技藍 → 暖珊瑚漸層 + 發光
class _PrimaryGlowButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _PrimaryGlowButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: 58,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4.0), // 低圓角，維持終端機的機械感
        gradient: const LinearGradient(
          colors: [AppColors.primaryBlue, AppColors.accentPink],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.glowShadow,
            blurRadius: 20.0,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(4.0),
          onTap: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: AppColors.backgroundDark, size: 22),
              const SizedBox(width: 10),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: AppColors.backgroundDark,
                ),
              ),
              const SizedBox(width: 10),
              const _PulsingDot(color: AppColors.backgroundDark),
            ],
          ),
        ),
      ),
    );
  }
}

/// 次要按鈕：終端機外框樣式，帶有指令標籤
class _TerminalActionButton extends StatelessWidget {
  final String tag;
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const _TerminalActionButton({
    required this.tag,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.cardBackground.withOpacity(0.5),
          side: BorderSide(
            color: AppColors.primaryBlue.withOpacity(0.55),
            width: 1.2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(4.0),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppColors.primaryBlue.withOpacity(0.5),
                ),
              ),
              child: Text(
                tag,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  letterSpacing: 1.2,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Icon(icon, color: AppColors.primaryBlue, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: AppColors.titleText,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.primaryBlue.withOpacity(0.5),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
