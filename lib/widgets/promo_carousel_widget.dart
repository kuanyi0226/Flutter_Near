import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:url_launcher/url_launcher.dart';
import '../classes/announcement.dart';
import 'dart:ui';

/// 宣傳輪播圖片專用快取。
///
/// 公告圖片下載後會保留 15 天。輪播的模糊背景與主圖共用相同 URL
/// 與同一個 CacheManager，因此同一張圖片不會重複下載。
class PromoImageCacheManager {
  PromoImageCacheManager._();

  static final CacheManager instance = CacheManager(
    Config(
      'near_promo_image_cache_v1',
      stalePeriod: const Duration(days: 15),
      maxNrOfCacheObjects: 30,
      repo: JsonCacheInfoRepository(databaseName: 'near_promo_image_cache_v1'),
      fileService: HttpFileService(),
    ),
  );
}

class PromoCarouselWidget extends StatefulWidget {
  const PromoCarouselWidget({super.key});

  @override
  State<PromoCarouselWidget> createState() => _PromoCarouselWidgetState();
}

class _PromoCarouselWidgetState extends State<PromoCarouselWidget> {
  //
  final PageController _pageController = PageController(
    initialPage: 25200,
    viewportFraction: 0.8,
  );
  Timer? _carouselTimer;
  int _currentPage = 25200;
  int _carouselItemCount = 0;
  bool _isPageAnimating = false;
  bool? _lastTickerModeEnabled;
  bool _isCarouselVisible = true;
  int _visibilityGeneration = 0;

  late final Stream<QuerySnapshot> _announcementsStream;

  @override
  void initState() {
    super.initState();

    _announcementsStream = FirebaseFirestore.instance
        .collection('announcements')
        .orderBy('timestamp', descending: true)
        .limit(10)
        .snapshots();
  }

  @override
  void dispose() {
    _carouselTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  // Auto Timer
  //
  // 使用「單次 Timer」而不是 Timer.periodic。
  // 每次翻頁完全結束後，才重新等待下一個 5 秒，
  // 因此頁面被其他 Route 覆蓋時不會累積待執行的翻頁。
  void _setupCarouselTimer(int itemCount) {
    _carouselItemCount = itemCount;
    _scheduleNextCarouselPage();
  }

  void _scheduleNextCarouselPage({
    Duration delay = const Duration(seconds: 5),
  }) {
    _carouselTimer?.cancel();
    _carouselTimer = null;

    if (!mounted || !_isCarouselVisible || _carouselItemCount <= 1) {
      return;
    }

    _carouselTimer = Timer(delay, _advanceCarouselOnce);
  }

  Future<void> _advanceCarouselOnce() async {
    _carouselTimer = null;

    if (!mounted ||
        !_isCarouselVisible ||
        !_pageController.hasClients ||
        _isPageAnimating) {
      return;
    }

    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }

    _isPageAnimating = true;
    final nextPage = _currentPage + 1;
    final generation = _visibilityGeneration;

    try {
      await _pageController.animateToPage(
        nextPage,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );

      if (mounted &&
          _isCarouselVisible &&
          generation == _visibilityGeneration) {
        _currentPage = nextPage;
      }
    } catch (_) {
      // 路由切換時動畫可能被中斷，直接忽略並等待回到首頁後重排。
    } finally {
      _isPageAnimating = false;

      if (mounted &&
          _isCarouselVisible &&
          generation == _visibilityGeneration) {
        _scheduleNextCarouselPage();
      }
    }
  }

  void _handleTickerModeChanged(bool enabled) {
    if (!mounted) return;

    _visibilityGeneration += 1;
    _isCarouselVisible = enabled;
    _carouselTimer?.cancel();
    _carouselTimer = null;
    _isPageAnimating = false;

    if (!enabled) {
      if (_pageController.hasClients) {
        final current = (_pageController.page ?? _currentPage.toDouble())
            .round();

        _pageController.jumpToPage(current);
        _currentPage = current;
      }
      return;
    }

    // 回到首頁時先固定在離開前保存的頁面。
    // 不讓被 TickerMode 暫停的舊動畫繼續補播。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isCarouselVisible) return;

      if (_pageController.hasClients) {
        _pageController.jumpToPage(_currentPage);
      }

      // 完整等待 5 秒後才允許下一次自動翻頁。
      _scheduleNextCarouselPage();
    });
  }

  void _restartCarouselTimer() {
    _scheduleNextCarouselPage();
  }

  // Click URL
  Future<void> _launchUrl(String urlString) async {
    if (urlString.isEmpty) return;
    final Uri url = Uri.parse(urlString);
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      debugPrint('Can not launch URL: $urlString');
    }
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

    return StreamBuilder<QuerySnapshot>(
      // Read the latest 10 announcements, ordered by timestamp
      stream: _announcementsStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 250, //keep same as below
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (snapshot.hasError ||
            !snapshot.hasData ||
            snapshot.data!.docs.isEmpty) {
          return const SizedBox.shrink();
        }

        final docs = snapshot.data!.docs;
        final announcements = docs.map((doc) {
          return Announcement.fromJson(
            doc.data() as Map<String, dynamic>,
            doc.id,
          );
        }).toList();

        // 公告數量改變時更新輪播；沒有計時器且頁面可見時補排下一次。
        if (_carouselItemCount != announcements.length ||
            (_carouselTimer == null &&
                !_isPageAnimating &&
                _isCarouselVisible)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _setupCarouselTimer(announcements.length);
          });
        }

        return SizedBox(
          height: 250, //
          child: Stack(
            children: [
              PageView.builder(
                controller: _pageController,
                onPageChanged: (index) {
                  _currentPage = index;

                  if (_isCarouselVisible && !_isPageAnimating) {
                    _scheduleNextCarouselPage();
                  }
                },
                itemBuilder: (context, index) {
                  final actualIndex = index % announcements.length;
                  final ad = announcements[actualIndex];

                  return AnimatedBuilder(
                    animation: _pageController,
                    builder: (context, child) {
                      double pageOffset = 0;
                      if (_pageController.position.haveDimensions) {
                        pageOffset = _pageController.page! - index;
                      } else {
                        pageOffset = (_currentPage.toDouble() - index)
                            .toDouble();
                      }

                      // Calculate opacity and scale based on how far the page is from the center
                      double opacity = (1 - (pageOffset.abs() * 0.5)).clamp(
                        0.4,
                        1.0,
                      );
                      double scale = (1 - (pageOffset.abs() * 0.1)).clamp(
                        0.9,
                        1.0,
                      );

                      return Opacity(
                        opacity: opacity,
                        child: Transform.scale(scale: scale, child: child),
                      );
                    },
                    child: GestureDetector(
                      onTap: () => _launchUrl(ad.clickUrl),
                      child: Container(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black87, // background color
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(
                              color: Colors.black26,
                              blurRadius: 4,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // 🌟 第一層：底層毛玻璃模糊背景
                              if (ad.imageUrl.isNotEmpty)
                                Positioned.fill(
                                  child: ImageFiltered(
                                    imageFilter: ImageFilter.blur(
                                      sigmaX: 15.0,
                                      sigmaY: 15.0,
                                    ),
                                    child: CachedNetworkImage(
                                      imageUrl: ad.imageUrl,
                                      cacheManager:
                                          PromoImageCacheManager.instance,
                                      fit: BoxFit.cover,
                                      fadeInDuration: Duration.zero,
                                      fadeOutDuration: Duration.zero,
                                      useOldImageOnUrlChange: true,
                                      placeholder: (_, __) => const ColoredBox(
                                        color: Colors.black87,
                                      ),
                                      errorWidget: (_, __, ___) => Image.asset(
                                        'assets/img/lighthouse.jpg',
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                ),
                              if (ad.imageUrl.isNotEmpty)
                                Positioned.fill(
                                  child: Container(
                                    color: Colors.black.withValues(alpha: 0.4),
                                  ),
                                ),

                              // 🌟 第二層：原本完整顯示的主圖
                              ad.imageUrl.isNotEmpty
                                  ? CachedNetworkImage(
                                      imageUrl: ad.imageUrl,
                                      cacheManager:
                                          PromoImageCacheManager.instance,
                                      fit: BoxFit.contain,
                                      fadeInDuration: Duration.zero,
                                      fadeOutDuration: Duration.zero,
                                      useOldImageOnUrlChange: true,
                                      placeholder: (_, __) => const ColoredBox(
                                        color: Colors.black87,
                                      ),
                                      errorWidget: (_, __, ___) => Image.asset(
                                        'assets/img/lighthouse.jpg',
                                        fit: BoxFit.cover,
                                      ),
                                    )
                                  : Image.asset(
                                      'assets/img/lighthouse.jpg',
                                      fit: BoxFit.cover,
                                    ),

                              // 🌟 第三層：文字介紹 (保持原樣)
                              if (ad.description.isNotEmpty)
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 12,
                                    ),
                                    color: Colors.black.withValues(alpha: 0.6),
                                    child: Text(
                                      ad.description,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),

              // left arrow
              if (announcements.length > 1)
                Positioned(
                  left: 10,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: CircleAvatar(
                      backgroundColor: Colors.black.withValues(alpha: 0.4),
                      radius: 18,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.arrow_back_ios_new,
                          color: Colors.white,
                          size: 16,
                        ),
                        onPressed: () {
                          if (_pageController.hasClients) {
                            _pageController.previousPage(
                              duration: const Duration(milliseconds: 400),
                              curve: Curves.easeInOut,
                            );
                            _restartCarouselTimer();
                          }
                        },
                      ),
                    ),
                  ),
                ),

              // right arrow
              if (announcements.length > 1)
                Positioned(
                  right: 10,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: CircleAvatar(
                      backgroundColor: Colors.black.withValues(alpha: 0.4),
                      radius: 18,
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.arrow_forward_ios,
                          color: Colors.white,
                          size: 16,
                        ),
                        onPressed: () {
                          if (_pageController.hasClients) {
                            _pageController.nextPage(
                              duration: const Duration(milliseconds: 400),
                              curve: Curves.easeInOut,
                            );
                            _restartCarouselTimer();
                          }
                        },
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
