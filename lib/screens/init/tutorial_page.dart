// lib/screens/init/tutorial_page.dart

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

class TutorialPage extends StatefulWidget {
  final List<Uint8List> imageBytes;
  final VoidCallback onFinished;

  const TutorialPage({
    super.key,
    required this.imageBytes,
    required this.onFinished,
  }) : assert(imageBytes.length == 3);

  @override
  State<TutorialPage> createState() => _TutorialPageState();
}

class _TutorialPageState extends State<TutorialPage>
    with TickerProviderStateMixin {
  static const List<_TutorialStory> _stories = <_TutorialStory>[
    _TutorialStory(
      chapter: 'CHAPTER 01',
      title: '星塵風暴降臨',
      body:
          '極寒的星塵風暴席捲大地，曾經照亮世界的高科技文明，也在漫長的寒夜裡逐漸崩毀。\n\n'
          '城市失去光芒，通訊沉入寂靜，倖存的人們只能在廢墟之間尋找微弱的希望。',
    ),
    _TutorialStory(
      chapter: 'CHAPTER 02',
      title: '燈塔重新亮起',
      body:
          '舊世系統中的人工智能，將力量分裂成一隻又一隻光精靈，牠們穿越風暴，引領四散的倖存者重新相聚。\n\n'
          '一座座站點燈塔因此被點亮，成為旅人交換消息、分享故事與暫時休息的避難所。',
    ),
    _TutorialStory(
      chapter: 'CHAPTER 03',
      title: '與陌生人建立連結',
      body:
          '每一座站點，都等待旅人一同經營。你留下的訊息、參與的活動與微小善意，都會成為燈塔持續發光的力量。\n\n'
          '也許下一次珍貴的相遇，就從你在 Near 留下的一句話開始。',
    ),
  ];

  late final PageController _pageController;
  late final AnimationController _ambientController;

  int _currentPage = 0;
  bool _changingPage = false;
  bool _finishing = false;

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

    if (_currentPage == _stories.length - 1) {
      setState(() {
        _finishing = true;
      });

      await Future<void>.delayed(const Duration(milliseconds: 460));

      if (mounted) {
        widget.onFinished();
      }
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

  @override
  void dispose() {
    _pageController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                itemCount: _stories.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                itemBuilder: (context, index) {
                  return _TutorialBackground(
                    imageBytes: widget.imageBytes[index],
                    pageIndex: index,
                    isActive: index == _currentPage,
                  );
                },
              ),

              // 上方保留圖片細節，下方加深以襯托操作按鈕。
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
                      _PageIndicator(
                        currentPage: _currentPage,
                        pageCount: _stories.length,
                      ),

                      const SizedBox(height: 38),

                      Expanded(
                        child: Align(
                          alignment: Alignment.topLeft,
                          child: _TutorialStoryText(
                            key: ValueKey<int>(_currentPage),
                            story: _stories[_currentPage],
                          ),
                        ),
                      ),

                      Align(
                        alignment: Alignment.bottomRight,
                        child: _NextButton(
                          label: _currentPage == _stories.length - 1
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
  final _TutorialStory story;

  const _TutorialStoryText({super.key, required this.story});

  @override
  State<_TutorialStoryText> createState() => _TutorialStoryTextState();
}

class _TutorialStoryTextState extends State<_TutorialStoryText>
    with SingleTickerProviderStateMixin {
  static const Color _ivory = Color(0xFFFFF4DE);
  static const Color _lighthouseCyan = Color(0xFFD5FFFA);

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

  const _PageIndicator({required this.currentPage, required this.pageCount});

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
            color: selected ? const Color(0xFFD9FFFA) : const Color(0x80FFF4DE),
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

class _TutorialStory {
  final String chapter;
  final String title;
  final String body;

  const _TutorialStory({
    required this.chapter,
    required this.title,
    required this.body,
  });
}
