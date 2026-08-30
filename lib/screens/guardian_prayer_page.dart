// lib/screens/guardian_prayer_page.dart

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../materials/app_data.dart';
import '../materials/guardian_info.dart';
import '../materials/inventory_dictionary.dart';
import '../services/station/guardian_gacha_service.dart';

class GuardianPrayerPage extends StatefulWidget {
  const GuardianPrayerPage({super.key});

  @override
  State<GuardianPrayerPage> createState() => _GuardianPrayerPageState();
}

class _GuardianPrayerPageState extends State<GuardianPrayerPage>
    with TickerProviderStateMixin {
  final GuardianGachaService _service = GuardianGachaService();

  List<GuardianBanner> _banners = const <GuardianBanner>[];
  int _selectedBannerIndex = 0;
  int _standardGuardianIndex = 0;

  bool _isLoading = true;
  bool _isPulling = false;

  int _currentGold = 0;
  int _currentPrayerTalisman = 0;

  StreamSubscription<List<GuardianBanner>>? _bannerSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userSubscription;
  Timer? _countdownTimer;
  Timer? _standardRotationTimer;

  @override
  void initState() {
    super.initState();
    _listenToBanners();
    _listenToUserBalance();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });

    _standardRotationTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || _banners.isEmpty) return;

      final banner = _activeBanner;
      final pool = banner.isLimited && banner.featuredIds.isNotEmpty
          ? banner.featuredIds
          : banner.standardIds;

      if (pool.length <= 1) return;

      setState(() {
        _standardGuardianIndex = (_standardGuardianIndex + 1) % pool.length;
      });
    });
  }

  GuardianBanner get _activeBanner {
    final safeIndex = _selectedBannerIndex.clamp(0, _banners.length - 1) as int;
    return _banners[safeIndex];
  }

  void _listenToBanners() {
    _bannerSubscription = _service.streamActiveBanners().listen(
      (banners) {
        if (!mounted) return;
        setState(() {
          _banners = banners;
          if (_selectedBannerIndex >= banners.length) {
            _selectedBannerIndex = 0;
          }
          _standardGuardianIndex = 0;
          _isLoading = false;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _isLoading = false);
        _showSnackBar('讀取卡池失敗：$error');
      },
    );
  }

  void _listenToUserBalance() {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    _userSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .snapshots()
        .listen((snapshot) {
          if (!mounted || !snapshot.exists) return;

          final data = snapshot.data() ?? const <String, dynamic>{};
          final inventory = Map<String, dynamic>.from(
            data['inventory'] as Map? ?? const <String, dynamic>{},
          );

          setState(() {
            _currentGold = (data['old_world_gold'] as num?)?.toInt() ?? 0;
            _currentPrayerTalisman =
                (inventory['[item]prayer_talisman'] as num?)?.toInt() ?? 0;
          });
        });
  }

  @override
  void dispose() {
    _bannerSubscription?.cancel();
    _userSubscription?.cancel();
    _countdownTimer?.cancel();
    _standardRotationTimer?.cancel();
    super.dispose();
  }

  GuardianInfo? _featuredGuardian(GuardianBanner banner) {
    final pool = banner.isLimited && banner.featuredIds.isNotEmpty
        ? banner.featuredIds
        : banner.standardIds;

    if (pool.isEmpty) return null;

    final index = _standardGuardianIndex % pool.length;
    return GuardianDictionary.get(pool[index]);
  }

  Future<void> _handlePull(int pulls) async {
    if (_isPulling || _banners.isEmpty) return;

    final banner = _activeBanner;
    final oneCost = banner.currency == GuardianPrayerCurrency.prayerTalisman
        ? AppData.guardianNormalTicketCost
        : AppData.guardianSacredGoldCost;
    final totalCost = oneCost * pulls;

    if (banner.currency == GuardianPrayerCurrency.prayerTalisman &&
        _currentPrayerTalisman < totalCost) {
      _showSnackBar('祈願符不足');
      return;
    }

    if (banner.currency == GuardianPrayerCurrency.oldWorldGold &&
        _currentGold < totalCost) {
      _showSnackBar('舊世金不足');
      return;
    }

    setState(() => _isPulling = true);

    try {
      final results = await Future.wait<dynamic>([
        _service.performGachaPull(banner, pulls),
        Future<void>.delayed(const Duration(milliseconds: 1200)),
      ]);

      if (!mounted) return;

      final pullResults = results.first as List<GuardianPullResult>;
      await _showPullResultAnimation(banner: banner, results: pullResults);
    } catch (error) {
      if (mounted) {
        _showSnackBar(error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isPulling = false);
    }
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showRatesDialog() {
    final banner = _activeBanner;
    final guardianRate = AppData.guardianBaseRate * 100;

    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF0F172A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Colors.cyanAccent, width: 1),
          ),
          title: const Text('祈願機率', style: TextStyle(color: Colors.amber)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ..._buildGuardianRateRows(banner, guardianRate),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    banner.isLimited
                        ? '${AppData.guardianPityPulls}抽以內必定迎來機率UP的守護神'
                        : '${AppData.guardianPityPulls} 抽以內必定迎來守護神',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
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
        );
      },
    );
  }

  Future<void> _showHistoryDialog() async {
    if (_banners.isEmpty) return;

    final uid = AppData.stationUser?.uid;
    if (uid == null) return;

    final banner = _activeBanner;
    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('guardian')
          .doc(banner.id)
          .get();
      if (!mounted) return;

      final data = snapshot.data() ?? <String, dynamic>{};
      final pityCounter = (data['pity_counter'] as num?)?.toInt() ?? 0;
      final pityLimit = AppData.guardianPityPulls;
      final remainingPity = (pityLimit - pityCounter).clamp(0, pityLimit);
      final rawRecords = data['pull_logs'] as List? ??
          data['last_results'] as List? ??
          const <dynamic>[];
      final records = rawRecords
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
                              accentColor: Colors.amber,
                            ),
                            const SizedBox(height: 4),
                            Expanded(
                              child: ListView.separated(
                                itemCount: records.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 4),
                                itemBuilder: (context, index) {
                                  final record = records[index];
                                  final type = record['type']?.toString() ?? '';
                                  final isGuardian = type == 'guardian_summon';
                                  final itemId = record['item_id']?.toString() ?? '';
                                  final name = isGuardian
                                      ? GuardianDictionary.get(
                                          record['guardian_id']?.toString() ?? '',
                                        ).nameZh
                                      : InventoryDictionary.get(itemId).nameZh;
                                  final isPity = record['is_pity'] == true;

                                  return _HistoryTableRow(
                                    accentColor: Colors.amber,
                                    isPity: isPity,
                                    timeWidth: 92,
                                    name: name,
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
      _showSnackBar('讀取歷史記錄失敗：$error');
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

  List<Widget> _buildGuardianRateRows(
    GuardianBanner banner,
    double guardianRate,
  ) {
    final rows = <Widget>[];

    if (!banner.isLimited) {
      final perRate = banner.standardIds.isEmpty
          ? 0
          : guardianRate / banner.standardIds.length;

      for (final id in banner.standardIds) {
        final guardian = GuardianDictionary.get(id);
        rows.add(
          _RateRow(
            imagePath: guardian.imagePath,
            name: guardian.nameZh,
            rateText: '${perRate.toStringAsFixed(2)}%',
            color: Colors.cyanAccent,
          ),
        );
      }
      return rows;
    }

    final featuredRate = banner.standardIds.isEmpty
        ? guardianRate
        : guardianRate * AppData.guardianFeaturedShare;
    final standardRate = banner.featuredIds.isEmpty
        ? guardianRate
        : guardianRate * (1 - AppData.guardianFeaturedShare);

    final featuredPer = banner.featuredIds.isEmpty
        ? 0
        : featuredRate / banner.featuredIds.length;
    final standardPer = banner.standardIds.isEmpty
        ? 0
        : standardRate / banner.standardIds.length;

    for (final id in banner.featuredIds) {
      final guardian = GuardianDictionary.get(id);
      rows.add(
        _RateRow(
          imagePath: guardian.imagePath,
          name: '${guardian.nameZh}',
          rateText: '${featuredPer.toStringAsFixed(2)}%',
          color: Colors.amber,
        ),
      );
    }

    for (final id in banner.standardIds) {
      final guardian = GuardianDictionary.get(id);
      rows.add(
        _RateRow(
          imagePath: guardian.imagePath,
          name: guardian.nameZh,
          rateText: '${standardPer.toStringAsFixed(2)}%',
          color: Colors.cyanAccent,
        ),
      );
    }

    return rows;
  }

  Future<void> _showPullResultAnimation({
    required GuardianBanner banner,
    required List<GuardianPullResult> results,
  }) {
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: false,
      transitionDuration: const Duration(milliseconds: 600),
      pageBuilder: (_, animation, __) {
        return FadeTransition(
          opacity: animation,
          child: _GuardianGachaResultOverlay(banner: banner, results: results),
        );
      },
    );
  }

  Widget _buildCountdownTimer(DateTime endTime) {
    var diff = endTime.difference(DateTime.now());
    if (diff.isNegative) diff = Duration.zero;

    final String timeDisplay;
    if (diff.inDays >= 1) {
      timeDisplay = '剩餘時間: ${diff.inDays}天';
    } else {
      timeDisplay =
          '剩餘時間: ${diff.inHours}小時 '
          '${diff.inMinutes.remainder(60)}分 '
          '${diff.inSeconds.remainder(60)}秒';
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6),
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

    final activeBanner = _activeBanner;
    final featuredGuardian = _featuredGuardian(activeBanner);
    final themeColor = activeBanner.isLimited
        ? Colors.amber
        : Colors.cyanAccent;

    final prayerTalismanPath = InventoryDictionary.get(
      '[item]prayer_talisman',
    ).imagePath;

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
                    themeColor.withOpacity(0.22),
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
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_back_ios_new,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                      const Spacer(),
                      _BalancePill(
                        icon: prayerTalismanPath.isEmpty
                            ? const Icon(
                                Icons.confirmation_number_outlined,
                                color: Colors.cyanAccent,
                                size: 18,
                              )
                            : Image.asset(
                                prayerTalismanPath,
                                width: 20,
                                height: 20,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.confirmation_number_outlined,
                                  color: Colors.cyanAccent,
                                  size: 18,
                                ),
                              ),
                        value: _currentPrayerTalisman,
                        borderColor: Colors.cyanAccent,
                      ),
                      const SizedBox(width: 10),
                      _BalancePill(
                        icon: const Icon(
                          Icons.toll,
                          color: Colors.amber,
                          size: 18,
                        ),
                        value: _currentGold,
                        borderColor: Colors.amber,
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: Row(
                    children: [
                      SizedBox(
                        width: 100,
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          itemCount: _banners.length,
                          itemBuilder: (context, index) {
                            final banner = _banners[index];
                            final isSelected = index == _selectedBannerIndex;

                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  _selectedBannerIndex = index;
                                  _standardGuardianIndex = 0;
                                });
                              },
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
                                  banner.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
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
                            Positioned(
                              right: -10,
                              bottom: 0,
                              top: 20,
                              left: 0,
                              child: IgnorePointer(
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 600),
                                  transitionBuilder: (child, animation) {
                                    return FadeTransition(
                                      opacity: animation,
                                      child: ScaleTransition(
                                        scale: Tween<double>(
                                          begin: 0.94,
                                          end: 1,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    );
                                  },
                                  child: _GuardianShrineProjection(
                                    key: ValueKey(
                                      featuredGuardian?.id ?? 'empty',
                                    ),
                                    guardian: featuredGuardian,
                                    themeColor: themeColor,
                                  ),
                                ),
                              ),
                            ),

                            Positioned(
                              left: 10,
                              top: 40,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 180,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      activeBanner.isLimited
                                          ? 'EVENT PRAYER'
                                          : 'STANDARD PRAYER',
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
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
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
                        icon: const Icon(
                          Icons.history,
                          color: Colors.white70,
                        ),
                        tooltip: '歷史記錄',
                      ),
                      _buildPullButton(
                        banner: activeBanner,
                        title: '祈願 1 次',
                        costMultiplier: 1,
                        onTap: () => _handlePull(1),
                      ),
                      _buildPullButton(
                        banner: activeBanner,
                        title: '祈願 10 次',
                        costMultiplier: 10,
                        onTap: () => _handlePull(10),
                        isHighlighted: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (_isPulling)
            const Positioned.fill(child: _GuardianPrayerLoadingOverlay()),
        ],
      ),
    );
  }

  Widget _buildPullButton({
    required GuardianBanner banner,
    required String title,
    required int costMultiplier,
    required VoidCallback onTap,
    bool isHighlighted = false,
  }) {
    final isTicket = banner.currency == GuardianPrayerCurrency.prayerTalisman;
    final oneCost = isTicket
        ? AppData.guardianNormalTicketCost
        : AppData.guardianSacredGoldCost;
    final totalCost = oneCost * costMultiplier;

    final prayerTalismanPath = InventoryDictionary.get(
      '[item]prayer_talisman',
    ).imagePath;

    return GestureDetector(
      onTap: _isPulling ? null : onTap,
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
              : const [],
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
                if (isTicket)
                  prayerTalismanPath.isEmpty
                      ? Icon(
                          Icons.confirmation_number_outlined,
                          color: isHighlighted
                              ? Colors.orange[800]
                              : Colors.amber,
                          size: 14,
                        )
                      : Image.asset(
                          prayerTalismanPath,
                          width: 16,
                          height: 16,
                          fit: BoxFit.contain,
                        )
                else
                  Icon(
                    Icons.toll,
                    color: isHighlighted ? Colors.orange[800] : Colors.amber,
                    size: 14,
                  ),
                const SizedBox(width: 4),
                Text(
                  'x $totalCost',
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
          _HistoryTableCell(text: '時間', width: timeWidth, align: TextAlign.right),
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
    required this.timestamp,
  });

  final Color accentColor;
  final bool isPity;
  final double timeWidth;
  final String name;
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

class _BalancePill extends StatelessWidget {
  const _BalancePill({
    required this.icon,
    required this.value,
    required this.borderColor,
  });

  final Widget icon;
  final int value;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black54,
        border: Border.all(color: borderColor.withOpacity(0.6)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 8),
          Text(
            '$value',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}

class _GuardianShrineProjection extends StatelessWidget {
  const _GuardianShrineProjection({
    super.key,
    required this.guardian,
    required this.themeColor,
  });

  final GuardianInfo? guardian;
  final Color themeColor;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final shrineWidth = min(constraints.maxWidth * 0.92, 430.0);
        final shrineHeight = min(constraints.maxHeight * 0.78, 610.0);

        return Align(
          alignment: Alignment.bottomRight,
          child: SizedBox(
            width: shrineWidth,
            height: shrineHeight,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(painter: _HighTechShrinePainter(themeColor)),
                Positioned(
                  left: shrineWidth * 0.27,
                  right: shrineWidth * 0.27,
                  top: shrineHeight * 0.30,
                  bottom: shrineHeight * 0.29,
                  child: guardian == null
                      ? Icon(
                          Icons.temple_buddhist_rounded,
                          size: 90,
                          color: themeColor.withOpacity(0.35),
                        )
                      : Image.asset(
                          guardian!.imagePath,
                          fit: BoxFit.contain,
                          alignment: Alignment.bottomCenter,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.broken_image_outlined,
                            size: 80,
                            color: themeColor.withOpacity(0.5),
                          ),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HighTechShrinePainter extends CustomPainter {
  const _HighTechShrinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final shadow = Paint()
      ..color = Colors.black.withOpacity(0.48)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 24);

    final outerBody = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.09,
        size.height * 0.12,
        size.width * 0.82,
        size.height * 0.70,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(outerBody.shift(const Offset(0, 12)), shadow);

    final bodyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFF2A160E),
          Color(0xFF6B3D24),
          Color(0xFF3D2116),
          Color(0xFF1A0E0A),
        ],
        stops: [0.0, 0.35, 0.72, 1.0],
      ).createShader(rect);
    final edgePaint = Paint()
      ..color = const Color(0xFFC08B52).withOpacity(0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;

    canvas.drawRRect(outerBody, bodyPaint);
    canvas.drawRRect(outerBody, edgePaint);

    final roof = Path()
      ..moveTo(size.width * 0.07, size.height * 0.18)
      ..quadraticBezierTo(
        size.width * 0.18,
        size.height * 0.12,
        size.width * 0.26,
        size.height * 0.10,
      )
      ..quadraticBezierTo(
        size.width * 0.38,
        size.height * 0.02,
        size.width * 0.50,
        size.height * 0.08,
      )
      ..quadraticBezierTo(
        size.width * 0.62,
        size.height * 0.02,
        size.width * 0.74,
        size.height * 0.10,
      )
      ..quadraticBezierTo(
        size.width * 0.84,
        size.height * 0.12,
        size.width * 0.93,
        size.height * 0.18,
      )
      ..lineTo(size.width * 0.88, size.height * 0.22)
      ..lineTo(size.width * 0.12, size.height * 0.22)
      ..close();

    canvas.drawPath(
      roof,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFF7B4A2D), Color(0xFF2B160D)],
        ).createShader(rect),
    );
    canvas.drawPath(roof, edgePaint);

    final niche = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.22,
        size.height * 0.25,
        size.width * 0.56,
        size.height * 0.43,
      ),
      const Radius.circular(16),
    );
    canvas.drawRRect(
      niche,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -0.15),
          radius: 1.0,
          colors: [
            color.withOpacity(0.18),
            const Color(0xFF1A0F0B),
            const Color(0xFF090504),
          ],
        ).createShader(niche.outerRect),
    );
    canvas.drawRRect(
      niche,
      Paint()
        ..color = const Color(0xFFD0A066).withOpacity(0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    for (final x in <double>[0.16, 0.84]) {
      final column = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width * x - 13,
          size.height * 0.23,
          26,
          size.height * 0.50,
        ),
        const Radius.circular(10),
      );
      canvas.drawRRect(
        column,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Color(0xFF2C160D), Color(0xFF8A5636), Color(0xFF2A150D)],
          ).createShader(column.outerRect),
      );
      canvas.drawRRect(column, edgePaint);
    }

    final altarTop = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        size.width * 0.28,
        size.height * 0.64,
        size.width * 0.44,
        size.height * 0.055,
      ),
      const Radius.circular(6),
    );
    canvas.drawRRect(
      altarTop,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFB07A46), Color(0xFF4A2818)],
        ).createShader(altarTop.outerRect),
    );
    canvas.drawRRect(altarTop, edgePaint);

    final base = Path()
      ..moveTo(size.width * 0.12, size.height * 0.80)
      ..lineTo(size.width * 0.88, size.height * 0.80)
      ..lineTo(size.width * 0.82, size.height * 0.94)
      ..lineTo(size.width * 0.18, size.height * 0.94)
      ..close();
    canvas.drawPath(
      base,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF78492E), Color(0xFF2B160E)],
        ).createShader(rect),
    );
    canvas.drawPath(base, edgePaint);

    final grainPaint = Paint()
      ..color = Colors.white.withOpacity(0.035)
      ..strokeWidth = 1;
    for (int i = 0; i < 18; i++) {
      final x = size.width * (0.12 + i * 0.045);
      canvas.drawLine(
        Offset(x, size.height * 0.22),
        Offset(x + sin(i.toDouble()) * 4, size.height * 0.79),
        grainPaint,
      );
    }

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.50, size.height * 0.49),
        width: size.width * 0.34,
        height: size.height * 0.30,
      ),
      Paint()
        ..color = color.withOpacity(0.09)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
    );
  }

  @override
  bool shouldRepaint(covariant _HighTechShrinePainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _StaticFirstFrameAsset extends StatefulWidget {
  const _StaticFirstFrameAsset({
    required this.assetPath,
    required this.width,
    required this.height,
    required this.fit,
  });

  final String assetPath;
  final double width;
  final double height;
  final BoxFit fit;

  @override
  State<_StaticFirstFrameAsset> createState() => _StaticFirstFrameAssetState();
}

class _StaticFirstFrameAssetState extends State<_StaticFirstFrameAsset> {
  ui.Image? _image;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadFirstFrame();
  }

  @override
  void didUpdateWidget(covariant _StaticFirstFrameAsset oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.assetPath != widget.assetPath) {
      _image?.dispose();
      _image = null;
      _error = null;
      _loadFirstFrame();
    }
  }

  Future<void> _loadFirstFrame() async {
    try {
      final data = await rootBundle.load(widget.assetPath);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: widget.width.round(),
        targetHeight: widget.height.round(),
      );
      final frame = await codec.getNextFrame();
      codec.dispose();

      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Container(
        width: widget.width,
        height: widget.height,
        color: Colors.white10,
        alignment: Alignment.center,
        child: const Icon(
          Icons.broken_image_outlined,
          color: Colors.white38,
          size: 18,
        ),
      );
    }

    final image = _image;
    if (image == null) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.5,
              color: Colors.white38,
            ),
          ),
        ),
      );
    }

    return RawImage(
      image: image,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      filterQuality: FilterQuality.medium,
    );
  }
}

class _RateRow extends StatelessWidget {
  const _RateRow({
    required this.imagePath,
    required this.name,
    required this.rateText,
    required this.color,
  });

  final String imagePath;
  final String name;
  final String rateText;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: imagePath.isEmpty
                ? Container(width: 42, height: 42, color: Colors.white10)
                : _StaticFirstFrameAsset(
                    assetPath: imagePath,
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(name, style: const TextStyle(color: Colors.white)),
          ),
          Text(
            rateText,
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

class _GuardianGachaResultOverlay extends StatefulWidget {
  const _GuardianGachaResultOverlay({
    required this.banner,
    required this.results,
  });

  final GuardianBanner banner;
  final List<GuardianPullResult> results;

  @override
  State<_GuardianGachaResultOverlay> createState() =>
      _GuardianGachaResultOverlayState();
}

class _GuardianGachaResultOverlayState
    extends State<_GuardianGachaResultOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 300 + widget.results.length * 150),
    )..forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Widget _buildAnimatedCard(int index) {
    final result = widget.results[index];
    final totalDuration = _animationController.duration!.inMilliseconds;
    final delay = (index * 150) / totalDuration;
    final end = (delay + 0.32).clamp(0.0, 1.0);

    final fade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Interval(delay, end, curve: Curves.easeOut),
      ),
    );

    final slide = Tween<Offset>(begin: const Offset(0.3, 0), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Interval(delay, end, curve: Curves.easeOutQuart),
          ),
        );

    return SlideTransition(
      position: slide,
      child: FadeTransition(
        opacity: fade,
        child: _GuardianResultCard(result: result),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.results.length == 1
        ? Center(child: _buildAnimatedCard(0))
        : SizedBox(
            height: 320,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: List.generate(
                  widget.results.length,
                  (index) => Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: _buildAnimatedCard(index),
                  ),
                ),
              ),
            ),
          );

    return GestureDetector(
      onTap: () => Navigator.pop(context),
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: Colors.black.withOpacity(0.95),
        body: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _StarryPainter())),
            SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  content,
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
}

class _GuardianResultCard extends StatelessWidget {
  const _GuardianResultCard({required this.result});

  final GuardianPullResult result;

  @override
  Widget build(BuildContext context) {
    final bool isGuardian = result is GuardianObtainedResult;

    late final String imagePath;
    late final String title;
    late final String subtitle;

    if (result is GuardianObtainedResult) {
      final data = result as GuardianObtainedResult;

      // 所有守護神抽卡結果都顯示迎神契。
      final summonItemId = '[item]guardian_summon_${data.guardianId}';
      final summonItem = InventoryDictionary.get(summonItemId);

      imagePath = summonItem.imagePath;
      title = summonItem.nameZh;
      subtitle = 'x1';
    } else {
      final data = result as GuardianItemResult;
      final item = InventoryDictionary.get(data.itemId);

      imagePath = item.imagePath;
      title = item.nameZh;
      subtitle = '×${data.amount}';
    }

    return Container(
      width: 130,
      height: 320,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F1C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isGuardian ? Colors.amber : Colors.cyan.withOpacity(0.2),
          width: isGuardian ? 2 : 1,
        ),
        boxShadow: isGuardian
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
            Positioned(
              top: 10,
              left: -15,
              right: -15,
              bottom: 60,
              child: Image.asset(
                imagePath,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(
                  isGuardian ? Icons.auto_awesome : Icons.inventory_2,
                  size: 80,
                  color: Colors.white24,
                ),
              ),
            ),
            const Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              height: 90,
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
              left: 8,
              right: 8,
              bottom: 16,
              child: Column(
                children: [
                  SizedBox(
                    width: 110,
                    height: 38,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.center,
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          color: isGuardian ? Colors.amber : Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isGuardian
                          ? Colors.amberAccent
                          : Colors.cyanAccent,
                      fontSize: 11,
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
}

class _GuardianPrayerLoadingOverlay extends StatelessWidget {
  const _GuardianPrayerLoadingOverlay();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black87,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            CircularProgressIndicator(color: Colors.amber),
            SizedBox(height: 18),
            Text('神龕正在回應祈願', style: TextStyle(color: Colors.white70)),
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false;
  }
}
