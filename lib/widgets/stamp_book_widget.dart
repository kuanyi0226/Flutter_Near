// lib/widgets/stamp_book_widget.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../materials/app_data.dart';

/// 使用者紀念章冊。
///
/// Firestore 路徑：
/// users/{uid}/history/stamp_history
///
/// 文件格式：
/// {
///   "stamps": [
///     {
///       "id": "...",
///       "stationId": "...",
///       "stationNameZh": "...",
///       "imagePath": "stamps/decided/....png",
///       "stampedDate": "20260719",
///       "collectedAt": Timestamp
///     }
///   ],
///   "updatedAt": Timestamp
/// }
///
/// 每頁固定顯示兩枚印章，最多收藏 100 枚，也就是最多 50 頁。
/// 紀念章圖片專用快取。
///
/// 圖片下載後會保留 15 天。15 天內再次開啟紀念章冊時，會優先使用
/// 本機快取，不會重新下載相同圖片。
class StampImageCacheManager {
  StampImageCacheManager._();

  static final CacheManager instance = CacheManager(
    Config(
      'near_stamp_image_cache_v1',
      stalePeriod: const Duration(days: 15),
      maxNrOfCacheObjects: 150,
      repo: JsonCacheInfoRepository(databaseName: 'near_stamp_image_cache_v1'),
      fileService: HttpFileService(),
    ),
  );
}

Color _stampThemeColor(Map<String, dynamic> stamp) {
  final value = stamp['themeColor'];
  return value is num ? Color(value.toInt()) : const Color(0xFF8D2D24);
}

class StampBookWidget extends StatefulWidget {
  const StampBookWidget({super.key});

  static const int maxStamps = 100;
  static const int stampsPerPage = 4;

  @override
  State<StampBookWidget> createState() => _StampBookWidgetState();
}

class _StampBookWidgetState extends State<StampBookWidget> {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final Map<String, Future<String>> _downloadUrlCache = {};
  final Map<String, Future<void>> _imagePreloadFutures = {};
  final Map<String, String> _readyImageUrls = {};
  final Set<String> _failedImagePaths = {};

  List<Map<String, dynamic>> _stamps = [];
  bool _isLoading = true;
  bool _isDeleting = false;
  bool _isChangingPage = false;
  int _pageIndex = 0;
  int _turnDirection = 1;

  int get _pageCount {
    final count = (_stamps.length / StampBookWidget.stampsPerPage).ceil();
    return math.max(1, count);
  }

  @override
  void initState() {
    super.initState();
    _loadStampHistoryOnce();
  }

  DocumentReference<Map<String, dynamic>>? get _historyRef {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return null;

    return _db
        .collection('users')
        .doc(uid)
        .collection('history')
        .doc('stamp_history');
  }

  Future<void> _loadStampHistoryOnce() async {
    final ref = _historyRef;
    if (ref == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final snapshot = await ref.get();
      final raw = snapshot.data()?['stamps'] as List? ?? const [];

      final loaded = raw
          .whereType<Map>()
          .map((value) => Map<String, dynamic>.from(value))
          .take(StampBookWidget.maxStamps)
          .toList();

      loaded.sort((a, b) {
        final aTime = a['collectedAt'];
        final bTime = b['collectedAt'];

        if (aTime is Timestamp && bTime is Timestamp) {
          return aTime.compareTo(bTime);
        }
        return 0;
      });

      await _preparePageImages(0, loaded);
      if (!mounted) return;
      setState(() {
        _stamps = loaded;
        _isLoading = false;
      });
      _prefetchPage(1);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMessage('讀取紀念章冊失敗：$error', isError: true);
    }
  }

  Future<void> _confirmDelete(Map<String, dynamic> stamp) async {
    if (_isDeleting) return;

    final stationName =
        stamp['stationNameZh'] as String? ??
        stamp['stationId'] as String? ??
        '此站點';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFFF3E1B8),
          title: const Text(
            '移除紀念章',
            style: TextStyle(
              color: Color(0xFF3D2415),
              fontWeight: FontWeight.w900,
              fontFamily: 'serif',
            ),
          ),
          content: Text(
            '確定要從紀念章冊中移除「$stationName」的印章嗎？\n\n此操作無法復原。',
            style: const TextStyle(color: Color(0xFF4A3020), height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(
                '保留',
                style: TextStyle(color: Color(0xFF6B594B)),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF8D2D24),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('刪除'),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    await _deleteStamp(stamp);
  }

  Future<void> _deleteStamp(Map<String, dynamic> stamp) async {
    final ref = _historyRef;
    if (ref == null) return;

    final stampId = stamp['id'] as String?;
    if (stampId == null || stampId.isEmpty) {
      _showMessage('這枚紀念章缺少識別資料，無法刪除。', isError: true);
      return;
    }

    setState(() => _isDeleting = true);

    try {
      final updated = _stamps
          .where((item) => item['id'] != stampId)
          .map((item) => Map<String, dynamic>.from(item))
          .toList();

      await ref.set({
        'stamps': updated,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      final newPageCount = math.max(
        1,
        (updated.length / StampBookWidget.stampsPerPage).ceil(),
      );
      final nextPageIndex = _pageIndex.clamp(0, newPageCount - 1);
      await _preparePageImages(nextPageIndex, updated);
      if (!mounted) return;
      setState(() {
        _stamps = updated;
        _pageIndex = nextPageIndex;
      });
      _prefetchPage(_pageIndex + 1);

      _showMessage('已從紀念章冊中移除。');
    } catch (error) {
      _showMessage('刪除紀念章失敗：$error', isError: true);
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  Future<void> _changePage(int delta) async {
    final next = (_pageIndex + delta).clamp(0, _pageCount - 1);
    if (next == _pageIndex || _isChangingPage) return;

    _isChangingPage = true;
    final currentStamps = _stamps;
    try {
      await _preparePageImages(next, currentStamps);
      if (!mounted || !identical(currentStamps, _stamps)) return;
      setState(() {
        _turnDirection = delta > 0 ? 1 : -1;
        _pageIndex = next;
      });
      _prefetchPage(next + (delta > 0 ? 1 : -1));
    } finally {
      _isChangingPage = false;
    }
  }

  Future<String> _downloadUrl(String path) {
    return _downloadUrlCache.putIfAbsent(
      path,
      () => FirebaseStorage.instance.ref(path).getDownloadURL(),
    );
  }

  Future<void> _preloadImage(String path) {
    return _imagePreloadFutures.putIfAbsent(path, () async {
      try {
        final url = await _downloadUrl(path);
        if (!mounted) return;
        var failed = false;
        await precacheImage(
          CachedNetworkImageProvider(
            url,
            cacheManager: StampImageCacheManager.instance,
          ),
          context,
          onError: (error, stackTrace) => failed = true,
        );
        if (failed) {
          _failedImagePaths.add(path);
        } else {
          _readyImageUrls[path] = url;
        }
      } catch (_) {
        _failedImagePaths.add(path);
      }
    });
  }

  Future<void> _preparePageImages(
    int pageIndex,
    List<Map<String, dynamic>> stamps,
  ) async {
    final start = pageIndex * StampBookWidget.stampsPerPage;
    final end = math.min(start + StampBookWidget.stampsPerPage, stamps.length);
    if (start >= end) return;
    await Future.wait([
      for (var index = start; index < end; index++)
        if (stamps[index]['imagePath'] case final String path
            when path.isNotEmpty)
          _preloadImage(path),
    ]);
  }

  void _prefetchPage(int pageIndex) {
    if (pageIndex < 0 || pageIndex >= _pageCount) return;
    unawaited(_preparePageImages(pageIndex, _stamps));
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError
              ? const Color(0xFF8D2D24)
              : const Color(0xFF5A3D24),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF14100D),
      appBar: AppBar(
        backgroundColor: const Color(0xFF14100D),
        foregroundColor: const Color(0xFFF4E6C8),
        elevation: 0,
        centerTitle: true,
        title: const Text(
          '紀念章冊',
          style: TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.w900,
            letterSpacing: 3,
          ),
        ),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_stamps.length}/${StampBookWidget.maxStamps}',
                style: const TextStyle(
                  color: Color(0xFFD7B56D),
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(
                child: Text(
                  '正在準備紀念章冊…',
                  style: TextStyle(color: Color(0xFFD7B56D)),
                ),
              )
            : Column(
                children: [
                  const SizedBox(height: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _buildBook(),
                    ),
                  ),
                  _buildNavigation(),
                ],
              ),
      ),
    );
  }

  Widget _buildBook() {
    return GestureDetector(
      onHorizontalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        if (velocity < -180) {
          _changePage(1);
        } else if (velocity > 180) {
          _changePage(-1);
        }
      },
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF4A2E20),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFF7B5A3B), width: 3),
          boxShadow: const [
            BoxShadow(
              color: Colors.black87,
              blurRadius: 22,
              offset: Offset(0, 12),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 420),
          reverseDuration: const Duration(milliseconds: 360),
          switchInCurve: Curves.easeOutQuart,
          switchOutCurve: Curves.easeInQuart,
          layoutBuilder: (currentChild, previousChildren) {
            return Stack(
              fit: StackFit.expand,
              children: [
                ...previousChildren,
                if (currentChild != null) currentChild,
              ],
            );
          },
          transitionBuilder: (child, animation) {
            final isIncoming = child.key == ValueKey<int>(_pageIndex);

            final horizontalOffset = _turnDirection > 0 ? 0.16 : -0.16;
            final beginOffset = isIncoming
                ? Offset(horizontalOffset, 0)
                : Offset(-horizontalOffset * 0.55, 0);

            final slide = Tween<Offset>(begin: beginOffset, end: Offset.zero)
                .animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutQuart,
                  ),
                );

            final fade = CurvedAnimation(
              parent: animation,
              curve: const Interval(0.12, 1, curve: Curves.easeOut),
            );

            final scale = Tween<double>(begin: 0.985, end: 1).animate(
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
            );

            return FadeTransition(
              opacity: fade,
              child: SlideTransition(
                position: slide,
                child: ScaleTransition(scale: scale, child: child),
              ),
            );
          },
          child: _OpenParchmentPage(
            key: ValueKey<int>(_pageIndex),
            pageIndex: _pageIndex,
            stamps: _stamps,
            readyImageUrls: _readyImageUrls,
            failedImagePaths: _failedImagePaths,
            onLongPressStamp: _confirmDelete,
          ),
        ),
      ),
    );
  }

  Widget _buildNavigation() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
      child: Row(
        children: [
          IconButton.filledTonal(
            onPressed: _pageIndex > 0 ? () => _changePage(-1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Text(
              '第 ${_pageIndex + 1} / $_pageCount 頁',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFFD7B56D),
                fontFamily: 'serif',
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
          ),
          IconButton.filledTonal(
            onPressed: _pageIndex < _pageCount - 1
                ? () => _changePage(1)
                : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _OpenParchmentPage extends StatelessWidget {
  final int pageIndex;
  final List<Map<String, dynamic>> stamps;
  final Map<String, String> readyImageUrls;
  final Set<String> failedImagePaths;
  final ValueChanged<Map<String, dynamic>> onLongPressStamp;

  const _OpenParchmentPage({
    super.key,
    required this.pageIndex,
    required this.stamps,
    required this.readyImageUrls,
    required this.failedImagePaths,
    required this.onLongPressStamp,
  });

  @override
  Widget build(BuildContext context) {
    final start = pageIndex * StampBookWidget.stampsPerPage;

    final pageStamps = List<Map<String, dynamic>?>.generate(
      StampBookWidget.stampsPerPage,
      (offset) {
        final index = start + offset;
        return index < stamps.length ? stamps[index] : null;
      },
    );

    return CustomPaint(
      painter: _ParchmentPainter(),
      child: Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const horizontalGap = 18.0;
                  const verticalGap = 26.0;

                  final cellWidth = (constraints.maxWidth - horizontalGap) / 2;
                  final cellHeight = (constraints.maxHeight - verticalGap) / 2;

                  return Stack(
                    children: [
                      for (
                        var index = 0;
                        index < StampBookWidget.stampsPerPage;
                        index++
                      )
                        Positioned(
                          left: index.isEven ? 0 : cellWidth + horizontalGap,
                          top: index < 2 ? 0 : cellHeight + verticalGap,
                          width: cellWidth,
                          height: cellHeight,
                          child: _StampSlot(
                            stamp: pageStamps[index],
                            readyImageUrls: readyImageUrls,
                            failedImagePaths: failedImagePaths,
                            onLongPress: onLongPressStamp,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${pageIndex + 1}',
              style: const TextStyle(
                color: Color(0xFF6A4A2D),
                fontFamily: 'serif',
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StampSlot extends StatelessWidget {
  final Map<String, dynamic>? stamp;
  final Map<String, String> readyImageUrls;
  final Set<String> failedImagePaths;
  final ValueChanged<Map<String, dynamic>> onLongPress;

  const _StampSlot({
    required this.stamp,
    required this.readyImageUrls,
    required this.failedImagePaths,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final current = stamp;

    if (current == null) {
      return const SizedBox.shrink();
    }

    final imagePath = current['imagePath'] as String? ?? '';
    final stationName =
        current['stationNameZh'] as String? ??
        current['stationId'] as String? ??
        '未知站點';
    final date = current['stampedDate'] as String? ?? '';
    final textColor = _stampThemeColor(current);
    final imageUrl = readyImageUrls[imagePath];

    return GestureDetector(
      onTap: () => _showLargePreview(context, current, imageUrl),
      onLongPress: () => onLongPress(current),
      child: Transform.rotate(
        angle: ((stationName.hashCode % 7) - 3) * 0.006,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                fit: FlexFit.loose,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxHeight: 145,
                    maxWidth: 145,
                  ),
                  child: imagePath.isEmpty
                      ? const Icon(
                          Icons.approval_rounded,
                          color: Color(0xFF9E3328),
                          size: 64,
                        )
                      : imageUrl == null
                      ? Icon(
                          failedImagePaths.contains(imagePath)
                              ? Icons.broken_image_rounded
                              : Icons.approval_rounded,
                          color: const Color(0xFF9E3328),
                          size: failedImagePaths.contains(imagePath) ? 52 : 64,
                        )
                      : CachedNetworkImage(
                          imageUrl: imageUrl,
                          cacheManager: StampImageCacheManager.instance,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                          fadeInDuration: Duration.zero,
                          placeholder: (_, __) => const SizedBox.shrink(),
                          errorWidget: (_, __, ___) => const Icon(
                            Icons.broken_image_rounded,
                            color: Color(0xFF9E3328),
                            size: 52,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                stationName,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor,
                  fontFamily: 'serif',
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  letterSpacing: 0.8,
                ),
              ),
              if (date.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  date,
                  style: TextStyle(
                    color: textColor,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    letterSpacing: 1.4,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _showLargePreview(
    BuildContext context,
    Map<String, dynamic> stamp,
    String? imageUrl,
  ) {
    final imagePath = stamp['imagePath'] as String? ?? '';
    final stationName =
        stamp['stationNameZh'] as String? ??
        stamp['stationId'] as String? ??
        '未知站點';
    final date = stamp['stampedDate'] as String? ?? '';
    final textColor = _stampThemeColor(stamp);

    return showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: const Color(0xFFF0D79B),
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 40,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF6E492A), width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: 340,
                    maxHeight: 420,
                  ),
                  child: imagePath.isEmpty
                      ? const Icon(
                          Icons.approval_rounded,
                          color: Color(0xFF9E3328),
                          size: 180,
                        )
                      : imageUrl == null
                      ? const SizedBox(
                          height: 260,
                          child: Center(
                            child: Icon(
                              Icons.broken_image_rounded,
                              color: Color(0xFF9E3328),
                              size: 100,
                            ),
                          ),
                        )
                      : CachedNetworkImage(
                          imageUrl: imageUrl,
                          cacheManager: StampImageCacheManager.instance,
                          fit: BoxFit.contain,
                          filterQuality: FilterQuality.high,
                          fadeInDuration: Duration.zero,
                          placeholder: (_, __) => const SizedBox.shrink(),
                          errorWidget: (_, __, ___) => const SizedBox(
                            height: 260,
                            child: Center(
                              child: Icon(
                                Icons.broken_image_rounded,
                                color: Color(0xFF9E3328),
                                size: 100,
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 14),
                Text(
                  stationName,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: textColor,
                    fontFamily: 'serif',
                    fontWeight: FontWeight.w900,
                    fontSize: 22,
                    letterSpacing: 1.4,
                  ),
                ),
                if (date.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    date,
                    style: TextStyle(
                      color: textColor,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                      letterSpacing: 2.2,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ParchmentPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final basePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFE8D09A), Color(0xFFF4E2B6), Color(0xFFE3C78B)],
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(rect);

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(10)),
      basePaint,
    );

    final edgePaint = Paint()
      ..color = const Color(0xFF6E492A).withOpacity(0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(1.5), const Radius.circular(10)),
      edgePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
