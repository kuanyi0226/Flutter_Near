// lib/screens/init/tutorial_page.dart

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

enum BeginnerTutorialPageType { worldview, feature }

class BeginnerTutorialPageData {
  final String id;
  final BeginnerTutorialPageType type;
  final String imagePath;

  // 世界觀頁使用。
  final String chapter;
  final String title;
  final String body;

  // 功能介紹頁使用。
  final String section;
  final List<String> bullets;

  const BeginnerTutorialPageData({
    required this.id,
    required this.type,
    required this.imagePath,
    required this.title,
    this.chapter = '',
    this.body = '',
    this.section = '',
    this.bullets = const <String>[],
  });

  factory BeginnerTutorialPageData.fromMap(
    Map<String, dynamic> map, {
    required BeginnerTutorialPageType type,
  }) {
    final id = (map['id'] ?? '').toString().trim();
    final imagePath = (map['imagePath'] ?? '').toString().trim();
    final title = (map['title'] ?? '').toString().trim();

    if (id.isEmpty) {
      throw const FormatException('beginner_tutorial page 缺少 id');
    }
    if (imagePath.isEmpty) {
      throw FormatException('beginner_tutorial page[$id] 缺少 imagePath');
    }
    if (title.isEmpty) {
      throw FormatException('beginner_tutorial page[$id] 缺少 title');
    }

    if (type == BeginnerTutorialPageType.worldview) {
      final chapter = (map['chapter'] ?? '').toString().trim();
      final body = (map['body'] ?? '').toString();

      if (chapter.isEmpty || body.trim().isEmpty) {
        throw FormatException(
          'beginner_tutorial worldview[$id] 必須包含 chapter/title/body',
        );
      }

      return BeginnerTutorialPageData(
        id: id,
        type: type,
        imagePath: imagePath,
        chapter: chapter,
        title: title,
        body: body,
      );
    }

    final section = (map['section'] ?? '').toString().trim();
    final rawBullets = map['bullets'];
    final bullets = rawBullets is List
        ? rawBullets
              .map((item) => item.toString().trim())
              .where((item) => item.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    if (bullets.isEmpty) {
      throw FormatException(
        'beginner_tutorial feature[$id] 至少需要一個 bullets 項目',
      );
    }

    return BeginnerTutorialPageData(
      id: id,
      type: type,
      imagePath: imagePath,
      section: section,
      title: title,
      bullets: List<String>.unmodifiable(bullets),
    );
  }
}

class BeginnerTutorialData {
  final int schemaVersion;
  final List<BeginnerTutorialPageData> worldview;
  final List<BeginnerTutorialPageData> features;

  const BeginnerTutorialData({
    required this.schemaVersion,
    required this.worldview,
    required this.features,
  });

  List<BeginnerTutorialPageData> get pages =>
      List<BeginnerTutorialPageData>.unmodifiable(<BeginnerTutorialPageData>[
        ...worldview,
        ...features,
      ]);

  factory BeginnerTutorialData.fromRemoteConfigJson(String raw) {
    final text = raw.trim();
    if (text.isEmpty) {
      throw const FormatException('beginner_tutorial Remote Config 為空');
    }

    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const FormatException('beginner_tutorial 必須是 JSON object');
    }

    final root = Map<String, dynamic>.from(decoded);
    final rawWorldview = root['worldview'];
    final rawFeatures = root['features'];

    if (rawWorldview is! List || rawFeatures is! List) {
      throw const FormatException(
        'beginner_tutorial 必須包含 worldview 與 features 陣列',
      );
    }

    final worldview = rawWorldview
        .whereType<Map>()
        .map(
          (item) => BeginnerTutorialPageData.fromMap(
            Map<String, dynamic>.from(item),
            type: BeginnerTutorialPageType.worldview,
          ),
        )
        .toList(growable: false);

    final features = rawFeatures
        .whereType<Map>()
        .map(
          (item) => BeginnerTutorialPageData.fromMap(
            Map<String, dynamic>.from(item),
            type: BeginnerTutorialPageType.feature,
          ),
        )
        .toList(growable: false);

    if (worldview.isEmpty) {
      throw const FormatException('beginner_tutorial 至少需要一頁 worldview');
    }

    final ids = <String>{};
    for (final page in <BeginnerTutorialPageData>[...worldview, ...features]) {
      if (!ids.add(page.id)) {
        throw FormatException('beginner_tutorial page id 重複：${page.id}');
      }
    }

    return BeginnerTutorialData(
      schemaVersion: (root['schemaVersion'] as num?)?.toInt() ?? 1,
      worldview: List<BeginnerTutorialPageData>.unmodifiable(worldview),
      features: List<BeginnerTutorialPageData>.unmodifiable(features),
    );
  }
}

class TutorialPage extends StatefulWidget {
  final BeginnerTutorialData tutorial;
  final Map<String, Uint8List> imageBytesByPageId;
  final VoidCallback onFinished;

  const TutorialPage({
    super.key,
    required this.tutorial,
    required this.imageBytesByPageId,
    required this.onFinished,
  });

  @override
  State<TutorialPage> createState() => _TutorialPageState();
}

class _TutorialPageState extends State<TutorialPage>
    with TickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _ambientController;

  int _currentPage = 0;
  bool _changingPage = false;
  bool _finishing = false;

  List<BeginnerTutorialPageData> get _pages => widget.tutorial.pages;

  @override
  void initState() {
    super.initState();

    _pageController = PageController();

    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
  }

  Future<void> _nextPage() async {
    if (_changingPage || _finishing) return;

    if (_currentPage == _pages.length - 1) {
      await _finishTutorial();
      return;
    }

    setState(() {
      _changingPage = true;
    });

    await _pageController.nextPage(
      duration: const Duration(milliseconds: 920),
      curve: Curves.easeInOutCubicEmphasized,
    );

    if (!mounted) return;

    setState(() {
      _changingPage = false;
    });
  }

  Future<void> _skipFeatureIntroduction() async {
    if (_changingPage || _finishing) return;

    final current = _pages[_currentPage];
    if (current.type != BeginnerTutorialPageType.feature) return;

    await _finishTutorial();
  }

  Future<void> _finishTutorial() async {
    if (_finishing) return;

    setState(() {
      _finishing = true;
    });

    await Future<void>.delayed(const Duration(milliseconds: 460));

    if (mounted) {
      widget.onFinished();
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _pages[_currentPage];
    final isFeature = page.type == BeginnerTutorialPageType.feature;

    return PopScope(
      canPop: false,
      child: AnimatedOpacity(
        opacity: _finishing ? 0 : 1,
        duration: const Duration(milliseconds: 620),
        curve: Curves.easeInOutCubic,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pageController,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _pages.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                itemBuilder: (context, index) {
                  final item = _pages[index];
                  final imageBytes = widget.imageBytesByPageId[item.id];

                  if (imageBytes == null) {
                    return const ColoredBox(color: Colors.black);
                  }

                  return _TutorialBackground(
                    imageBytes: imageBytes,
                    pageIndex: index,
                    isActive: index == _currentPage,
                  );
                },
              ),

              // 世界觀原本的覆蓋方式保持不變。
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: <Color>[
                        Color(0x66000000),
                        Color(0x0D000000),
                        Color(0x26000000),
                        Color(0xB8000000),
                      ],
                      stops: <double>[0, 0.30, 0.67, 1],
                    ),
                  ),
                ),
              ),

              // 淡青色環境微光，呼應燈塔與 Near 的科技感。
              IgnorePointer(
                child: AnimatedBuilder(
                  animation: _ambientController,
                  builder: (context, child) {
                    final value = Curves.easeInOut.transform(
                      _ambientController.value,
                    );

                    return Opacity(
                      opacity: 0.10 + value * 0.10,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            center: const Alignment(0.75, -0.72),
                            radius: 0.78 + value * 0.10,
                            colors: const <Color>[
                              Color(0xB3D9FFFA),
                              Color(0x3356D8CF),
                              Colors.transparent,
                            ],
                            stops: const <double>[0, 0.34, 1],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 34, 24, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: _PageIndicator(
                              currentPage: _currentPage,
                              pageCount: _pages.length,
                            ),
                          ),
                          if (isFeature)
                            TextButton(
                              onPressed:
                                  _changingPage || _finishing
                                  ? null
                                  : _skipFeatureIntroduction,
                              style: TextButton.styleFrom(
                                foregroundColor: const Color(0xFFD9FFFA),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                              ),
                              child: const Text(
                                '跳過介紹',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),

                      const SizedBox(height: 38),

                      Expanded(
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: isFeature
                              ? _TutorialFeatureText(
                                  key: ValueKey<String>(page.id),
                                  page: page,
                                )
                              : _TutorialStoryText(
                                  key: ValueKey<String>(page.id),
                                  story: page,
                                ),
                        ),
                      ),

                      Align(
                        alignment: Alignment.bottomRight,
                        child: _NextButton(
                          label: _currentPage == _pages.length - 1
                              ? '進入 Near'
                              : '繼續',
                          isBusy: _changingPage || _finishing,
                          onPressed: _nextPage,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TutorialBackground extends StatefulWidget {
  final Uint8List imageBytes;
  final int pageIndex;
  final bool isActive;

  const _TutorialBackground({
    required this.imageBytes,
    required this.pageIndex,
    required this.isActive,
  });

  @override
  State<_TutorialBackground> createState() => _TutorialBackgroundState();
}

class _TutorialBackgroundState extends State<_TutorialBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    );

    if (widget.isActive) {
      _controller.forward(from: 0);
    }
  }

  @override
  void didUpdateWidget(covariant _TutorialBackground oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (!oldWidget.isActive && widget.isActive) {
      _controller.forward(from: 0);
    } else if (oldWidget.isActive && !widget.isActive) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final progress = Curves.easeOutSine.transform(_controller.value);

          // 各頁維持單向滑動，但交錯左右方向以增加層次。
          final direction = widget.pageIndex.isEven ? -1.0 : 1.0;
          final offsetX = direction * (8 + progress * 24);
          final offsetY = -progress * 8;

          return Transform.translate(
            offset: Offset(offsetX, offsetY),
            child: Transform.scale(
              scale: 1.105 + progress * 0.035,
              child: child,
            ),
          );
        },
        child: Image.memory(
          widget.imageBytes,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          filterQuality: FilterQuality.high,
          gaplessPlayback: true,
        ),
      ),
    );
  }
}

class _TutorialStoryText extends StatefulWidget {
  final BeginnerTutorialPageData story;

  const _TutorialStoryText({
    super.key,
    required this.story,
  });

  @override
  State<_TutorialStoryText> createState() => _TutorialStoryTextState();
}

class _TutorialStoryTextState extends State<_TutorialStoryText>
    with SingleTickerProviderStateMixin {
  static const Color _ivory = Color(0xFFFFF4DE);

  late final AnimationController _controller;
  late final List<String> _characters;

  @override
  void initState() {
    super.initState();

    _characters = widget.story.body.runes
        .map(String.fromCharCode)
        .toList(growable: false);

    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: math.max(1900, _characters.length * 52)),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    final titleSize = (screenWidth * 0.068).clamp(25.0, 33.0);
    final bodySize = (screenWidth * 0.040).clamp(15.5, 19.0);

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: screenWidth * 0.86),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final visibleCount = (_controller.value * _characters.length)
              .ceil()
              .clamp(0, _characters.length);

          final visibleBody = _characters.take(visibleCount).join();

          final entranceProgress = Curves.easeOutCubic.transform(
            math.min(1.0, _controller.value * 4.5),
          );

          return Transform.translate(
            offset: Offset(0, 13 * (1 - entranceProgress)),
            child: Opacity(
              opacity: entranceProgress,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ChapterLabel(chapter: widget.story.chapter),

                  const SizedBox(height: 17),

                  _OutlinedIvoryText(
                    text: widget.story.title,
                    fontSize: titleSize,
                    fontWeight: FontWeight.w700,
                    height: 1.24,
                    letterSpacing: 1.25,
                    strokeWidth: 2.6,
                  ),

                  const SizedBox(height: 17),

                  Container(
                    width: 46,
                    height: 1.2,
                    decoration: BoxDecoration(
                      color: _ivory.withOpacity(0.82),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const <BoxShadow>[
                        BoxShadow(color: Color(0x8062DCD2), blurRadius: 8),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  _OutlinedIvoryText(
                    text: visibleBody,
                    fontSize: bodySize,
                    fontWeight: FontWeight.w500,
                    height: 1.72,
                    letterSpacing: 0.75,
                    strokeWidth: 1.8,
                  ),

                  const SizedBox(height: 9),

                  if (!_controller.isCompleted)
                    _TypingCursor(controller: _controller),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _TutorialFeatureText extends StatefulWidget {
  final BeginnerTutorialPageData page;

  const _TutorialFeatureText({
    super.key,
    required this.page,
  });

  @override
  State<_TutorialFeatureText> createState() => _TutorialFeatureTextState();
}

class _TutorialFeatureTextState extends State<_TutorialFeatureText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 760),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final titleSize = (screenWidth * 0.066).clamp(24.0, 32.0);
    final bulletSize = (screenWidth * 0.037).clamp(14.0, 17.0);

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOutCubic.transform(_controller.value);

        return Transform.translate(
          offset: Offset(0, 16 * (1 - t)),
          child: Opacity(
            opacity: t,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: screenWidth * 0.88),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ChapterLabel(
                      chapter: widget.page.section.isEmpty
                          ? 'FEATURE'
                          : widget.page.section,
                    ),
                    const SizedBox(height: 17),
                    _OutlinedIvoryText(
                      text: widget.page.title,
                      fontSize: titleSize,
                      fontWeight: FontWeight.w800,
                      height: 1.24,
                      letterSpacing: 1.0,
                      strokeWidth: 2.6,
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: 46,
                      height: 1.2,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF4DE).withOpacity(0.82),
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const <BoxShadow>[
                          BoxShadow(color: Color(0x8062DCD2), blurRadius: 8),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    ...List<Widget>.generate(widget.page.bullets.length, (index) {
                      final bullet = widget.page.bullets[index];
                      final delayFactor =
                          ((_controller.value * 1.35) - index * 0.08)
                              .clamp(0.0, 1.0)
                              .toDouble();
                      final bulletT = Curves.easeOutCubic.transform(delayFactor);

                      return Transform.translate(
                        offset: Offset(0, 10 * (1 - bulletT)),
                        child: Opacity(
                          opacity: bulletT,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 11),
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xA6171D22),
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: const Color(
                                    0xFFD5FFFA,
                                  ).withOpacity(0.24),
                                ),
                                boxShadow: const <BoxShadow>[
                                  BoxShadow(
                                    color: Color(0x66000000),
                                    blurRadius: 12,
                                    offset: Offset(0, 5),
                                  ),
                                ],
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    margin: const EdgeInsets.only(top: 7),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFD5FFFA),
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: const <BoxShadow>[
                                        BoxShadow(
                                          color: Color(0x9959D8CF),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Text(
                                      bullet,
                                      style: TextStyle(
                                        color: const Color(0xFFFFF4DE),
                                        fontSize: bulletSize,
                                        height: 1.55,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.25,
                                        shadows: const <Shadow>[
                                          Shadow(
                                            color: Color(0xE6000000),
                                            blurRadius: 8,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ChapterLabel extends StatelessWidget {
  static const Color _lighthouseCyan = Color(0xFFD5FFFA);

  final String chapter;

  const _ChapterLabel({required this.chapter});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 27,
          height: 2,
          decoration: BoxDecoration(
            color: _lighthouseCyan,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const <BoxShadow>[
              BoxShadow(color: Color(0x9959D8CF), blurRadius: 10),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          chapter,
          style: const TextStyle(
            color: _lighthouseCyan,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.5,
            fontFamilyFallback: <String>[
              'PingFang TC',
              'Noto Sans TC',
              'Noto Sans CJK TC',
              'Heiti TC',
            ],
            shadows: <Shadow>[Shadow(color: Color(0xE6000000), blurRadius: 7)],
          ),
        ),
      ],
    );
  }
}

class _OutlinedIvoryText extends StatelessWidget {
  static const Color _ivory = Color(0xFFFFF4DE);

  final String text;
  final double fontSize;
  final FontWeight fontWeight;
  final double height;
  final double letterSpacing;
  final double strokeWidth;

  const _OutlinedIvoryText({
    required this.text,
    required this.fontSize,
    required this.fontWeight,
    required this.height,
    required this.letterSpacing,
    required this.strokeWidth,
  });

  TextStyle _baseStyle() {
    return TextStyle(
      fontSize: fontSize,
      height: height,
      fontWeight: fontWeight,
      letterSpacing: letterSpacing,
      fontFamilyFallback: const <String>[
        'PingFang TC',
        'Noto Sans TC',
        'Noto Sans CJK TC',
        'Heiti TC',
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Text(
          text,
          style: _baseStyle().copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = strokeWidth
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0xE8000000),
          ),
        ),
        Text(
          text,
          style: _baseStyle().copyWith(
            color: _ivory,
            shadows: const <Shadow>[
              Shadow(
                color: Color(0xE6000000),
                blurRadius: 10,
                offset: Offset(0, 3),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TypingCursor extends StatelessWidget {
  final AnimationController controller;

  const _TypingCursor({required this.controller});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final visible = (controller.value * 22).floor().isEven;

        return Opacity(
          opacity: visible ? 1 : 0.20,
          child: Container(
            width: 18,
            height: 2,
            decoration: BoxDecoration(
              color: const Color(0xFFD5FFFA),
              borderRadius: BorderRadius.circular(999),
              boxShadow: const <BoxShadow>[
                BoxShadow(color: Color(0x9958D8CF), blurRadius: 8),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PageIndicator extends StatelessWidget {
  final int currentPage;
  final int pageCount;

  const _PageIndicator({
    required this.currentPage,
    required this.pageCount,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List<Widget>.generate(pageCount, (index) {
        final selected = index == currentPage;

        return AnimatedContainer(
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
          width: selected ? 34 : 8,
          height: 8,
          margin: const EdgeInsets.only(right: 8),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFD9FFFA)
                : const Color(0x80FFF4DE),
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? const <BoxShadow>[
                    BoxShadow(color: Color(0x995DDED3), blurRadius: 12),
                  ]
                : null,
          ),
        );
      }),
    );
  }
}

class _NextButton extends StatelessWidget {
  final String label;
  final bool isBusy;
  final VoidCallback onPressed;

  const _NextButton({
    required this.label,
    required this.isBusy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: isBusy ? 0.97 : 1,
      duration: const Duration(milliseconds: 180),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x665DE0D4),
              blurRadius: 22,
              spreadRadius: 1,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: FilledButton(
          onPressed: isBusy ? null : onPressed,
          style: FilledButton.styleFrom(
            minimumSize: const Size(136, 54),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 15),
            backgroundColor: const Color(0xFFD9FFFA),
            foregroundColor: const Color(0xFF091417),
            disabledBackgroundColor: const Color(0x8098BDB9),
            shape: const StadiumBorder(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  fontFamilyFallback: <String>[
                    'PingFang TC',
                    'Noto Sans TC',
                    'Noto Sans CJK TC',
                    'Heiti TC',
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward_rounded, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
