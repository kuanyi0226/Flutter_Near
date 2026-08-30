import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'dart:ui';
import '../../services/firmament_service.dart';
import '../../services/avatar_service.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';
import '../../widgets/avatar_projection_widget.dart';
import 'package:video_player/video_player.dart';

class ValhallaPage extends StatefulWidget {
  const ValhallaPage({super.key});

  @override
  State<ValhallaPage> createState() => _ValhallaPageState();
}

class _ValhallaPageState extends State<ValhallaPage>
    with TickerProviderStateMixin {
  List<ValhallaBanner> _banners = [];
  int _selectedBannerIndex = 0;
  bool _isLoading = true;
  bool _isPulling = false;

  StreamSubscription<DocumentSnapshot>? _goldSubscription;
  StreamSubscription<List<ValhallaBanner>>? _bannerSubscription;
  Timer? _countdownTimer;
  int _currentGold = 0;

  // 常駐池看板英靈輪替：每 3 秒切換到下一位常駐英靈
  Timer? _standardRotationTimer;
  int _standardAvatarIndex = 0;

  // 用於暫存轉譯結果，等待影片播完後再顯示
  List<Map<String, dynamic>>? _pendingResults;

  @override
  void initState() {
    super.initState();
    _listenToBanners();
    _listenToGoldBalance();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) setState(() {});
    });

    _standardRotationTimer = Timer.periodic(const Duration(seconds: 3), (
      timer,
    ) {
      if (mounted) {
        setState(() {
          _standardAvatarIndex++;
        });
      }
    });
  }

  void _listenToBanners() {
    _bannerSubscription = ValhallaService.streamActiveBanners().listen((
      banners,
    ) {
      if (mounted) {
        setState(() {
          _banners = banners;
          if (_selectedBannerIndex >= _banners.length) {
            _selectedBannerIndex = 0;
          }
          _isLoading = false;
        });
      }
    });
  }

  void _listenToGoldBalance() {
    final uid = AppData.stationUser?.uid;
    if (uid != null) {
      _goldSubscription = FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .snapshots()
          .listen((snapshot) {
            if (snapshot.exists && mounted) {
              setState(() {
                _currentGold = snapshot.data()?['old_world_gold'] ?? 0;
              });
            }
          });
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _standardRotationTimer?.cancel();
    _bannerSubscription?.cancel();
    _goldSubscription?.cancel();
    super.dispose();
  }

  void _handlePull(int times) async {
    if (_currentGold < times * 5) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('舊世金餘額不足')));
      return;
    }

    setState(() => _isPulling = true);

    try {
      // 🌟 同時執行「抽卡網路請求」與「強制等待 2 秒的影片播放時間」
      final resultsList = await Future.wait([
        ValhallaService.performGachaPull(_banners[_selectedBannerIndex], times),
        Future.delayed(const Duration(milliseconds: 2000)), // 確保動畫至少播滿 2 秒
      ]);

      // 提取抽卡結果
      final results = resultsList[0] as List<Map<String, dynamic>>;

      if (mounted) {
        // 🌟 1. 先呼叫顯示結果畫面！
        // 此時 _isPulling 仍是 true，影片還在播，帶有黑色透明背景的結果畫面會直接覆蓋在影片上方完美淡入
        _showPullResultAnimation(results);

        // 🌟 2. 延遲關閉底層的影片
        // 對應 _showPullResultAnimation 設定的 transitionDuration: 600 毫秒
        // 等結果畫面完全蓋住視線後，再把影片卸載，徹底消除閃爍感
        Future.delayed(const Duration(milliseconds: 600), () {
          if (mounted) setState(() => _isPulling = false);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isPulling = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void _showRatesDialog() {
    final banner = _banners[_selectedBannerIndex];

    String limitedRateStr = "";
    String standardRateStr = "";

    if (banner.isLimited) {
      double lRate = banner.limitedIds.isNotEmpty
          ? (50.0 / banner.limitedIds.length)
          : 0;
      double sRate = banner.standardIds.isNotEmpty
          ? (50.0 / banner.standardIds.length)
          : 0;
      limitedRateStr = "${lRate.toStringAsFixed(2)}%";
      standardRateStr = "${sRate.toStringAsFixed(2)}%";
    } else {
      double sRate = banner.standardIds.isNotEmpty
          ? (100.0 / banner.standardIds.length)
          : 0;
      standardRateStr = "${sRate.toStringAsFixed(2)}%";
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF0F172A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Colors.cyanAccent, width: 1),
        ),
        title: const Text('轉譯機率', style: TextStyle(color: Colors.amber)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (banner.isLimited) ...[
                const Text(
                  '【限定英靈】',
                  style: TextStyle(
                    color: Colors.amber,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                ...banner.limitedIds.map(
                  (id) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        AvatarService.getAvatarInfo(id).nameZh,
                        style: const TextStyle(color: Colors.white),
                      ),
                      Text(
                        limitedRateStr,
                        style: const TextStyle(color: Colors.amber),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    '※ 每轉譯 5 次，必定獲得未收集之限定英靈殘片',
                    style: TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ),
                const Divider(color: Colors.white24),
              ],
              // Text(
              //   '【常駐英靈】',
              //   style: const TextStyle(
              //     color: Colors.cyanAccent,
              //     fontWeight: FontWeight.bold,
              //   ),
              // ),
              // const SizedBox(height: 6),
              ...banner.standardIds.map(
                (id) => Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      AvatarService.getAvatarInfo(id).nameZh,
                      style: const TextStyle(color: Colors.white),
                    ),
                    Text(
                      standardRateStr,
                      style: const TextStyle(color: Colors.cyanAccent),
                    ),
                  ],
                ),
              ),
              if (!banner.isLimited) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    '※ 每轉譯 5 次，必定獲得未收集之英靈殘片',
                    style: TextStyle(color: Colors.grey, fontSize: 11),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showHistoryDialog() async {
    if (_banners.isEmpty) return;

    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    final banner = _banners[_selectedBannerIndex];
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('valhalla_record')
          .doc(banner.id)
          .get();
      if (!mounted) return;

      final data = snapshot.data() ?? <String, dynamic>{};
      final pityCounter = (data['pity_counter'] as num?)?.toInt() ?? 0;
      final remainingPity = (5 - pityCounter).clamp(0, 5);
      final records = (data['pull_logs'] as List? ?? const <dynamic>[])
          .whereType<Map>()
          .map((record) => Map<String, dynamic>.from(record))
          .toList()
          .reversed
          .toList();

      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Colors.cyanAccent, width: 1),
          ),
          title: Row(
            children: [
              const Icon(Icons.history, color: Colors.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${banner.name}・歷史記錄',
                  style: const TextStyle(color: Colors.amber, fontSize: 18),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            height: (MediaQuery.of(context).size.height * 0.55).clamp(
              220.0,
              460.0,
            ),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '尚有 $remainingPity 抽保底',
                    style: const TextStyle(
                      color: Colors.cyanAccent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const Divider(color: Colors.white24),
                Expanded(
                  child: records.isEmpty
                      ? const Center(
                          child: Text(
                            '目前沒有歷史記錄',
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      : Column(
                          children: [
                            _HistoryTableHeader(
                              timeWidth: 92,
                              accentColor: Colors.cyanAccent,
                            ),
                            const SizedBox(height: 4),
                            Expanded(
                              child: ListView.separated(
                                itemCount: records.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 4),
                                itemBuilder: (context, index) {
                                  final record = records[index];
                                  final avatarId =
                                      record['avatarId']?.toString() ?? '';
                                  final avatar = AvatarService.getAvatarInfo(
                                    avatarId,
                                  );
                                  final fragmentId =
                                      record['fragmentId']?.toString() ?? '-';
                                  final details = <String>['殘片 $fragmentId'];
                                  if (record['isDuplicate'] == true) {
                                    details.add('重複轉換');
                                  }
                                  final isPity = record['isPity'] == true;

                                  return _HistoryTableRow(
                                    accentColor: Colors.cyanAccent,
                                    isPity: isPity,
                                    timeWidth: 92,
                                    name: avatar.nameZh,
                                    result: details.join('・'),
                                    timestamp: _formatHistoryTimestamp(
                                      record['timestamp'],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('關閉'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('讀取歷史記錄失敗：$error')));
    }
  }

  String _formatHistoryTimestamp(dynamic raw) {
    final date = raw is Timestamp
        ? raw.toDate()
        : DateTime.tryParse(raw?.toString() ?? '');
    if (date == null) return '-';

    final local = date.toLocal();
    String twoDigits(int value) => value.toString().padLeft(2, '0');
    return '${local.year}/${twoDigits(local.month)}/${twoDigits(local.day)} '
        '${twoDigits(local.hour)}:${twoDigits(local.minute)}';
  }

  void _showPullResultAnimation(List<Map<String, dynamic>> results) {
    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 600),
      pageBuilder: (context, animation, secondaryAnimation) {
        return FadeTransition(
          opacity: animation,
          child: _GachaResultOverlay(results: results),
        );
      },
    );
  }

  // 🌟 更新的倒數計時器：大於1天只顯示天數，避免擋臉
  Widget _buildCountdownTimer(DateTime endTime) {
    Duration diff = endTime.difference(DateTime.now());
    if (diff.isNegative) diff = Duration.zero;

    int days = diff.inDays;
    int hours = diff.inHours.remainder(24);
    int minutes = diff.inMinutes.remainder(60);
    int seconds = diff.inSeconds.remainder(60);

    String timeDisplay;
    if (days >= 1) {
      timeDisplay = '剩餘時間: $days天';
    } else {
      timeDisplay = '剩餘時間: $hours小時 $minutes分 $seconds秒';
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6), // 加深背景讓字體更清晰
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.withOpacity(0.5)),
      ),
      child: Text(
        timeDisplay,
        style: const TextStyle(
          color: Colors.amberAccent,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _banners.isEmpty) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.amber)),
      );
    }

    final activeBanner = _banners[_selectedBannerIndex];

    String featuredAvatarId;
    if (activeBanner.isLimited && activeBanner.limitedIds.isNotEmpty) {
      // 限定池：看板固定顯示 rate-up 的限定英靈，不輪替。
      featuredAvatarId = activeBanner.limitedIds.first;
    } else if (activeBanner.standardIds.isNotEmpty) {
      // 常駐池：每 3 秒（由 _standardRotationTimer 驅動）輪替到下一位常駐英靈。
      final int idx = _standardAvatarIndex % activeBanner.standardIds.length;
      featuredAvatarId = activeBanner.standardIds[idx];
    } else {
      featuredAvatarId = '';
    }

    final featuredAvatarInfo = AvatarService.getAvatarInfo(featuredAvatarId);

    return Scaffold(
      backgroundColor: const Color(0xFF050B14),
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.5, -0.2),
                  radius: 1.0,
                  colors: [
                    // 這裡改用 featuredAvatarInfo.color，並給予 0.35 的透明度製造史詩感光暈
                    featuredAvatarInfo.color.withOpacity(0.35),
                    const Color(0xFF050B14),
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios_new,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          border: Border.all(
                            color: Colors.amber.withOpacity(0.5),
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.toll,
                              color: Colors.amber,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$_currentGold',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 100,
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: ListView.builder(
                          itemCount: _banners.length,
                          itemBuilder: (context, index) {
                            final isSelected = index == _selectedBannerIndex;
                            return GestureDetector(
                              onTap: () =>
                                  setState(() => _selectedBannerIndex = index),
                              child: Container(
                                margin: const EdgeInsets.only(
                                  bottom: 12,
                                  left: 8,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  vertical: 16,
                                  horizontal: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? Colors.white.withOpacity(0.15)
                                      : Colors.transparent,
                                  border: isSelected
                                      ? const Border(
                                          left: BorderSide(
                                            color: Colors.cyanAccent,
                                            width: 4,
                                          ),
                                        )
                                      : null,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(8),
                                    bottomLeft: Radius.circular(8),
                                  ),
                                ),
                                child: Text(
                                  _banners[index].name,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: isSelected
                                        ? Colors.cyanAccent
                                        : Colors.white54,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // 🌟 改用 AvatarProjectionWidget 作為大看板
                            Positioned(
                              right: -20, // 微調位置使其更置中且不擁擠
                              bottom: 0,
                              top: 20,
                              child: IgnorePointer(
                                // 防止動畫物件阻擋手勢操作
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 600),
                                  transitionBuilder: (child, animation) {
                                    return FadeTransition(
                                      opacity: animation,
                                      child: ScaleTransition(
                                        scale: Tween<double>(
                                          begin: 0.94,
                                          end: 1.0,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    );
                                  },
                                  // key 依英靈 id 而變 -- 常駐池每 3 秒換一位時
                                  // 會觸發 AnimatedSwitcher 的交叉淡入淡出。
                                  child: AvatarProjectionWidget(
                                    key: ValueKey(featuredAvatarId),
                                    imagePath: featuredAvatarInfo.imagePath,
                                    themeColor: featuredAvatarInfo.color,
                                    width:
                                        MediaQuery.of(context).size.width * 0.7,
                                    height:
                                        MediaQuery.of(context).size.height *
                                        0.65,
                                    showSparks: true,
                                  ),
                                ),
                              ),
                            ),

                            // 🌟 加入寬度限制的文字區塊，防止擋住英靈的臉
                            Positioned(
                              left: 10,
                              top: 40,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 180,
                                ), // 限制最大寬度
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      activeBanner.isLimited
                                          ? 'EVENT PULL'
                                          : 'STANDARD PULL',
                                      style: TextStyle(
                                        color: activeBanner.isLimited
                                            ? Colors.amber
                                            : Colors.cyan,
                                        letterSpacing: 3,
                                        fontSize: 10,
                                      ),
                                    ),
                                    Text(
                                      activeBanner.name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 28,
                                        fontWeight: FontWeight.w900,
                                        shadows: [
                                          Shadow(
                                            blurRadius: 10,
                                            color: Colors.black,
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (activeBanner.isLimited &&
                                        activeBanner.endTime != null)
                                      _buildCountdownTimer(
                                        activeBanner.endTime!,
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Container(
                  padding: const EdgeInsets.only(
                    bottom: 40,
                    top: 20,
                    left: 16,
                    right: 16,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withOpacity(0.8),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        onPressed: _showRatesDialog,
                        icon: const Icon(
                          Icons.info_outline,
                          color: Colors.white70,
                        ),
                        tooltip: '詳細機率',
                      ),
                      IconButton(
                        onPressed: _showHistoryDialog,
                        icon: const Icon(Icons.history, color: Colors.white70),
                        tooltip: '歷史記錄',
                      ),
                      _buildPullButton('轉譯 1 次', 5, () => _handlePull(1)),
                      _buildPullButton(
                        '轉譯 10 次',
                        50,
                        () => _handlePull(10),
                        isHighlighted: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (_isPulling)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 500),
              switchInCurve: Curves.easeIn,
              switchOutCurve: Curves.easeOut,
              child: _isPulling
                  ? const _GachaVideoOverlay() // 因為邏輯移到 _handlePull 了，這裡不需要傳 onFinished
                  : const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }

  Widget _buildPullButton(
    String title,
    int cost,
    VoidCallback onTap, {
    bool isHighlighted = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        decoration: BoxDecoration(
          color: isHighlighted ? Colors.white : const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(30),
          boxShadow: isHighlighted
              ? [
                  BoxShadow(
                    color: Colors.amber.withOpacity(0.5),
                    blurRadius: 15,
                    spreadRadius: 2,
                  ),
                ]
              : [],
          border: Border.all(
            color: isHighlighted ? Colors.amber : Colors.white30,
            width: 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: TextStyle(
                color: isHighlighted ? Colors.black : Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  Icons.toll,
                  color: isHighlighted ? Colors.orange[800] : Colors.amber,
                  size: 14,
                ),
                const SizedBox(width: 4),
                Text(
                  'x $cost',
                  style: TextStyle(
                    color: isHighlighted ? Colors.black87 : Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HistoryTableHeader extends StatelessWidget {
  const _HistoryTableHeader({
    required this.timeWidth,
    required this.accentColor,
  });

  final double timeWidth;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: accentColor.withOpacity(0.08),
        border: Border.all(color: accentColor.withOpacity(0.28)),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          const _HistoryTableCell(text: '名稱', flex: 2),
          const _HistoryTableCell(text: '抽取結果', flex: 2),
          _HistoryTableCell(
            text: '時間',
            width: timeWidth,
            align: TextAlign.right,
          ),
        ],
      ),
    );
  }
}

class _HistoryTableRow extends StatelessWidget {
  const _HistoryTableRow({
    required this.accentColor,
    required this.isPity,
    required this.timeWidth,
    required this.name,
    required this.result,
    required this.timestamp,
  });

  final Color accentColor;
  final bool isPity;
  final double timeWidth;
  final String name;
  final String result;
  final String timestamp;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: isPity ? accentColor.withOpacity(0.08) : Colors.transparent,
        border: Border.all(
          color: isPity ? accentColor : Colors.white12,
          width: isPity ? 1.4 : 0.6,
        ),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        children: [
          _HistoryTableCell(text: name, flex: 2),
          _HistoryTableCell(text: result, flex: 2),
          _HistoryTableCell(
            text: timestamp,
            width: timeWidth,
            align: TextAlign.right,
            fontSize: 10,
          ),
        ],
      ),
    );
  }
}

class _HistoryTableCell extends StatelessWidget {
  const _HistoryTableCell({
    required this.text,
    this.flex = 1,
    this.width,
    this.align = TextAlign.left,
    this.fontSize = 12,
  });

  final String text;
  final int flex;
  final double? width;
  final TextAlign align;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: align == TextAlign.right
            ? Alignment.centerRight
            : Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(color: Colors.white70, fontSize: fontSize),
        ),
      ),
    );

    return width == null
        ? Expanded(flex: flex, child: child)
        : SizedBox(width: width, child: child);
  }
}

class _GachaResultOverlay extends StatefulWidget {
  final List<Map<String, dynamic>> results;
  const _GachaResultOverlay({required this.results});

  @override
  State<_GachaResultOverlay> createState() => _GachaResultOverlayState();
}

class _GachaResultOverlayState extends State<_GachaResultOverlay>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  Timer? _conversionTimer;
  bool _showDuplicateConversions = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300 + (widget.results.length * 150)),
    );
    _animationController.forward();

    // 等所有殘片由左至右進場完成後，再開始將重複殘片轉為英靈殘響。
    final entranceDuration =
        _animationController.duration ?? const Duration(milliseconds: 300);
    _conversionTimer = Timer(
      entranceDuration + const Duration(milliseconds: 450),
      () {
        if (mounted) {
          setState(() => _showDuplicateConversions = true);
        }
      },
    );
  }

  @override
  void dispose() {
    _conversionTimer?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  Widget _buildAnimatedCard(int index) {
    final result = widget.results[index];
    final bool isEpic = result['isEpic'];
    final String avatarId = result['avatarId'];
    final int fragmentId = result['fragmentId'];

    final double delay =
        (index * 150) / _animationController.duration!.inMilliseconds;
    final double slideEnd = (delay + 0.3).clamp(0.0, 1.0);

    final Animation<double> fadeAnimation = Tween<double>(begin: 0.0, end: 1.0)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Interval(delay, slideEnd, curve: Curves.easeOut),
          ),
        );

    final Animation<Offset> slideAnimation =
        Tween<Offset>(begin: const Offset(0.3, 0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Interval(delay, slideEnd, curve: Curves.easeOutQuart),
          ),
        );

    return SlideTransition(
      position: slideAnimation,
      child: FadeTransition(
        opacity: fadeAnimation,
        child: _buildBannerCard(
          result: result,
          avatarId: avatarId,
          fragmentId: fragmentId,
          isEpic: isEpic,
          showConversion: _showDuplicateConversions,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget contentLayout;
    if (widget.results.length == 1) {
      contentLayout = Center(child: _buildAnimatedCard(0));
    } else {
      contentLayout = SizedBox(
        height: 320,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.results.length, (index) {
              return Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: _buildAnimatedCard(index),
              );
            }),
          ),
        ),
      );
    }

    // 🌟 在 Scaffold 外層包上 GestureDetector，讓點擊任意處皆可關閉
    return GestureDetector(
      onTap: () => Navigator.pop(context), // 點擊螢幕任意處關閉
      behavior: HitTestBehavior.opaque, // 確保空白處也能接收點擊事件
      child: Scaffold(
        backgroundColor: Colors.black.withOpacity(0.95),
        body: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _StarryPainter())),
            SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  contentLayout,
                  const Padding(
                    padding: EdgeInsets.only(top: 40),
                    child: Text(
                      '點擊螢幕任意處繼續',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                        letterSpacing: 2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBannerCard({
    required Map<String, dynamic> result,
    required String avatarId,
    required int fragmentId,
    required bool isEpic,
    required bool showConversion,
  }) {
    final avatarInfo = AvatarService.getAvatarInfo(avatarId);
    final isDuplicate = result['isDuplicate'] == true;
    final shouldShowEcho = isDuplicate && showConversion;

    const echoItemId = '[material]valhalla_echo';
    final echoItem = InventoryDictionary.get(echoItemId);

    final borderColor = shouldShowEcho
        ? const Color(0xFFB49CFF)
        : isEpic
        ? Colors.amber
        : Colors.cyan.withOpacity(0.2);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeInOutCubic,
      width: 130,
      height: 320,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F1C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: borderColor,
          width: shouldShowEcho || isEpic ? 2 : 1,
        ),
        boxShadow: shouldShowEcho
            ? [
                BoxShadow(
                  color: const Color(0xFF9E83FF).withOpacity(0.48),
                  blurRadius: 24,
                  spreadRadius: -3,
                ),
              ]
            : isEpic
            ? [
                BoxShadow(
                  color: Colors.amber.withOpacity(0.4),
                  blurRadius: 20,
                  spreadRadius: -5,
                ),
              ]
            : const [],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 700),
              switchInCurve: Curves.easeOutBack,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                final scale = Tween<double>(
                  begin: 0.72,
                  end: 1,
                ).animate(animation);

                return FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(scale: scale, child: child),
                );
              },
              child: shouldShowEcho
                  ? Container(
                      key: ValueKey('echo_${avatarId}_$fragmentId'),
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFF8D72FF).withOpacity(0.30),
                            const Color(0xFF0A0F1C),
                          ],
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 22, 12, 72),
                        child: Image.asset(
                          echoItem.imagePath,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.graphic_eq_rounded,
                            color: Color(0xFFB49CFF),
                            size: 72,
                          ),
                        ),
                      ),
                    )
                  : Stack(
                      key: ValueKey('fragment_${avatarId}_$fragmentId'),
                      fit: StackFit.expand,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: isEpic
                                  ? [
                                      Colors.amber.withOpacity(0.2),
                                      Colors.transparent,
                                    ]
                                  : [
                                      Colors.cyan.withOpacity(0.05),
                                      Colors.transparent,
                                    ],
                              stops: const [0.0, 0.4],
                            ),
                          ),
                        ),
                        Positioned(
                          top: 10,
                          left: -15,
                          right: -15,
                          bottom: 60,
                          child: Image.asset(
                            avatarInfo.imagePath,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              Icons.person,
                              size: 80,
                              color: isEpic
                                  ? Colors.amber.withOpacity(0.5)
                                  : Colors.white24,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            const Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 88,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Colors.black87, Colors.black],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 16,
              left: 8,
              right: 8,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 500),
                child: shouldShowEcho
                    ? Column(
                        key: ValueKey('echo_text_${avatarId}_$fragmentId'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 110,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                echoItem.nameZh,
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Color(0xFFD3C8FF),
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '重複殘片已轉換',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFFB49CFF),
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        key: ValueKey('fragment_text_${avatarId}_$fragmentId'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            avatarInfo.nameZh,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isEpic ? Colors.amber : Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: isEpic
                                  ? Colors.amber.withOpacity(0.15)
                                  : Colors.cyan.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: isEpic
                                    ? Colors.amber.withOpacity(0.3)
                                    : Colors.cyan.withOpacity(0.2),
                              ),
                            ),
                            child: Text(
                              '殘片 #$fragmentId',
                              style: TextStyle(
                                color: isEpic
                                    ? Colors.amberAccent
                                    : Colors.cyanAccent,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarryPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withOpacity(0.3);
    final random = Random(42);
    for (int i = 0; i < 150; i++) {
      canvas.drawCircle(
        Offset(
          random.nextDouble() * size.width,
          random.nextDouble() * size.height,
        ),
        random.nextDouble() * 1.5,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// 轉譯動畫影片遮罩
class _GachaVideoOverlay extends StatefulWidget {
  const _GachaVideoOverlay({super.key});

  @override
  State<_GachaVideoOverlay> createState() => _GachaVideoOverlayState();
}

class _GachaVideoOverlayState extends State<_GachaVideoOverlay> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.asset('assets/video/gacha_awaken.mp4')
      ..initialize().then((_) {
        if (mounted) {
          setState(() {
            _isInitialized = true;
          });
          _controller.setLooping(true); // 如果網路很慢，允許影片循環播放避免黑屏
          _controller.play();
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      width: double.infinity,
      height: double.infinity,
      child: SizedBox.expand(
        child: FittedBox(
          fit: BoxFit.cover, // 確保影片縱向全螢幕填滿
          child: SizedBox(
            width: _controller.value.size.width,
            height: _controller.value.size.height,
            child: VideoPlayer(_controller),
          ),
        ),
      ),
    );
  }
}
