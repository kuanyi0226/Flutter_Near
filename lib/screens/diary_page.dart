import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../services/diary_service.dart';
import '../widgets/report_dialog.dart';

const _diaryBackground = Color(0xFF151719);
const _diaryCard = Color(0xFF25282D);
const _diaryLine = Color(0xFF62666B);
const diaryMonthPageSize = 6;
final diaryFirstAvailableMonth = DateTime(2026, 8);

DateTime _month(DateTime value) {
  final local = diaryTaipeiDate(value);
  return DateTime(local.year, local.month);
}

DateTime _addMonth(DateTime value, int change) =>
    DateTime(value.year, value.month + change);

String _monthKey(DateTime value) =>
    '${value.year}_${value.month.toString().padLeft(2, '0')}';

/// 邊界月份包含在本次六個月內；快取月份不會再次向 Firestore 讀取。
List<DateTime> diaryMonthPage(
  DateTime boundary, {
  required bool newer,
  required DateTime latest,
}) {
  final result = <DateTime>[];
  for (var i = 0; i < diaryMonthPageSize; i++) {
    final month = _addMonth(boundary, newer ? i : -i);
    if (month.isBefore(diaryFirstAvailableMonth) || month.isAfter(latest)) {
      break;
    }
    result.add(month);
  }
  return result;
}

/// 跨過批次邊界後，把相鄰且已快取的月份一併接回目前列表。
DateTime diaryConnectedMonth(
  DateTime edge, {
  required bool newer,
  required Set<String> cachedMonths,
  required DateTime latest,
}) {
  var next = _addMonth(edge, newer ? 1 : -1);
  while (!next.isBefore(diaryFirstAvailableMonth) &&
      !next.isAfter(latest) &&
      cachedMonths.contains(_monthKey(next))) {
    edge = next;
    next = _addMonth(edge, newer ? 1 : -1);
  }
  return edge;
}

String _monthLabel(DateTime value) => '${value.year} 年 ${value.month} 月';

String _viewMonthLabel(DateTime value) => '查看${value.year}年${value.month}月';

String diaryDateLabel(DateTime value) {
  const weekdays = ['Mon.', 'Tue.', 'Wed.', 'Thu.', 'Fri.', 'Sat.', 'Sun.'];
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final date = diaryTaipeiDate(value);
  return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}

class DiaryPage extends StatefulWidget {
  final String? userId;
  final String? userName;
  const DiaryPage({super.key, this.userId, this.userName});

  @override
  State<DiaryPage> createState() => _DiaryPageState();
}

class _FittedStationName extends StatelessWidget {
  final String name;
  final TextStyle style;

  const _FittedStationName({required this.name, required this.style});

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(name, style: style, maxLines: 1, softWrap: false),
  );
}

class _DiaryPageState extends State<DiaryPage> {
  final _position = ItemScrollController();
  final _visiblePositions = ItemPositionsListener.create();
  final _months = <String, List<DiaryEntry>>{};
  final _pendingMonths = <String, Future<void>>{};
  final _deleting = <String>{};
  List<DiaryEntry>? _cachedEntries;
  List<List<DiaryEntry>>? _cachedListRows;
  List<List<DiaryEntry>>? _cachedGridRows;
  DateTime? _cachedFirstMonth;
  DateTime? _cachedLastMonth;
  int _dataVersion = 0;
  int _cachedVersion = -1;
  int _initialListIndex = 1;
  late final String? _uid;
  late DateTime _firstMonth;
  late DateTime _lastMonth;
  late DateTime _shownMonth;
  bool _grid = false;
  bool _ready = false;
  bool _loadingOlder = false;
  bool _loadingNewer = false;
  bool _selectingMonth = false;
  bool _restoring = false;
  bool _initialFailed = false;
  bool _errorNewer = false;
  String? _error;
  ScrollDirection _scrollDirection = ScrollDirection.idle;
  double _emptyDragDistance = 0;

  bool get _isOwner => _uid == FirebaseAuth.instance.currentUser?.uid;

  @override
  void initState() {
    super.initState();
    _uid = widget.userId ?? FirebaseAuth.instance.currentUser?.uid;
    _firstMonth = _month(DateTime.now());
    _lastMonth = diaryMonthPage(
      _firstMonth,
      newer: false,
      latest: _firstMonth,
    ).last;
    _shownMonth = _firstMonth;
    _visiblePositions.itemPositions.addListener(_onVisibleChanged);
    _initialize();
  }

  @override
  void dispose() {
    _visiblePositions.itemPositions.removeListener(_onVisibleChanged);
    super.dispose();
  }

  Future<void> _initialize() async {
    if (_uid == null) return;
    if (_ready) {
      setState(() {
        _ready = false;
        _error = null;
      });
    }
    try {
      // 先讀取本月讓頁面可立即閱讀，其餘月份再於背景補入快取。
      final months = diaryMonthPage(
        _firstMonth,
        newer: false,
        latest: _month(DateTime.now()),
      );
      await _loadMonth(months.first);
      if (!mounted) return;
      setState(() {
        _initialFailed = false;
        _ready = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_warmVisiblePhotos(_months[_monthKey(months.first)]));
      });
      unawaited(_loadInitialMonthsInBackground(months.skip(1)));
    } catch (_) {
      if (mounted) {
        setState(() {
          _initialFailed = true;
          _errorNewer = false;
          _error = '暫時無法載入日記，請稍後再試。';
          _ready = true;
        });
      }
    }
  }

  Future<void> _loadInitialMonthsInBackground(Iterable<DateTime> months) async {
    await Future.wait(
      months.map((month) async {
        try {
          await _loadMonth(month);
          if (mounted) setState(() {});
        } catch (_) {
          // 單一舊月份載入失敗不應阻擋已可閱讀的日記。
        }
      }),
    );
  }

  Future<void> _loadMonth(DateTime month) async {
    final key = _monthKey(month);
    if (_months.containsKey(key) || _uid == null) return;
    if (_pendingMonths.containsKey(key)) return _pendingMonths[key]!;
    final task = () async {
      final entries = await DiaryService.loadMonth(_uid, key);
      if (mounted) {
        _months[key] = entries;
        _dataVersion++;
      }
    }();
    _pendingMonths[key] = task;
    try {
      await task;
    } finally {
      _pendingMonths.remove(key);
    }
  }

  List<DiaryEntry> get _entries {
    if (_cachedEntries != null &&
        _cachedVersion == _dataVersion &&
        _cachedFirstMonth == _firstMonth &&
        _cachedLastMonth == _lastMonth) {
      return _cachedEntries!;
    }
    final result = <DiaryEntry>[];
    for (
      var month = _firstMonth;
      !month.isBefore(_lastMonth);
      month = _addMonth(month, -1)
    ) {
      final key = _monthKey(month);
      result.addAll(_months[key] ?? const []);
    }
    result.sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    _cachedEntries = result;
    _cachedFirstMonth = _firstMonth;
    _cachedLastMonth = _lastMonth;
    _cachedVersion = _dataVersion;
    _cachedListRows = null;
    _cachedGridRows = null;
    return result;
  }

  List<List<DiaryEntry>> _rows(List<DiaryEntry> entries) {
    final cachedRows = _grid ? _cachedGridRows : _cachedListRows;
    if (identical(entries, _cachedEntries) && cachedRows != null) {
      return cachedRows;
    }
    if (_grid) {
      final rows = [
        for (var i = 0; i < entries.length; i += 4)
          entries.sublist(i, math.min(i + 4, entries.length)),
      ];
      if (identical(entries, _cachedEntries)) _cachedGridRows = rows;
      return rows;
    }
    final grouped = <String, List<DiaryEntry>>{};
    for (final entry in entries) {
      grouped.putIfAbsent(diaryDayKey(entry.capturedAt), () => []).add(entry);
    }
    final rows = grouped.values.toList();
    if (identical(entries, _cachedEntries)) _cachedListRows = rows;
    return rows;
  }

  Future<void> _warmVisiblePhotos([List<DiaryEntry>? selectedEntries]) async {
    final entries = selectedEntries ?? _entries;
    if (entries.isEmpty) return;
    final screen = MediaQuery.sizeOf(context);
    final cardHeight = (screen.width - 110) * 9 / 16 + 105;
    final count = ((screen.height - kToolbarHeight) / cardHeight).ceil();
    final decodedWidth = (screen.width * MediaQuery.devicePixelRatioOf(context))
        .ceil()
        .clamp(1, 1280);
    await Future.wait(
      entries.take(count).map((entry) async {
        try {
          await precacheImage(
            ResizeImage(
              CachedNetworkImageProvider(
                entry.imageUrl,
                cacheManager: DiaryService.photoCache,
              ),
              width: decodedWidth,
            ),
            context,
            onError: (_, _) {},
          ).timeout(const Duration(seconds: 15));
        } catch (_) {
          // 圖片失敗仍需讓日記可閱讀，卡片本身會顯示錯誤畫面。
        }
      }),
    );
  }

  int? _topIndex(int rowCount) {
    final visible = _visiblePositions.itemPositions.value
        .where(
          (item) =>
              item.itemTrailingEdge > 0 &&
              item.itemLeadingEdge < 1 &&
              item.index > 0 &&
              item.index <= rowCount,
        )
        .toList();
    if (visible.isEmpty) return null;
    visible.sort((a, b) => a.itemLeadingEdge.compareTo(b.itemLeadingEdge));
    return visible.first.index - 1;
  }

  void _onVisibleChanged() {
    if (!mounted || !_ready || _restoring) return;
    final rows = _rows(_entries);
    final top = _topIndex(rows.length);
    if (top == null) return;
    final month = _month(rows[top].first.capturedAt);
    if (month != _shownMonth) setState(() => _shownMonth = month);
    if (_scrollDirection == ScrollDirection.forward && top == 0) {
      _loadAdjacent(newer: true);
    }
    final lastVisible = _visiblePositions.itemPositions.value
        .where(
          (item) =>
              item.itemLeadingEdge < 1 &&
              item.index > 0 &&
              item.index <= rows.length,
        )
        .fold<int>(
          -1,
          (max, item) => item.index - 1 > max ? item.index - 1 : max,
        );
    if (_scrollDirection == ScrollDirection.reverse &&
        lastVisible >= rows.length - 2) {
      _loadAdjacent(newer: false);
    }
  }

  Future<void> _loadAdjacent({required bool newer}) async {
    if (!_ready || _loadingNewer || _loadingOlder) return;
    final browsingEmptyMonth = _entries.isEmpty;
    final months = diaryMonthPage(
      newer ? _firstMonth : _lastMonth,
      newer: newer,
      latest: _month(DateTime.now()),
    );
    if (months.length < 2) return;
    _scrollDirection = ScrollDirection.idle;
    final previousRows = _rows(_entries);
    final top = _topIndex(previousRows.length);
    final anchor = top == null ? null : previousRows[top].first.id;
    final anchorAlignment = top == null
        ? 0.0
        : _visiblePositions.itemPositions.value
              .where((item) => item.index == top + 1)
              .first
              .itemLeadingEdge;
    final missing = months
        .where((month) => !_months.containsKey(_monthKey(month)))
        .toList();
    void markLoading() {
      if (newer) {
        _loadingNewer = true;
      } else {
        _loadingOlder = true;
      }
    }

    if (missing.isEmpty) {
      markLoading();
    } else {
      setState(markLoading);
    }
    try {
      await Future.wait(missing.map(_loadMonth));
      if (!mounted) return;
      final connectedEdge = diaryConnectedMonth(
        months.last,
        newer: newer,
        cachedMonths: _months.keys.toSet(),
        latest: _month(DateTime.now()),
      );
      var cursor = _addMonth(newer ? _firstMonth : _lastMonth, newer ? 1 : -1);
      var hasNewPhotos = false;
      while (newer
          ? !cursor.isAfter(connectedEdge)
          : !cursor.isBefore(connectedEdge)) {
        if (_months[_monthKey(cursor)]?.isNotEmpty ?? false) {
          hasNewPhotos = true;
          break;
        }
        cursor = _addMonth(cursor, newer ? 1 : -1);
      }
      setState(() {
        if (newer) {
          _firstMonth = connectedEdge;
        } else {
          _lastMonth = connectedEdge;
        }
        if (browsingEmptyMonth) {
          final rows = _rows(_entries);
          if (rows.isEmpty) {
            _shownMonth = connectedEdge;
          } else {
            _initialListIndex = newer ? rows.length : 1;
            _shownMonth = _month(
              rows[newer ? rows.length - 1 : 0].first.capturedAt,
            );
          }
        }
        _error = null;
      });
      if (newer && hasNewPhotos && anchor != null) {
        _restoring = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final rows = _rows(_entries);
          final index = rows.indexWhere(
            (row) => row.any((entry) => entry.id == anchor),
          );
          if (index >= 0 && _position.isAttached) {
            _position.jumpTo(index: index + 1, alignment: anchorAlignment);
          }
          _restoring = false;
          _onVisibleChanged();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _errorNewer = newer;
          _error = '載入月份失敗，請稍後再試。';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          if (newer) {
            _loadingNewer = false;
          } else {
            _loadingOlder = false;
          }
        });
      }
    }
  }

  void _toggleView() {
    final previous = _rows(_entries);
    final top = _topIndex(previous.length) ?? 0;
    final anchor = previous.isEmpty ? null : previous[top].first.id;
    _restoring = true;
    setState(() => _grid = !_grid);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rows = _rows(_entries);
      final index = anchor == null
          ? 0
          : rows.indexWhere((row) => row.any((entry) => entry.id == anchor));
      if (index >= 0 && _position.isAttached) {
        _position.jumpTo(index: index + 1);
      }
      _restoring = false;
      _onVisibleChanged();
    });
  }

  Future<void> _chooseMonth() async {
    if (_uid == null || _loadingNewer || _loadingOlder || _selectingMonth) {
      return;
    }
    var selected = _shownMonth;
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: _diaryCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: SizedBox(
          height: 300,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('取消'),
                  ),
                  const Text(
                    '選擇月份',
                    style: TextStyle(color: Colors.white, fontSize: 17),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, selected),
                    child: const Text('前往'),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoTheme(
                  data: const CupertinoThemeData(brightness: Brightness.dark),
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.monthYear,
                    initialDateTime: selected,
                    minimumDate: diaryFirstAvailableMonth,
                    maximumDate: DateTime.now(),
                    onDateTimeChanged: (value) =>
                        selected = DateTime(value.year, value.month),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _selectingMonth = true;
    final key = _monthKey(picked);
    final cached = _months.containsKey(key);
    if (!cached) setState(() => _ready = false);
    try {
      await _loadMonth(picked);
      if (!mounted) return;
      if (_months[key]?.isEmpty ?? true) {
        if (!cached) setState(() => _ready = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${picked.year}年${picked.month}月無日記')),
        );
        return;
      }
      if (!cached) {
        await _warmVisiblePhotos(_months[key]);
        if (!mounted) return;
      }

      final alreadyConnected =
          !picked.isAfter(_firstMonth) && !picked.isBefore(_lastMonth);
      _scrollDirection = ScrollDirection.idle;
      _restoring = true;
      setState(() {
        if (!alreadyConnected) {
          final cachedMonths = _months.keys.toSet();
          final latest = _month(DateTime.now());
          _firstMonth = diaryConnectedMonth(
            picked,
            newer: true,
            cachedMonths: cachedMonths,
            latest: latest,
          );
          _lastMonth = diaryConnectedMonth(
            picked,
            newer: false,
            cachedMonths: cachedMonths,
            latest: latest,
          );
        }
        _shownMonth = picked;
        _error = null;
        final rows = _rows(_entries);
        final index = rows.indexWhere(
          (row) => _month(row.first.capturedAt) == picked,
        );
        if (index >= 0) _initialListIndex = index + 1;
        _ready = true;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final rows = _rows(_entries);
        final index = rows.indexWhere(
          (row) => _month(row.first.capturedAt) == picked,
        );
        if (index >= 0 && _position.isAttached) {
          _position.jumpTo(index: index + 1);
        }
        _restoring = false;
        _onVisibleChanged();
      });
    } catch (_) {
      if (mounted) {
        setState(() => _ready = true);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('無法載入這個月份，請稍後再試。')));
        _restoring = false;
      }
    } finally {
      _selectingMonth = false;
    }
  }

  Future<void> _delete(DiaryEntry entry) async {
    if (_deleting.contains(entry.id) || !_isOwner) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _diaryCard,
        title: const Text('刪除這篇日記？'),
        content: const Text('照片與文字將被刪除，無法復原。同一站點當天仍只能留下一次日記。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('刪除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting.add(entry.id));
    try {
      final photoDeleted = await DiaryService.delete(_uid!, entry);
      if (!mounted) return;
      setState(() {
        _months[entry.monthKey]?.removeWhere((item) => item.id == entry.id);
        _dataVersion++;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(photoDeleted ? '日記與照片已刪除' : '日記已刪除；照片清除暫時失敗，下次開啟時會重試。'),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('刪除失敗，請稍後再試。')));
      }
    } finally {
      if (mounted) setState(() => _deleting.remove(entry.id));
    }
  }

  void _showEntry(DiaryEntry entry) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: _diaryCard,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .82,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: _photo(entry, detail: true),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 10, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            color: Colors.white70,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _FittedStationName(
                              name: entry.stationNameZh,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: _isOwner ? '刪除日記' : '檢舉日記',
                            icon: Icon(
                              _isOwner
                                  ? Icons.delete_outline
                                  : Icons.flag_outlined,
                              color: Colors.white70,
                            ),
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              if (_isOwner) {
                                _delete(entry);
                              } else {
                                ReportDialog.show(
                                  context: context,
                                  reportedUserId: _uid!,
                                  stationId: entry.stationId,
                                  contentType: 'diary',
                                  contentId: '${entry.monthKey}/${entry.id}',
                                  contentSummary:
                                      '${entry.stationNameZh}\n${entry.text}',
                                  imageUrl: entry.imageUrl,
                                );
                              }
                            },
                          ),
                        ],
                      ),
                      Text(
                        '${diaryDateLabel(entry.capturedAt)}  '
                        '${diaryTaipeiDate(entry.capturedAt).hour.toString().padLeft(2, '0')}:'
                        '${diaryTaipeiDate(entry.capturedAt).minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 13,
                        ),
                      ),
                      if (entry.text.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(
                          entry.text,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _photo(DiaryEntry entry, {bool detail = false}) {
    final deviceWidth =
        MediaQuery.sizeOf(context).width *
        MediaQuery.devicePixelRatioOf(context);
    final decodedWidth = detail
        ? 1280
        : _grid
        ? (deviceWidth / 4).ceil().clamp(1, 1280)
        : deviceWidth.ceil().clamp(1, 1280);
    return CachedNetworkImage(
      imageUrl: entry.imageUrl,
      cacheManager: DiaryService.photoCache,
      memCacheWidth: decodedWidth,
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, _) => const ColoredBox(color: _diaryCard),
      errorWidget: (_, _, _) => const ColoredBox(
        color: _diaryCard,
        child: Center(
          child: Icon(Icons.broken_image_outlined, color: Colors.white38),
        ),
      ),
    );
  }

  Widget _gridRow(List<DiaryEntry> row) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 0, 12, 3),
    child: Row(
      children: [
        for (final entry in row)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.5),
              child: GestureDetector(
                onTap: () => _showEntry(entry),
                child: AspectRatio(aspectRatio: 1, child: _photo(entry)),
              ),
            ),
          ),
        for (var i = row.length; i < 4; i++) const Expanded(child: SizedBox()),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final rows = _rows(_entries);
    return Scaffold(
      backgroundColor: _diaryBackground,
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: _diaryBackground,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: SizedBox(
            height: 1,
            child: ColoredBox(color: Color(0xFF474B4E)),
          ),
        ),
        title: InkWell(
          onTap: _chooseMonth,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Text(
              _monthLabel(_shownMonth),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w400,
                letterSpacing: 1.5,
              ),
            ),
          ),
        ),
        actions: [
          IconButton(
            tooltip: _grid ? '條列檢視' : '照片格狀檢視',
            onPressed: _toggleView,
            icon: Icon(
              _grid ? Icons.view_agenda_outlined : Icons.grid_view_outlined,
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _uid == null
            ? const Center(
                child: Text('請先登入', style: TextStyle(color: Colors.white70)),
              )
            : !_ready
            ? const Center(child: CircularProgressIndicator())
            : NotificationListener<UserScrollNotification>(
                onNotification: (notification) {
                  _scrollDirection = notification.direction;
                  _onVisibleChanged();
                  return false;
                },
                child: rows.isEmpty
                    ? GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragStart: (_) => _emptyDragDistance = 0,
                        onVerticalDragUpdate: (details) =>
                            _emptyDragDistance += details.primaryDelta ?? 0,
                        onVerticalDragEnd: (details) {
                          final velocity = details.primaryVelocity ?? 0;
                          if (_emptyDragDistance.abs() < 40 &&
                              velocity.abs() < 200) {
                            return;
                          }
                          _loadAdjacent(
                            newer: _emptyDragDistance.abs() >= 40
                                ? _emptyDragDistance > 0
                                : velocity > 0,
                          );
                        },
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _error ??
                                    (_isOwner ? '這個月份還沒有旅行日記' : '這個月份沒有日記'),
                                style: const TextStyle(color: Colors.white70),
                              ),
                              if (_initialFailed)
                                TextButton(
                                  onPressed: _initialize,
                                  child: const Text('重試'),
                                ),
                              if (_loadingNewer || _loadingOlder)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              if (_firstMonth.isBefore(_month(DateTime.now())))
                                TextButton(
                                  onPressed: _loadingNewer || _loadingOlder
                                      ? null
                                      : () => _loadAdjacent(newer: true),
                                  child: Text(
                                    _viewMonthLabel(_addMonth(_firstMonth, 1)),
                                  ),
                                ),
                              if (_lastMonth.isAfter(diaryFirstAvailableMonth))
                                TextButton(
                                  onPressed: _loadingNewer || _loadingOlder
                                      ? null
                                      : () => _loadAdjacent(newer: false),
                                  child: Text(
                                    _viewMonthLabel(_addMonth(_lastMonth, -1)),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      )
                    : ScrollablePositionedList.builder(
                        itemCount: rows.length + 2,
                        initialScrollIndex: _initialListIndex,
                        itemScrollController: _position,
                        itemPositionsListener: _visiblePositions,
                        physics: const AlwaysScrollableScrollPhysics(),
                        minCacheExtent: 600,
                        padding: _grid
                            ? const EdgeInsets.only(top: 10, bottom: 28)
                            : const EdgeInsets.only(top: 24, bottom: 28),
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            final boundary = _firstMonth;
                            if (!boundary.isBefore(_month(DateTime.now()))) {
                              return const SizedBox.shrink();
                            }
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_error != null && _errorNewer)
                                    Text(
                                      _error!,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                      ),
                                    ),
                                  if (_loadingNewer)
                                    const Padding(
                                      padding: EdgeInsets.all(20),
                                      child: CircularProgressIndicator(),
                                    )
                                  else
                                    TextButton(
                                      onPressed: () =>
                                          _loadAdjacent(newer: true),
                                      child: Text(
                                        _viewMonthLabel(_addMonth(boundary, 1)),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }
                          if (index == rows.length + 1) {
                            final boundary = _lastMonth;
                            if (!boundary.isAfter(diaryFirstAvailableMonth)) {
                              return const SizedBox.shrink();
                            }
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (_error != null && !_errorNewer)
                                    Text(
                                      _error!,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                      ),
                                    ),
                                  if (_loadingOlder)
                                    const Padding(
                                      padding: EdgeInsets.all(20),
                                      child: CircularProgressIndicator(),
                                    )
                                  else
                                    TextButton(
                                      onPressed: _initialFailed
                                          ? _initialize
                                          : () => _loadAdjacent(newer: false),
                                      child: Text(
                                        _viewMonthLabel(
                                          _addMonth(boundary, -1),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }
                          return _grid
                              ? _gridRow(rows[index - 1])
                              : DiaryDayBlock(
                                  entries: rows[index - 1],
                                  onTap: _showEntry,
                                  photoBuilder: _photo,
                                );
                        },
                      ),
              ),
      ),
    );
  }
}

/// 日期節點 + 同日所有站點的相片卡片；與格狀檢視共用照片來源。
class DiaryDayBlock extends StatelessWidget {
  final List<DiaryEntry> entries;
  final Widget Function(DiaryEntry)? actionBuilder;
  final Widget Function(DiaryEntry)? photoBuilder;
  final void Function(DiaryEntry)? onTap;
  const DiaryDayBlock({
    super.key,
    required this.entries,
    this.actionBuilder,
    this.photoBuilder,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: 48,
          top: 0,
          bottom: 0,
          child: Container(width: 1, color: _diaryLine),
        ),
        Positioned(
          left: 41,
          top: 15,
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: _diaryBackground,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFE4E5E7), width: 2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(72, 12, 20, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  diaryDateLabel(entries.first.capturedAt),
                  style: const TextStyle(
                    color: Color(0xFFE2E2E4),
                    fontSize: 15,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Material(
                    color: _diaryCard,
                    borderRadius: BorderRadius.circular(13),
                    child: InkWell(
                      onTap: onTap == null ? null : () => onTap!(entry),
                      borderRadius: BorderRadius.circular(13),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(9, 9, 9, 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: const Color(0xFF44474B)),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF2A2D32), Color(0xFF23262A)],
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child:
                                    photoBuilder?.call(entry) ??
                                    CachedNetworkImage(
                                      imageUrl: entry.imageUrl,
                                      cacheManager: DiaryService.photoCache,
                                      fit: BoxFit.cover,
                                      placeholder: (_, _) =>
                                          const ColoredBox(color: _diaryCard),
                                    ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 9, bottom: 2),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.location_on_outlined,
                                    size: 19,
                                    color: Color(0xFFE5E5E6),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: _FittedStationName(
                                      name: entry.stationNameZh,
                                      style: const TextStyle(
                                        color: Color(0xFFE5E5E6),
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  if (actionBuilder != null)
                                    actionBuilder!(entry),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
