import 'dart:async'; // 🌟 確保引入 Timer

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';

import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../../services/firmament_service.dart';
import '../../services/station/radio_service.dart';
import '../../classes/artifact.dart';
import '../../materials/app_data.dart';
import '../../widgets/bgm_player.dart';
import '../../widgets/studio_instrument_download_dialog.dart';

const Color _antiqueGold = Color(0xFFD4AF37);

bool _isVinylCollectable(String itemId) {
  final ref = CollectableRef.parse(itemId);
  return ref.isArtifactBacked && ref.craftType == 'vinyl';
}

bool _isBrewCollectable(String itemId) {
  final ref = CollectableRef.parse(itemId);
  return ref.isArtifactBacked && ref.craftType == 'brew';
}

bool _hasMarketArtifactInfo(String itemId) =>
    _isVinylCollectable(itemId) || _isBrewCollectable(itemId);

InventoryItemDef _marketDisplayDef(
  String itemId,
  Map<String, CraftedArtifact> artifactsByInventoryKey,
) {
  if (!itemId.startsWith(CollectableRef.inventoryPrefix)) {
    return InventoryDictionary.get(itemId);
  }

  final ref = CollectableRef.parse(itemId);
  final artifact = artifactsByInventoryKey[itemId];

  String imagePath = '';
  if (ref.craftType == 'vinyl') {
    imagePath = InventoryDictionary.get('[item]mini_vinyl').imagePath;
  } else if (ref.craftType == 'brew') {
    imagePath = 'assets/img/collections/collectable/wine_bottle.png';
  }

  final craftLabel = switch (artifact?.craftType ?? ref.craftType) {
    'vinyl' => '黑膠唱片',
    'brew' => '釀造酒',
    _ => '製品',
  };

  return InventoryItemDef(
    id: itemId,
    nameZh: artifact?.name ?? '製品資料載入中',
    nameEn: artifact?.craftType.toUpperCase() ?? 'COLLECTABLE',
    imagePath: imagePath,
    description: artifact == null
        ? '正在讀取製品資料。'
        : '由 ${artifact.creatorName} 製作的$craftLabel。',
  );
}

Future<Map<String, CraftedArtifact>> _loadMarketArtifacts(
  RadioService radioService,
  Iterable<String> inventoryKeys,
) async {
  final refs = inventoryKeys
      .map(CollectableRef.parse)
      .where((ref) => ref.isArtifactBacked)
      .toList(growable: false);

  if (refs.isEmpty) return <String, CraftedArtifact>{};

  final ids = refs
      .map((ref) => ref.artifactId!)
      .toSet()
      .toList(growable: false);

  final byId = await radioService.getArtifacts(ids);
  final result = <String, CraftedArtifact>{};

  for (final ref in refs) {
    final artifact = byId[ref.artifactId];
    if (artifact != null) {
      result[ref.inventoryKey] = artifact;
    }
  }

  return result;
}

class MarketplacePage extends StatefulWidget {
  const MarketplacePage({super.key});

  @override
  State<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends State<MarketplacePage> {
  int _currentPage = 1;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _stallJumpController = TextEditingController();
  final FocusNode _stallJumpFocusNode = FocusNode();
  final FocusNode _marketPageFocusNode = FocusNode(skipTraversal: true);
  final double _scrollOffset = 250.0;

  Timer? _tickTimer;
  Stream<QuerySnapshot>? _stallsStream;

  @override
  void initState() {
    super.initState();
    _initStream(); // 初始化當前頁面的 Stream

    // 每秒強制畫面重繪，確保「準備中」與「結算中」能毫秒不差地切換
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // 🌟 獨立出 Stream 的初始化函式
  void _initStream() {
    _stallsStream = MarketService.streamStalls(_currentPage);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _stallJumpController.dispose();
    _stallJumpFocusNode.dispose();
    _marketPageFocusNode.dispose();
    _tickTimer?.cancel();
    super.dispose();
  }

  void _scrollList(bool scrollRight) {
    if (!_scrollController.hasClients) return;

    double targetPosition =
        _scrollController.offset +
        (scrollRight ? _scrollOffset : -_scrollOffset);

    targetPosition = targetPosition.clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );

    _scrollController.animateTo(
      targetPosition,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  void _dismissStallJumpKeyboard() {
    _stallJumpFocusNode.unfocus();
    FocusManager.instance.primaryFocus?.unfocus();

    // 將焦點交給不可輸入文字的頁面節點，避免 Dialog 關閉後
    // Flutter 自動把焦點還給攤位編號 TextField 而再次彈出鍵盤。
    if (_marketPageFocusNode.canRequestFocus) {
      _marketPageFocusNode.requestFocus();
    }
  }

  void _jumpToStall() {
    final stallNumber = int.tryParse(_stallJumpController.text.trim());
    if (stallNumber == null || stallNumber < 1 || stallNumber > 50) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              '無此攤位，請輸入 1～50。',
              style: TextStyle(color: AppColors.titleText),
            ),
            backgroundColor: AppColors.cardBackground,
          ),
        );
      return;
    }

    _dismissStallJumpKeyboard();

    final targetPage = ((stallNumber - 1) ~/ 10) + 1;
    final localIndex = (stallNumber - 1) % 10;

    if (targetPage != _currentPage) {
      setState(() {
        _currentPage = targetPage;
        _initStream();
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(milliseconds: 120), () {
        if (!mounted || !_scrollController.hasClients) return;

        final leadingPortalWidth = targetPage > 1 ? 142.0 : 0.0;
        final stallStart = leadingPortalWidth + (localIndex * 164.0);
        final centeredOffset =
            stallStart -
            ((_scrollController.position.viewportDimension - 164) / 2);
        final targetOffset = centeredOffset.clamp(
          0.0,
          _scrollController.position.maxScrollExtent,
        );

        _scrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutCubic,
        );
      });
    });
  }

  void _changePage(int delta) {
    final nextPage = (_currentPage + delta).clamp(1, 5);
    if (nextPage == _currentPage) return;

    setState(() {
      _currentPage = nextPage;
      _initStream();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  String _effectiveStatus(Map<String, dynamic> data) {
    final String rawStatus = data['status'] as String? ?? 'empty';
    final now = DateTime.now();

    if (rawStatus == 'preparing') {
      final lockedUntil = data['prepLockedUntil'];
      if (lockedUntil is! Timestamp || !lockedUntil.toDate().isAfter(now)) {
        return 'empty';
      }
    }

    if (rawStatus == 'selling') {
      final expiresAt = data['expiresAt'];
      // 判斷是否過期，若過期回傳結算中
      if (expiresAt is! Timestamp || !expiresAt.toDate().isAfter(now)) {
        return 'settling';
      }
    }

    return rawStatus;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bool compactHeight = constraints.maxHeight < 680;

            return Stack(
              children: [
                BgmPlayer(
                  assetPath: 'bgm/market_bgm.mp3',
                  replayDelay: const Duration(seconds: 30),
                  volume: 1,
                ),
                Positioned.fill(
                  child: CustomPaint(painter: _TechWoodBackgroundPainter()),
                ),
                Column(
                  children: [
                    _buildTopHeader(compactHeight: compactHeight),
                    SizedBox(height: compactHeight ? 8 : 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: _buildStallJumpBar(compactHeight: compactHeight),
                    ),
                    SizedBox(height: compactHeight ? 10 : 14),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                        child: _buildMarketViewport(),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopHeader({required bool compactHeight}) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        compactHeight ? 10 : 14,
        16,
        compactHeight ? 10 : 14,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.primaryBlue.withOpacity(0.16)),
        ),
      ),
      child: Row(
        children: [
          _buildBackButton(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _Lantern(size: 15),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '萬國交易所',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppColors.titleText,
                            fontSize: compactHeight ? 22 : 26,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 4,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const _Lantern(size: 15),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  '第 ${_currentPage.toString()} 商街',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.primaryBlue.withOpacity(0.86),
                    fontSize: 10,
                    letterSpacing: 1.25,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 52),
        ],
      ),
    );
  }

  Widget _buildStallJumpBar({required bool compactHeight}) {
    return CustomPaint(
      child: Container(
        height: compactHeight ? 48 : 52,
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        decoration: BoxDecoration(
          color: AppColors.cardBackground.withOpacity(0.78),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppColors.primaryBlue.withOpacity(0.34)),
          boxShadow: [
            BoxShadow(color: _antiqueGold.withOpacity(0.08), blurRadius: 12),
          ],
        ),
        child: Row(
          children: [
            const Icon(Icons.storefront_rounded, color: _antiqueGold, size: 19),
            const SizedBox(width: 9),
            Expanded(
              child: TextField(
                controller: _stallJumpController,
                focusNode: _stallJumpFocusNode,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.go,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onSubmitted: (_) => _jumpToStall(),
                onTapOutside: (_) => _dismissStallJumpKeyboard(),
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '輸入攤位編號 1～50',
                  hintStyle: TextStyle(
                    color: AppColors.bodyText.withOpacity(0.58),
                    fontSize: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              height: double.infinity,
              child: FilledButton(
                onPressed: _jumpToStall,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryBlue,
                  foregroundColor: AppColors.backgroundDark,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text(
                  '快速前往',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMarketViewport() {
    return _HudFrame(
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _MarketAislePainter()),
          ),
          Positioned.fill(
            child: StreamBuilder<QuerySnapshot>(
              stream: _stallsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _MarketEmptyState(
                    icon: Icons.warning_amber_rounded,
                    title: '市集連線異常',
                    message: '${snapshot.error}',
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryBlue,
                      strokeWidth: 2,
                    ),
                  );
                }

                final Map<String, Map<String, dynamic>> fetchedStalls = {};

                for (final doc
                    in snapshot.data?.docs ?? <QueryDocumentSnapshot>[]) {
                  fetchedStalls[doc.id] = Map<String, dynamic>.from(
                    doc.data() as Map,
                  );
                }

                final bool hasPrevPage = _currentPage > 1;
                final bool hasNextPage = _currentPage < 5;
                final int itemCount =
                    10 + (hasPrevPage ? 1 : 0) + (hasNextPage ? 1 : 0);

                return ListView.builder(
                  controller: _scrollController,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(34, 12, 34, 28),
                  itemCount: itemCount,
                  itemBuilder: (context, index) {
                    if (hasPrevPage && index == 0) {
                      return _buildPortal(isLeft: true);
                    }

                    if (hasNextPage && index == itemCount - 1) {
                      return _buildPortal(isLeft: false);
                    }

                    final int stallIndex = hasPrevPage ? index - 1 : index;
                    final int stallNum =
                        (_currentPage - 1) * 10 + (stallIndex + 1);
                    final String stallId = stallNum.toString().padLeft(2, '0');

                    final data =
                        fetchedStalls[stallId] ??
                        <String, dynamic>{'status': 'empty'};

                    return _buildStallWidget(stallId, data);
                  },
                );
              },
            ),
          ),
          Positioned(
            left: 3,
            top: 0,
            bottom: 0,
            child: Center(child: _buildScrollControlButton(isRight: false)),
          ),
          Positioned(
            right: 3,
            top: 0,
            bottom: 0,
            child: Center(child: _buildScrollControlButton(isRight: true)),
          ),
        ],
      ),
    );
  }

  Widget _buildScrollControlButton({required bool isRight}) {
    return SizedBox(
      width: 34,
      height: 72,
      child: Material(
        color: AppColors.cardBackground.withOpacity(0.92),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: AppColors.primaryBlue.withOpacity(0.45)),
        ),
        child: InkWell(
          onTap: () => _scrollList(isRight),
          borderRadius: BorderRadius.circular(4),
          child: Icon(
            isRight ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
            color: AppColors.primaryBlue,
            size: 27,
          ),
        ),
      ),
    );
  }

  Widget _buildPortal({required bool isLeft}) {
    return SizedBox(
      width: 142,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 18),
        child: _MarketPanel(
          borderColor: AppColors.primaryBlue.withOpacity(0.38),
          fillOpacity: 0.5,
          padding: const EdgeInsets.all(12),
          child: InkWell(
            onTap: () => _changePage(isLeft ? -1 : 1),
            borderRadius: BorderRadius.circular(4),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const _Lantern(size: 18),
                const SizedBox(height: 8),
                Container(
                  width: 72,
                  height: 86,
                  decoration: BoxDecoration(
                    color: AppColors.backgroundDark.withOpacity(0.7),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(36),
                    ),
                    border: Border.all(color: _antiqueGold.withOpacity(0.4)),
                  ),
                  child: Icon(
                    isLeft
                        ? Icons.keyboard_double_arrow_left_rounded
                        : Icons.keyboard_double_arrow_right_rounded,
                    size: 42,
                    color: AppColors.primaryBlue,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isLeft ? '上一條街' : '下一條街',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isLeft ? '返回前一條商街' : '前往後一條商街',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.bodyText.withOpacity(0.68),
                    fontSize: 9,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStallWidget(String stallId, Map<String, dynamic> data) {
    final String status = _effectiveStatus(data);

    late final String statusText;
    late final String helperText;
    late final IconData statusIcon;
    late final Color statusColor;

    switch (status) {
      case 'preparing':
        statusText = '布置中';
        helperText = '攤位正在整理貨架';
        statusIcon = Icons.construction_rounded;
        statusColor = _antiqueGold;
        break;
      case 'selling':
        final rawItems = data['items'];
        final itemCount = rawItems is Map ? rawItems.length : 0;
        statusText = '營業中';
        helperText = itemCount > 0 ? '陳列 $itemCount 種商品' : '點擊進入選購';
        statusIcon = Icons.store_mall_directory_rounded;
        statusColor = Colors.greenAccent;
        break;
      case 'settling':
        statusText = '收攤結算';
        helperText = '交易帳目整理中';
        statusIcon = Icons.hourglass_bottom_rounded;
        statusColor = AppColors.accentPink;
        break;
      default:
        statusText = '開放設攤';
        helperText = '等待行商進駐';
        statusIcon = Icons.add_business_rounded;
        statusColor = AppColors.titleText;
    }

    return SizedBox(
      width: 164,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double boothHeight = (constraints.maxHeight - 54)
                .clamp(0.0, 500.0)
                .toDouble();

            return Padding(
              padding: const EdgeInsets.only(bottom: 46),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  height: boothHeight,
                  child: Material(
                    color: AppColors.backgroundDark.withOpacity(0),
                    child: InkWell(
                      onTap: () => _handleStallTap(stallId, status, data),
                      borderRadius: BorderRadius.circular(4),
                      child: Column(
                        children: [
                          Container(
                            constraints: const BoxConstraints(minWidth: 108),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.backgroundDark.withOpacity(0.9),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: statusColor.withOpacity(0.48),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.glowShadow.withOpacity(0.18),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: Text(
                              '第 $stallId 號攤',
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.titleText,
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          _StallCanopy(color: statusColor),
                          Expanded(
                            child: Container(
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: AppColors.cardBackground.withOpacity(
                                  0.7,
                                ),
                                border: Border(
                                  left: BorderSide(
                                    color: statusColor.withOpacity(0.42),
                                    width: 2,
                                  ),
                                  right: BorderSide(
                                    color: statusColor.withOpacity(0.42),
                                    width: 2,
                                  ),
                                ),
                              ),
                              child: Stack(
                                children: [
                                  Positioned(
                                    left: 9,
                                    top: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 5,
                                      color: AppColors.backgroundDark
                                          .withOpacity(0.72),
                                    ),
                                  ),
                                  Positioned(
                                    right: 9,
                                    top: 0,
                                    bottom: 0,
                                    child: Container(
                                      width: 5,
                                      color: AppColors.backgroundDark
                                          .withOpacity(0.72),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      18,
                                      20,
                                      14,
                                    ),
                                    child: Column(
                                      children: [
                                        const Spacer(),
                                        Container(
                                          width: 66,
                                          height: 66,
                                          decoration: BoxDecoration(
                                            color: AppColors.backgroundDark
                                                .withOpacity(0.74),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: statusColor.withOpacity(
                                                0.34,
                                              ),
                                            ),
                                          ),
                                          child: Icon(
                                            statusIcon,
                                            color: statusColor,
                                            size: 34,
                                          ),
                                        ),
                                        const SizedBox(height: 13),
                                        Text(
                                          statusText,
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: statusColor,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 1.1,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          helperText,
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: AppColors.bodyText
                                                .withOpacity(0.7),
                                            fontSize: 10,
                                            height: 1.35,
                                          ),
                                        ),
                                        const Spacer(),
                                        Container(
                                          width: double.infinity,
                                          height: 38,
                                          decoration: BoxDecoration(
                                            color: AppColors.backgroundDark
                                                .withOpacity(0.78),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                            border: Border.all(
                                              color: AppColors.primaryBlue
                                                  .withOpacity(0.2),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                status == 'empty'
                                                    ? Icons.touch_app_rounded
                                                    : Icons
                                                          .shopping_bag_rounded,
                                                color: statusColor.withOpacity(
                                                  0.86,
                                                ),
                                                size: 16,
                                              ),
                                              const SizedBox(width: 7),
                                              Text(
                                                status == 'empty'
                                                    ? '點擊設攤'
                                                    : '點擊查看',
                                                style: const TextStyle(
                                                  color: AppColors.titleText,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Container(
                            width: double.infinity,
                            height: 28,
                            decoration: BoxDecoration(
                              color: AppColors.backgroundDark.withOpacity(0.92),
                              borderRadius: const BorderRadius.vertical(
                                bottom: Radius.circular(4),
                              ),
                              border: Border.all(
                                color: statusColor.withOpacity(0.36),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    height: 4,
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    color: statusColor.withOpacity(0.28),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _handleStallTap(
    String stallId,
    String status,
    Map<String, dynamic> data,
  ) async {
    _dismissStallJumpKeyboard();
    final messenger = ScaffoldMessenger.of(context);

    if (status == 'empty') {
      try {
        await MarketService.lockStallForPrep(stallId);
        if (!mounted) return;
        _showSetupStallDialog(stallId);
      } catch (e) {
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              e.toString().replaceAll('Exception: ', ''),
              style: const TextStyle(color: AppColors.titleText),
            ),
            backgroundColor: AppColors.cardBackground,
          ),
        );
      }
      return;
    }

    if (status == 'selling') {
      final settled = await showDialog<bool>(
        context: context,
        builder: (_) => _PurchaseStallDialog(stallId: stallId),
      );
      if (settled == true && mounted) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                '已結算，請到信箱查收',
                style: TextStyle(
                  color: AppColors.titleText,
                  fontWeight: FontWeight.bold,
                ),
              ),
              backgroundColor: AppColors.cardBackground,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
      return;
    }

    if (status == 'settling') {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('攤位結算中', style: TextStyle(color: AppColors.titleText)),
          backgroundColor: AppColors.cardBackground,
        ),
      );
      return;
    }

    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          '該攤位正在整理中，請稍後再來。',
          style: TextStyle(color: AppColors.titleText),
        ),
        backgroundColor: AppColors.cardBackground,
      ),
    );
  }

  void _showSetupStallDialog(String stallId) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SetupStallDialog(stallId: stallId),
    );
  }

  Widget _buildBackButton() {
    return SizedBox(
      width: 40,
      height: 40,
      child: Material(
        color: AppColors.cardBackground.withOpacity(0.86),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(color: AppColors.primaryBlue.withOpacity(0.52)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => Navigator.of(context).maybePop(),
          child: const Icon(
            Icons.arrow_back_rounded,
            color: AppColors.primaryBlue,
            size: 22,
          ),
        ),
      ),
    );
  }
}

/// 小紅燈籠：以暖珊瑚（design.md 的溫馨色）搭配古銅金束座，
/// 體積小、只作點綴，不引入品牌色以外的主要用色。
class _Lantern extends StatelessWidget {
  final double size;

  const _Lantern({required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 1.6,
      child: CustomPaint(painter: _LanternPainter()),
    );
  }
}

class _LanternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    final capPaint = Paint()..color = _antiqueGold.withOpacity(0.9);
    final bodyRect = Rect.fromLTWH(0, h * 0.12, w, h * 0.62);
    final bodyPaint = Paint()
      ..shader = LinearGradient(
        colors: [
          AppColors.accentPink.withOpacity(0.95),
          AppColors.accentPink.withOpacity(0.6),
        ],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(bodyRect);
    final ribPaint = Paint()
      ..color = AppColors.backgroundDark.withOpacity(0.45)
      ..strokeWidth = 0.7;

    // 頂蓋
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.32, 0, w * 0.36, h * 0.08),
        const Radius.circular(1),
      ),
      capPaint,
    );

    // 燈籠身
    canvas.drawOval(bodyRect, bodyPaint);
    canvas.drawOval(
      bodyRect,
      Paint()
        ..color = _antiqueGold.withOpacity(0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );
    for (final dx in [0.25, 0.5, 0.75]) {
      canvas.drawLine(
        Offset(w * dx, h * 0.14),
        Offset(w * dx, h * 0.72),
        ribPaint,
      );
    }

    // 底座
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.32, h * 0.74, w * 0.36, h * 0.08),
        const Radius.circular(1),
      ),
      capPaint,
    );

    // 流蘇
    canvas.drawLine(
      Offset(w * 0.5, h * 0.84),
      Offset(w * 0.5, h),
      Paint()
        ..color = _antiqueGold.withOpacity(0.8)
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 市集步道：在攤位下方繪製帶透視感的石板小路，增加商場與街市空間感。
class _MarketAislePainter extends CustomPainter {
  const _MarketAislePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final double aisleTop = size.height * 0.78;
    final aisleRect = Rect.fromLTRB(0, aisleTop, size.width, size.height);

    canvas.drawRect(
      aisleRect,
      Paint()..color = AppColors.backgroundDark.withOpacity(0.74),
    );

    final edgePaint = Paint()
      ..color = AppColors.primaryBlue.withOpacity(0.22)
      ..strokeWidth = 1.2;
    canvas.drawLine(
      Offset(0, aisleTop),
      Offset(size.width, aisleTop),
      edgePaint,
    );

    final tilePaint = Paint()
      ..color = AppColors.bodyText.withOpacity(0.08)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;

    for (double y = aisleTop + 14; y < size.height; y += 18) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), tilePaint);
    }

    final centerX = size.width / 2;
    for (double x = -40; x <= size.width + 40; x += 42) {
      canvas.drawLine(
        Offset(centerX + (x - centerX) * 0.34, aisleTop),
        Offset(x, size.height),
        tilePaint,
      );
    }

    final centerPaint = Paint()
      ..color = AppColors.primaryBlue.withOpacity(0.1)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(centerX, aisleTop + 4),
      Offset(centerX, size.height),
      centerPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 攤販棚頂，以深色布棚與科技藍細框呈現中式行商街的店面節奏，
/// 下緣加上鋸齒滾邊，是傳統市集布棚常見的裝飾輪廓。
class _StallCanopy extends StatelessWidget {
  final Color color;

  const _StallCanopy({required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.backgroundDark.withOpacity(0.9),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
            border: Border.all(color: color.withOpacity(0.46)),
          ),
          child: Row(
            children: List.generate(6, (index) {
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 1,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: index.isEven
                        ? color.withOpacity(0.3)
                        : AppColors.cardBackground.withOpacity(0.86),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
        ),
        SizedBox(
          width: double.infinity,
          height: 6,
          child: CustomPaint(painter: _CanopyFringePainter(color: color)),
        ),
      ],
    );
  }
}

/// 布棚下緣的鋸齒滾邊，顏色跟隨攤位狀態燈。
class _CanopyFringePainter extends CustomPainter {
  final Color color;

  const _CanopyFringePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withOpacity(0.55)
      ..style = PaintingStyle.fill;

    const double toothWidth = 9;
    double x = 0;
    while (x < size.width) {
      final double end = (x + toothWidth).clamp(0.0, size.width);
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(end, 0)
        ..lineTo((x + end) / 2, size.height)
        ..close();
      canvas.drawPath(path, paint);
      x += toothWidth;
    }
  }

  @override
  bool shouldRepaint(covariant _CanopyFringePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 以既有色票的透明度製作木紋、格柵與科技網格，不引入額外色碼。
class _TechWoodBackgroundPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = AppColors.backgroundDark,
    );

    final latticePaint = Paint()
      ..color = AppColors.cardBackground.withOpacity(0.24)
      ..style = PaintingStyle.fill;
    for (double x = 18; x < size.width; x += 92) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 34, size.height), latticePaint);
    }

    final gridPaint = Paint()
      ..color = AppColors.bodyText.withOpacity(0.055)
      ..strokeWidth = 0.6;
    const double gridStep = 32;
    for (double x = 0; x <= size.width; x += gridStep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += gridStep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (int i = 0; i < 17; i++) {
      final double baseY = size.height * (i / 17);
      final paint = Paint()
        ..color = (i.isEven ? AppColors.titleText : AppColors.bodyText)
            .withOpacity(i.isEven ? 0.035 : 0.024)
        ..strokeWidth = i.isEven ? 1.2 : 0.8
        ..style = PaintingStyle.stroke;

      final path = Path()..moveTo(0, baseY);
      double x = 0;
      bool rise = i.isEven;
      while (x < size.width) {
        final double nextX = (x + 72).clamp(0.0, size.width).toDouble();
        final double controlOffset = rise ? -7 : 7;
        path.cubicTo(
          x + 20,
          baseY + controlOffset,
          nextX - 20,
          baseY - controlOffset,
          nextX,
          baseY,
        );
        x = nextX;
        rise = !rise;
      }
      canvas.drawPath(path, paint);
    }

    final signalPaint = Paint()
      ..color = AppColors.primaryBlue.withOpacity(0.13)
      ..strokeWidth = 1;
    for (double x = 35; x < size.width; x += 92) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), signalPaint);
    }

    _drawFretBorder(canvas, size);
  }

  /// 沿畫面上緣、下緣描一道低調的回紋（傳統市集捲軸邊框），
  /// 只用極低透明度的古銅金，作為紋理不搶戲。
  void _drawFretBorder(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = _antiqueGold.withOpacity(0.16)
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;

    void meander(double y, bool flip) {
      const double unit = 10;
      double x = 0;
      final path = Path()..moveTo(0, y);
      bool up = flip;
      while (x < size.width) {
        final double dy = up ? -unit * 0.6 : unit * 0.6;
        path.lineTo(x + unit, y);
        path.lineTo(x + unit, y + dy);
        path.lineTo(x + unit * 2, y + dy);
        path.lineTo(x + unit * 2, y);
        x += unit * 2;
        up = !up;
      }
      canvas.drawPath(path, paint);
    }

    meander(10, false);
    meander(size.height - 10, true);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _HudFrame extends StatelessWidget {
  final Widget child;

  const _HudFrame({required this.child});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _HudFramePainter(),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardBackground.withOpacity(0.42),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: AppColors.primaryBlue.withOpacity(0.28)),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(4), child: child),
      ),
    );
  }
}

class _HudFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const double corner = 18;
    const double inset = 1;
    final paint = Paint()
      ..color = AppColors.primaryBlue
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(inset, corner)
      ..lineTo(inset, inset)
      ..lineTo(corner, inset)
      ..moveTo(size.width - corner, inset)
      ..lineTo(size.width - inset, inset)
      ..lineTo(size.width - inset, corner)
      ..moveTo(size.width - inset, size.height - corner)
      ..lineTo(size.width - inset, size.height - inset)
      ..lineTo(size.width - corner, size.height - inset)
      ..moveTo(corner, size.height - inset)
      ..lineTo(inset, size.height - inset)
      ..lineTo(inset, size.height - corner);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MarketPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final double fillOpacity;

  const _MarketPanel({
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderColor,
    this.fillOpacity = 0.55,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(fillOpacity),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: borderColor ?? AppColors.primaryBlue.withOpacity(0.32),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.glowShadow.withOpacity(0.22),
            blurRadius: 10,
          ),
        ],
      ),
      child: child,
    );
  }
}

class _DialogHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onClose;
  final Widget? trailingAction;
  final bool isBusy;

  const _DialogHeader({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onClose,
    this.trailingAction,
    this.isBusy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
        border: Border(
          bottom: BorderSide(color: AppColors.primaryBlue.withOpacity(0.22)),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.backgroundDark.withOpacity(0.7),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppColors.primaryBlue.withOpacity(0.3)),
            ),
            child: Icon(icon, color: AppColors.primaryBlue, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.bodyText.withOpacity(0.72),
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          if (trailingAction != null) ...[
            trailingAction!,
            const SizedBox(width: 2),
          ],
          SizedBox(
            width: 38,
            height: 38,
            child: IconButton(
              tooltip: '關閉',
              padding: EdgeInsets.zero,
              onPressed: isBusy ? null : onClose,
              icon: isBusy
                  ? const SizedBox(
                      width: 17,
                      height: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryBlue,
                      ),
                    )
                  : const Icon(
                      Icons.close_rounded,
                      color: AppColors.bodyText,
                      size: 21,
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;

  const _SectionHeader({
    required this.icon,
    required this.title,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primaryBlue, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.bodyText.withOpacity(0.68),
              fontSize: 9,
            ),
          ),
      ],
    );
  }
}

class _MarketStepper extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color? iconColor;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final VoidCallback? onValueTap;

  const _MarketStepper({
    required this.label,
    required this.value,
    required this.icon,
    this.iconColor,
    required this.onMinus,
    required this.onPlus,
    this.onValueTap,
  });

  @override
  Widget build(BuildContext context) {
    final bool enabled = onMinus != null || onPlus != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: AppColors.bodyText.withOpacity(0.82),
            fontFamily: 'monospace',
            fontSize: 9,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.backgroundDark.withOpacity(0.7),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: AppColors.primaryBlue.withOpacity(enabled ? 0.42 : 0.18),
            ),
          ),
          child: Row(
            children: [
              _StepperButton(icon: Icons.remove_rounded, onTap: onMinus),
              Expanded(
                child: InkWell(
                  onTap: enabled ? onValueTap : null,
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.symmetric(
                        vertical: BorderSide(
                          color: AppColors.primaryBlue.withOpacity(0.28),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          icon,
                          color: enabled
                              ? (iconColor ?? AppColors.primaryBlue)
                              : AppColors.bodyText.withOpacity(0.45),
                          size: 16,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '$value',
                          style: TextStyle(
                            color: enabled
                                ? AppColors.titleText
                                : AppColors.bodyText.withOpacity(0.52),
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _StepperButton(icon: Icons.add_rounded, onTap: onPlus),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepperButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _StepperButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: double.infinity,
      child: InkWell(
        onTap: onTap,
        child: Icon(
          icon,
          color: onTap == null
              ? AppColors.bodyText.withOpacity(0.36)
              : AppColors.primaryBlue,
          size: 20,
        ),
      ),
    );
  }
}

class _PrimaryMarketButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool isLoading;

  const _PrimaryMarketButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final bool enabled = onTap != null || isLoading;

    return Opacity(
      opacity: enabled ? 1 : 0.42,
      child: Container(
        width: double.infinity,
        height: 48,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppColors.primaryBlue, AppColors.accentPink],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(4),
          boxShadow: const [
            BoxShadow(
              color: AppColors.glowShadow,
              blurRadius: 9,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: AppColors.backgroundDark.withOpacity(0),
          child: InkWell(
            onTap: isLoading ? null : onTap,
            borderRadius: BorderRadius.circular(4),
            child: Center(
              child: isLoading
                  ? const SizedBox(
                      width: 21,
                      height: 21,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: AppColors.backgroundDark,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, color: AppColors.backgroundDark, size: 19),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.backgroundDark,
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MarketMetric extends StatelessWidget {
  final String label;
  final String value;
  final bool showCoinIcon;

  const _MarketMetric({
    required this.label,
    required this.value,
    this.showCoinIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withOpacity(0.62),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.24)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: AppColors.bodyText.withOpacity(0.76),
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (showCoinIcon) ...[
            const Icon(
              Icons.monetization_on_rounded,
              color: Colors.amber,
              size: 14,
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.primaryBlue,
                fontFamily: 'monospace',
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _MarketEmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.primaryBlue, size: 34),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.titleText,
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.bodyText.withOpacity(0.72),
                fontSize: 11,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SetupStallDialog extends StatefulWidget {
  final String stallId;

  const _SetupStallDialog({required this.stallId});

  @override
  State<_SetupStallDialog> createState() => _SetupStallDialogState();
}

class _SetupStallDialogState extends State<_SetupStallDialog> {
  static const List<String> _inventoryCategoryLabels = [
    '全部物資',
    '素材',
    '道具',
    '收藏品',
  ];

  final ScrollController _inventoryScrollController = ScrollController();
  final RadioService _radioService = RadioService();

  Map<String, int> _inventory = {};
  Map<String, CraftedArtifact> _artifactByInventoryKey = {};

  final Map<String, int> _selectedQuantities = {};
  final Map<String, int> _selectedPrices = {};

  String? _focusedItem;
  int _inventoryCategory = 0;

  bool _isLoadingInventory = true;
  bool _isSubmitting = false;
  bool _isReleasing = false;
  bool _allowPop = false;

  @override
  void initState() {
    super.initState();
    _loadInventory();
  }

  @override
  void dispose() {
    _inventoryScrollController.dispose();
    unawaited(_radioService.disposeStudioAudio());
    super.dispose();
  }

  Future<void> _loadInventory() async {
    final uid = AppData.stationUser?.uid;

    if (uid == null) {
      if (mounted) {
        setState(() {
          _isLoadingInventory = false;
        });
      }
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();

      final rawInventory =
          doc.data()?['inventory'] as Map<String, dynamic>? ?? {};

      final parsedInventory = <String, int>{};

      rawInventory.forEach((key, value) {
        if (value is num && value > 0 && MarketTradePolicy.canSell(key)) {
          parsedInventory[key] = value.toInt();
        }
      });

      Map<String, CraftedArtifact> artifactByInventoryKey = {};
      try {
        artifactByInventoryKey = await _loadMarketArtifacts(
          _radioService,
          parsedInventory.keys,
        );
      } catch (e) {
        debugPrint('[Marketplace] seller artifact lookup failed: $e');
      }

      if (!mounted) return;

      setState(() {
        _inventory = parsedInventory;
        _artifactByInventoryKey = artifactByInventoryKey;
        _isLoadingInventory = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoadingInventory = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('讀取背包失敗：$e'),
          backgroundColor: AppColors.cardBackground,
        ),
      );
    }
  }

  void _selectItem(String itemId, int inventoryCount) {
    if (inventoryCount <= 0 || _isSubmitting || _isReleasing) return;

    if (!MarketTradePolicy.canSell(itemId)) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              MarketTradePolicy.blockedReason(itemId),
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: AppColors.cardBackground,
          ),
        );
      return;
    }

    setState(() {
      _focusedItem = itemId;
      _selectedQuantities.putIfAbsent(itemId, () => 1);
      _selectedPrices.putIfAbsent(itemId, () => 10);

      final selectedAmount = _selectedQuantities[itemId] ?? 1;
      if (selectedAmount > inventoryCount) {
        _selectedQuantities[itemId] = inventoryCount;
      }
    });
  }

  void _focusSelectedItem(String itemId) {
    if (_isSubmitting || _isReleasing) return;

    setState(() {
      _focusedItem = itemId;
    });
  }

  void _removeSelectedItem(String itemId) {
    if (_isSubmitting || _isReleasing) return;

    setState(() {
      _selectedQuantities.remove(itemId);
      _selectedPrices.remove(itemId);

      if (_focusedItem == itemId) {
        _focusedItem = _selectedQuantities.keys.isEmpty
            ? null
            : _selectedQuantities.keys.first;
      }
    });
  }

  void _changeFocusedPrice(int delta) {
    final itemId = _focusedItem;
    if (itemId == null || _isSubmitting || _isReleasing) return;

    final current = _selectedPrices[itemId] ?? 10;
    final next = (current + delta).clamp(1, 9999);

    if (next == current) return;

    setState(() {
      _selectedPrices[itemId] = next;
    });
  }

  void _changeFocusedQuantity(int delta) {
    final itemId = _focusedItem;
    if (itemId == null || _isSubmitting || _isReleasing) return;

    final current = _selectedQuantities[itemId] ?? 1;
    final maximum = _inventory[itemId] ?? 0;
    final next = (current + delta).clamp(1, maximum);

    if (next == current) return;

    setState(() {
      _selectedQuantities[itemId] = next;
    });
  }

  Future<void> _editFocusedValue({required bool isPrice}) async {
    final itemId = _focusedItem;
    if (itemId == null || _isSubmitting || _isReleasing) return;

    final maximum = isPrice ? 9999 : (_inventory[itemId] ?? 0);
    if (maximum < 1) return;

    final current = isPrice
        ? (_selectedPrices[itemId] ?? 10)
        : (_selectedQuantities[itemId] ?? 1);
    String inputValue = '$current';

    final enteredValue = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: Text(
            isPrice ? '輸入單價' : '輸入出售數量',
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: TextFormField(
            initialValue: inputValue,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            maxLength: isPrice ? 4 : null,
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '1 - $maximum',
              hintStyle: TextStyle(color: AppColors.bodyText.withOpacity(0.5)),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(
                  color: AppColors.primaryBlue.withOpacity(0.4),
                ),
              ),
              focusedBorder: const OutlineInputBorder(
                borderSide: BorderSide(
                  color: AppColors.primaryBlue,
                  width: 1.5,
                ),
              ),
            ),
            onChanged: (value) => inputValue = value,
            onFieldSubmitted: (value) {
              final parsed = int.tryParse(value);
              if (parsed != null) {
                Navigator.of(dialogContext).pop(parsed);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(
                '取消',
                style: TextStyle(color: AppColors.bodyText),
              ),
            ),
            TextButton(
              onPressed: () {
                final parsed = int.tryParse(inputValue);
                if (parsed != null) {
                  Navigator.of(dialogContext).pop(parsed);
                }
              },
              child: const Text(
                '確認',
                style: TextStyle(color: AppColors.primaryBlue),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || enteredValue == null) return;

    final normalizedValue = enteredValue.clamp(1, maximum);
    setState(() {
      if (isPrice) {
        _selectedPrices[itemId] = normalizedValue;
      } else {
        _selectedQuantities[itemId] = normalizedValue;
      }
    });
  }

  Future<void> _releaseStall() async {
    if (_isSubmitting || _isReleasing) return;

    setState(() {
      _isReleasing = true;
    });

    final uid = AppData.stationUser?.uid;
    final stallRef = FirebaseFirestore.instance
        .collection('marketplace')
        .doc(widget.stallId);

    try {
      if (uid != null) {
        await FirebaseFirestore.instance.runTransaction((transaction) async {
          final stallSnapshot = await transaction.get(stallRef);
          if (!stallSnapshot.exists || stallSnapshot.data() == null) return;

          final data = stallSnapshot.data()!;
          final sellerId = data['sellerId'];
          final status = data['status'];

          if (sellerId == uid && status == 'preparing') {
            transaction.set(stallRef, {
              'status': 'empty',
              'sellerId': null,
              'sellerName': null,
              'prepLockedUntil': null,
              'expiresAt': null,
              'items': FieldValue.delete(),
              'itemId': FieldValue.delete(),
              'stock': FieldValue.delete(),
              'price': FieldValue.delete(),
              'soldAmount': FieldValue.delete(),
              'earnedCoins': 0,
            }, SetOptions(merge: true));
          }
        });
      }

      if (!mounted) return;

      setState(() {
        _allowPop = true;
      });

      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isReleasing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('釋放攤位失敗：${e.toString().replaceAll('Exception: ', '')}'),
          backgroundColor: AppColors.cardBackground,
        ),
      );
    }
  }

  Future<void> _submitSale() async {
    if (_selectedQuantities.isEmpty || _isSubmitting || _isReleasing) {
      if (_selectedQuantities.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('請至少選擇一項要出售的商品'),
            backgroundColor: AppColors.cardBackground,
          ),
        );
      }
      return;
    }

    final listingItems = _selectedQuantities.entries.map((entry) {
      return MarketListingItem(
        itemId: entry.key,
        amount: entry.value,
        price: _selectedPrices[entry.key] ?? 10,
      );
    }).toList();

    setState(() {
      _isSubmitting = true;
    });

    try {
      await MarketService.startSelling(widget.stallId, listingItems);

      if (!mounted) return;

      setState(() {
        _allowPop = true;
      });

      Navigator.of(context).pop();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '成功上架 ${listingItems.length} 種商品',
            style: const TextStyle(fontFamily: 'monospace'),
          ),
          backgroundColor: AppColors.primaryBlue,
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isSubmitting = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.cardBackground,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final focusedItemId = _focusedItem;
    final InventoryItemDef? currentDef = focusedItemId == null
        ? null
        : _marketDisplayDef(focusedItemId, _artifactByInventoryKey);

    final int currentQuantity = focusedItemId == null
        ? 0
        : (_selectedQuantities[focusedItemId] ?? 1);

    final int currentPrice = focusedItemId == null
        ? 0
        : (_selectedPrices[focusedItemId] ?? 10);

    final int maximumQuantity = focusedItemId == null
        ? 0
        : (_inventory[focusedItemId] ?? 0);

    final media = MediaQuery.of(context);
    final double usableHeight =
        media.size.height - media.padding.vertical - media.viewInsets.bottom;

    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_allowPop) {
          _releaseStall();
        }
      },
      child: Dialog(
        backgroundColor: AppColors.backgroundDark,
        insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: BorderSide(
            color: AppColors.primaryBlue.withOpacity(0.48),
            width: 1.4,
          ),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 760),
          child: SizedBox(
            width: double.maxFinite,
            height: usableHeight * 0.92,
            child: Column(
              children: [
                _DialogHeader(
                  icon: Icons.add_business_rounded,
                  title: '設置第 ${widget.stallId} 號攤位',
                  subtitle: '已選擇 ${_selectedQuantities.length} 種商品',
                  onClose: _releaseStall,
                  isBusy: _isSubmitting || _isReleasing,
                ),
                Expanded(
                  child: _buildDialogContent(
                    currentDef: currentDef,
                    currentQuantity: currentQuantity,
                    currentPrice: currentPrice,
                    maximumQuantity: maximumQuantity,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDialogContent({
    required InventoryItemDef? currentDef,
    required int currentQuantity,
    required int currentPrice,
    required int maximumQuantity,
  }) {
    if (_isLoadingInventory) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.primaryBlue,
          strokeWidth: 2,
        ),
      );
    }

    if (_inventory.isEmpty) {
      return const _MarketEmptyState(
        icon: Icons.inventory_2_rounded,
        title: '背包沒有可出售物資',
        message: '偵測不到可出售的物資。',
      );
    }

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionHeader(
            icon: Icons.inventory_2_rounded,
            title: '背包物資 (可選多項物品)',
          ),
          const SizedBox(height: 10),
          _buildInventoryCategoryTabs(),
          const SizedBox(height: 10),
          _buildInventoryGrid(),
          const SizedBox(height: 16),
          Divider(height: 1, color: AppColors.primaryBlue.withOpacity(0.16)),
          const SizedBox(height: 16),
          _SectionHeader(
            icon: Icons.receipt_long_rounded,
            title: '販售清單',
            trailing: '${_selectedQuantities.length} 種',
          ),
          const SizedBox(height: 10),
          _buildSelectedItemsBar(),
          const SizedBox(height: 12),
          if (currentDef == null)
            const _MarketPanel(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 22),
              child: _MarketEmptyState(
                icon: Icons.touch_app_rounded,
                title: '尚未選擇商品',
                message: '從上方背包點選要出售的商品。',
              ),
            )
          else
            _buildFocusedItemEditor(
              currentDef: currentDef,
              currentQuantity: currentQuantity,
              currentPrice: currentPrice,
              maximumQuantity: maximumQuantity,
            ),
          const SizedBox(height: 14),
          _buildSubmitButton(),
        ],
      ),
    );
  }

  Widget _buildInventoryGrid() {
    final entries = _inventory.entries
        .where((entry) => _matchesInventoryCategory(entry.key))
        .toList();
    final double viewportHeight = (MediaQuery.sizeOf(context).height * 0.34)
        .clamp(220.0, 320.0);

    if (entries.isEmpty) {
      return SizedBox(
        height: viewportHeight,
        child: Center(
          child: Text(
            '此分類沒有可出售物資',
            style: TextStyle(
              color: AppColors.bodyText.withOpacity(0.64),
              fontSize: 12,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: viewportHeight,
      child: Scrollbar(
        controller: _inventoryScrollController,
        thumbVisibility: entries.length > 8,
        child: GridView.builder(
          controller: _inventoryScrollController,
          primary: false,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.only(right: 4),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 96,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: 0.78,
          ),
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final itemId = entries[index].key;
            final inventoryCount = entries[index].value;
            final itemDef = _marketDisplayDef(itemId, _artifactByInventoryKey);
            final bool isIncluded = _selectedQuantities.containsKey(itemId);
            final bool isFocused = _focusedItem == itemId;

            return Material(
              color: AppColors.backgroundDark.withOpacity(0),
              child: InkWell(
                onTap: () => _selectItem(itemId, inventoryCount),
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground.withOpacity(0.58),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                      color: isFocused
                          ? AppColors.primaryBlue
                          : isIncluded
                          ? AppColors.primaryBlue.withOpacity(0.62)
                          : AppColors.primaryBlue.withOpacity(0.18),
                      width: isFocused ? 1.7 : 1,
                    ),
                  ),
                  child: Stack(
                    children: [
                      Column(
                        children: [
                          const SizedBox(height: 15),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: itemDef.imagePath.isNotEmpty
                                  ? Image.asset(
                                      itemDef.imagePath,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, __, ___) {
                                        return Icon(
                                          Icons.category_rounded,
                                          color: AppColors.primaryBlue
                                              .withOpacity(0.56),
                                        );
                                      },
                                    )
                                  : Icon(
                                      Icons.category_rounded,
                                      color: AppColors.primaryBlue.withOpacity(
                                        0.56,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          SizedBox(
                            width: double.infinity,
                            height: 14,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.center,
                              child: Text(
                                itemDef.nameZh,
                                maxLines: 1,
                                softWrap: false,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: isFocused
                                      ? AppColors.primaryBlue
                                      : AppColors.titleText,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Text(
                          '×$inventoryCount',
                          style: const TextStyle(
                            color: AppColors.titleText,
                            fontFamily: 'monospace',
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (isIncluded)
                        Positioned(
                          top: 0,
                          left: 0,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlue,
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              '售 ${_selectedQuantities[itemId]}',
                              style: const TextStyle(
                                color: AppColors.backgroundDark,
                                fontFamily: 'monospace',
                                fontSize: 7,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  bool _matchesInventoryCategory(String itemId) {
    switch (_inventoryCategory) {
      case 1:
        return itemId.startsWith('[material]');
      case 2:
        return itemId.startsWith('[item]');
      case 3:
        return itemId.startsWith('[collectable]');
      default:
        return true;
    }
  }

  Widget _buildInventoryCategoryTabs() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (var index = 0; index < _inventoryCategoryLabels.length; index++)
            Padding(
              padding: EdgeInsets.only(
                right: index == _inventoryCategoryLabels.length - 1 ? 0 : 6,
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _isSubmitting || _isReleasing
                    ? null
                    : () {
                        if (_inventoryCategory == index) return;
                        setState(() {
                          _inventoryCategory = index;
                          if (_focusedItem != null &&
                              !_matchesInventoryCategory(_focusedItem!)) {
                            _focusedItem = null;
                          }
                        });
                      },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _inventoryCategory == index
                        ? AppColors.primaryBlue.withOpacity(0.18)
                        : AppColors.cardBackground.withOpacity(0.55),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: _inventoryCategory == index
                          ? AppColors.primaryBlue
                          : AppColors.primaryBlue.withOpacity(0.22),
                    ),
                  ),
                  child: Text(
                    _inventoryCategoryLabels[index],
                    style: TextStyle(
                      color: _inventoryCategory == index
                          ? AppColors.primaryBlue
                          : AppColors.bodyText.withOpacity(0.78),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSelectedItemsBar() {
    if (_selectedQuantities.isEmpty) {
      return _MarketPanel(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
        child: Center(
          child: Text(
            '販售清單尚未加入商品',
            style: TextStyle(
              color: AppColors.bodyText.withOpacity(0.72),
              fontFamily: 'monospace',
              fontSize: 10,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 62,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _selectedQuantities.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final itemId = _selectedQuantities.keys.elementAt(index);
          final itemDef = _marketDisplayDef(itemId, _artifactByInventoryKey);
          final quantity = _selectedQuantities[itemId] ?? 1;
          final price = _selectedPrices[itemId] ?? 10;
          final bool isFocused = itemId == _focusedItem;

          return Material(
            color: AppColors.backgroundDark.withOpacity(0),
            child: InkWell(
              onTap: () => _focusSelectedItem(itemId),
              borderRadius: BorderRadius.circular(4),
              child: Container(
                constraints: const BoxConstraints(minWidth: 138, maxWidth: 190),
                padding: const EdgeInsets.fromLTRB(10, 7, 4, 7),
                decoration: BoxDecoration(
                  color: AppColors.cardBackground.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppColors.primaryBlue.withOpacity(
                      isFocused ? 0.92 : 0.38,
                    ),
                    width: isFocused ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            itemDef.nameZh,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.titleText,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.monetization_on_rounded,
                                color: Colors.amber,
                                size: 12,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '$price × $quantity 個',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.primaryBlue,
                                    fontFamily: 'monospace',
                                    fontSize: 9,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '移除',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      onPressed: () => _removeSelectedItem(itemId),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.bodyText,
                        size: 17,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildFocusedItemEditor({
    required InventoryItemDef currentDef,
    required int currentQuantity,
    required int currentPrice,
    required int maximumQuantity,
  }) {
    return _MarketPanel(
      fillOpacity: 0.6,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.backgroundDark.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: AppColors.primaryBlue.withOpacity(0.34),
                  ),
                ),
                child: currentDef.imagePath.isNotEmpty
                    ? Image.asset(
                        currentDef.imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) {
                          return const Icon(
                            Icons.category_rounded,
                            color: AppColors.primaryBlue,
                          );
                        },
                      )
                    : const Icon(
                        Icons.category_rounded,
                        color: AppColors.primaryBlue,
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      currentDef.nameZh,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '移除商品',
                onPressed: _focusedItem == null
                    ? null
                    : () => _removeSelectedItem(_focusedItem!),
                icon: const Icon(
                  Icons.remove_circle_outline_rounded,
                  color: AppColors.bodyText,
                  size: 21,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildAdjusterRow(
            label: '單價',
            value: currentPrice,
            icon: Icons.monetization_on_rounded,
            iconColor: Colors.amber,
            onMinus: () => _changeFocusedPrice(-1),
            onPlus: () => _changeFocusedPrice(1),
            onValueTap: () => _editFocusedValue(isPrice: true),
          ),
          const SizedBox(height: 12),
          _buildAdjusterRow(
            label: '出售數量',
            value: currentQuantity,
            icon: Icons.inventory_2_rounded,
            onMinus: () => _changeFocusedQuantity(-1),
            onPlus: () => _changeFocusedQuantity(1),
            onValueTap: () => _editFocusedValue(isPrice: false),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MarketMetric(label: '背包剩餘', value: '$maximumQuantity'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MarketMetric(
                  label: '品項總值',
                  value: '${currentQuantity * currentPrice}',
                  showCoinIcon: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAdjusterRow({
    required String label,
    required int value,
    required IconData icon,
    Color? iconColor,
    required VoidCallback onMinus,
    required VoidCallback onPlus,
    required VoidCallback onValueTap,
  }) {
    return _MarketStepper(
      label: label,
      value: value,
      icon: icon,
      iconColor: iconColor,
      onMinus: onMinus,
      onPlus: onPlus,
      onValueTap: onValueTap,
    );
  }

  Widget _buildSubmitButton() {
    final bool enabled =
        _selectedQuantities.isNotEmpty && !_isSubmitting && !_isReleasing;

    return _PrimaryMarketButton(
      label: '確認出售 ${_selectedQuantities.length} 種商品',
      icon: Icons.upload_rounded,
      onTap: enabled ? _submitSale : null,
      isLoading: _isSubmitting,
    );
  }
}

class _PurchaseStallDialog extends StatefulWidget {
  final String stallId;

  const _PurchaseStallDialog({required this.stallId});

  @override
  State<_PurchaseStallDialog> createState() => _PurchaseStallDialogState();
}

class _PurchaseStallDialogState extends State<_PurchaseStallDialog> {
  final RadioService _radioService = RadioService();

  String? _selectedItemId;
  int _purchaseQuantity = 1;
  bool _isSubmitting = false;
  bool _isCancelling = false;

  final Map<String, CraftedArtifact> _artifactByInventoryKey = {};
  final Set<String> _artifactLookupAttempted = <String>{};

  Timer? _kickTimer;
  DateTime? _expiresAt;
  Stream<DocumentSnapshot>? _stallStream; // 🌟 新增：快取 Stream

  @override
  void initState() {
    super.initState();
    _initStream();

    // 🌟 新增：每秒檢查是否過期，過期直接踢出
    _kickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_expiresAt != null && DateTime.now().isAfter(_expiresAt!)) {
        _kickTimer?.cancel();
        if (mounted) {
          final messenger = ScaffoldMessenger.of(context);
          Navigator.of(context).pop(); // 強制關閉對話框
          messenger
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  '攤位營業時間已結束，已離開攤位。',
                  style: TextStyle(
                    color: AppColors.titleText,
                    fontFamily: 'monospace',
                  ),
                ),
                backgroundColor: AppColors.cardBackground,
              ),
            );
        }
      }
    });
  }

  void _initStream() {
    _stallStream = FirebaseFirestore.instance
        .collection('marketplace')
        .doc(widget.stallId)
        .snapshots();
  }

  @override
  void dispose() {
    _kickTimer?.cancel(); // 🌟 記得釋放資源
    unawaited(_radioService.disposeStudioAudio());
    super.dispose();
  }

  Future<void> _ensureArtifactNames(Iterable<String> inventoryKeys) async {
    final targets = inventoryKeys
        .where((key) => key.startsWith(CollectableRef.inventoryPrefix))
        .where((key) => !_artifactLookupAttempted.contains(key))
        .toList(growable: false);

    if (targets.isEmpty) return;

    _artifactLookupAttempted.addAll(targets);

    try {
      final loaded = await _loadMarketArtifacts(_radioService, targets);
      if (!mounted || loaded.isEmpty) return;
      setState(() {
        _artifactByInventoryKey.addAll(loaded);
      });
    } catch (e) {
      debugPrint('[Marketplace] buyer artifact lookup failed: $e');
    }
  }

  Future<void> _showVinylInfo(String itemId) async {
    final ref = CollectableRef.parse(itemId);
    if (!ref.isArtifactBacked || ref.craftType != 'vinyl') return;

    await showDialog<void>(
      context: context,
      builder: (_) => _MarketVinylInfoDialog(
        inventoryKey: itemId,
        radioService: _radioService,
        initialArtifact: _artifactByInventoryKey[itemId],
      ),
    );

    await _radioService.stopMusicPlayback(stopVoices: true);
  }

  Future<void> _showBrewInfo(String itemId) async {
    final ref = CollectableRef.parse(itemId);
    if (!ref.isArtifactBacked || ref.craftType != 'brew') return;

    await showDialog<void>(
      context: context,
      builder: (_) => _MarketBrewInfoDialog(
        inventoryKey: itemId,
        radioService: _radioService,
        initialArtifact: _artifactByInventoryKey[itemId],
      ),
    );
  }

  Future<void> _showCollectableInfo(String itemId) async {
    if (_isVinylCollectable(itemId)) {
      await _showVinylInfo(itemId);
      return;
    }
    if (_isBrewCollectable(itemId)) {
      await _showBrewInfo(itemId);
    }
  }

  void _selectItem(String itemId, int currentStock) {
    if (currentStock <= 0) return;
    setState(() {
      _selectedItemId = itemId;
      _purchaseQuantity = 1;
    });
  }

  void _changeQuantity(int delta, int maxStock) {
    if (_selectedItemId == null) return;
    final next = (_purchaseQuantity + delta).clamp(1, maxStock);
    if (next == _purchaseQuantity) return;
    setState(() {
      _purchaseQuantity = next;
    });
  }

  Future<void> _editPurchaseQuantity(int maxStock) async {
    if (_selectedItemId == null || _isSubmitting || maxStock < 1) return;

    String inputValue = '$_purchaseQuantity';

    final enteredValue = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: const Text(
            '輸入購買數量',
            style: TextStyle(
              color: AppColors.titleText,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: TextFormField(
            initialValue: inputValue,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
            decoration: InputDecoration(
              hintText: '1 - $maxStock',
              hintStyle: TextStyle(color: AppColors.bodyText.withOpacity(0.5)),
              enabledBorder: OutlineInputBorder(
                borderSide: BorderSide(
                  color: AppColors.primaryBlue.withOpacity(0.4),
                ),
              ),
              focusedBorder: const OutlineInputBorder(
                borderSide: BorderSide(
                  color: AppColors.primaryBlue,
                  width: 1.5,
                ),
              ),
            ),
            onChanged: (value) => inputValue = value,
            onFieldSubmitted: (value) {
              final parsed = int.tryParse(value);
              if (parsed != null) {
                Navigator.of(dialogContext).pop(parsed);
              }
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(
                '取消',
                style: TextStyle(color: AppColors.bodyText),
              ),
            ),
            TextButton(
              onPressed: () {
                final parsed = int.tryParse(inputValue);
                if (parsed != null) {
                  Navigator.of(dialogContext).pop(parsed);
                }
              },
              child: const Text(
                '確認',
                style: TextStyle(color: AppColors.primaryBlue),
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || enteredValue == null) return;

    setState(() {
      _purchaseQuantity = enteredValue.clamp(1, maxStock);
    });
  }

  String _purchaseErrorMessage(Object error) {
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    return raw.isEmpty ? '購買失敗，請稍後再試。' : raw;
  }

  Future<void> _submitPurchase(int unitPrice) async {
    if (_selectedItemId == null || _isSubmitting) return;

    setState(() => _isSubmitting = true);

    try {
      await MarketService.buyItem(
        widget.stallId,
        _selectedItemId!,
        _purchaseQuantity,
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '成功購買 $_purchaseQuantity 份物品',
            style: const TextStyle(fontFamily: 'monospace'),
          ),
          backgroundColor: AppColors.primaryBlue,
        ),
      );

      setState(() => _isSubmitting = false);
      // 購買後不清空選擇，讓玩家可以繼續買，但 StreamBuilder 會自動更新庫存上限
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _purchaseErrorMessage(e),
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: AppColors.cardBackground,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _cancelOwnStall() async {
    if (_isSubmitting || _isCancelling) return;

    setState(() => _isCancelling = true);

    try {
      await MarketService.cancelSelling(widget.stallId);

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;

      setState(() => _isCancelling = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '取消擺攤失敗：${_purchaseErrorMessage(e)}',
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: AppColors.cardBackground,
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final double usableHeight =
        media.size.height - media.padding.vertical - media.viewInsets.bottom;

    return Dialog(
      backgroundColor: AppColors.backgroundDark,
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(
          color: AppColors.primaryBlue.withOpacity(0.48),
          width: 1.4,
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 740),
        child: SizedBox(
          width: double.maxFinite,
          height: usableHeight * 0.88,
          child: StreamBuilder<DocumentSnapshot>(
            stream: _stallStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting &&
                  !snapshot.hasData) {
                return const Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryBlue,
                    strokeWidth: 2,
                  ),
                );
              }

              if (!snapshot.hasData || !snapshot.data!.exists) {
                return _buildErrorState('STALL_NOT_FOUND');
              }

              final data = snapshot.data!.data() as Map<String, dynamic>;
              final status = data['status'] as String? ?? 'empty';
              final sellerId = data['sellerId'] as String?;
              final sellerName = data['sellerName'] as String? ?? '未知賣家';

              _expiresAt = (data['expiresAt'] as Timestamp?)?.toDate();

              if (status != 'selling' ||
                  (_expiresAt != null &&
                      !_expiresAt!.isAfter(DateTime.now()))) {
                return _buildErrorState('STALL_CLOSED_OR_SETTLING');
              }

              if (status != 'selling') {
                return _buildErrorState('STALL_CLOSED_OR_EXPIRED');
              }

              final rawItems = data['items'];
              if (rawItems is! Map || rawItems.isEmpty) {
                return _buildErrorState('NO_ITEMS_AVAILABLE');
              }

              final itemsMap = Map<String, dynamic>.from(rawItems);
              unawaited(_ensureArtifactNames(itemsMap.keys));

              final currentUserId = AppData.stationUser?.uid;
              final isMyStall = sellerId == currentUserId;

              return Column(
                children: [
                  _DialogHeader(
                    icon: Icons.storefront_rounded,
                    title: '第 ${widget.stallId} 號攤位',
                    subtitle: '賣家：$sellerName',
                    onClose: () => Navigator.pop(context),
                    isBusy: _isSubmitting || _isCancelling,
                    trailingAction: isMyStall
                        ? TextButton.icon(
                            onPressed: _isSubmitting || _isCancelling
                                ? null
                                : _cancelOwnStall,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.accentPink,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              minimumSize: const Size(0, 38),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(
                              Icons.stop_circle_outlined,
                              size: 16,
                            ),
                            label: const Text(
                              '取消擺攤',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        : null,
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final double checkoutMaxHeight =
                            (constraints.maxHeight * 0.44)
                                .clamp(152.0, 248.0)
                                .toDouble();

                        return Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                              child: _SectionHeader(
                                icon: Icons.shopping_bag_rounded,
                                title: '商品陳列',
                                trailing: '${itemsMap.length} 種',
                              ),
                            ),
                            Expanded(child: _buildItemsList(itemsMap)),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: checkoutMaxHeight,
                              ),
                              child: _buildCheckoutPanel(itemsMap, isMyStall),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildErrorState(String message) {
    String displayMessage = '此攤位目前無法交易';
    if (message == 'STALL_NOT_FOUND') {
      displayMessage = '找不到這個攤位';
    } else if (message == 'STALL_CLOSED_OR_SETTLING' ||
        message == 'STALL_CLOSED_OR_EXPIRED') {
      displayMessage = '攤位已收攤或正在結算';
    } else if (message == 'NO_ITEMS_AVAILABLE') {
      displayMessage = '攤位目前沒有可購買商品';
    }

    return Column(
      children: [
        _DialogHeader(
          icon: Icons.storefront_rounded,
          title: '攤位暫停營業',
          subtitle: displayMessage,
          onClose: () => Navigator.pop(context),
        ),
        Expanded(
          child: _MarketEmptyState(
            icon: Icons.storefront_rounded,
            title: displayMessage,
            message: '請關閉視窗後選擇其他攤位。',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
          child: _PrimaryMarketButton(
            label: '返回市集',
            icon: Icons.close_rounded,
            onTap: () => Navigator.pop(context),
          ),
        ),
      ],
    );
  }

  Widget _buildItemsList(Map<String, dynamic> itemsMap) {
    final entries = itemsMap.entries.toList();

    return ListView.separated(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final itemId = entries[index].key;
        final itemData = entries[index].value as Map<String, dynamic>;

        final stock = (itemData['stock'] as num?)?.toInt() ?? 0;
        final price = (itemData['price'] as num?)?.toInt() ?? 0;

        final itemDef = _marketDisplayDef(itemId, _artifactByInventoryKey);
        final bool isSelected = _selectedItemId == itemId;
        final bool isOutOfStock = stock <= 0;

        return Material(
          color: AppColors.backgroundDark.withOpacity(0),
          child: InkWell(
            onTap: isOutOfStock ? null : () => _selectItem(itemId, stock),
            borderRadius: BorderRadius.circular(4),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.cardBackground.withOpacity(
                  isOutOfStock ? 0.28 : 0.58,
                ),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: isSelected
                      ? AppColors.primaryBlue
                      : AppColors.primaryBlue.withOpacity(
                          isOutOfStock ? 0.12 : 0.28,
                        ),
                  width: isSelected ? 1.6 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundDark.withOpacity(0.68),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: AppColors.primaryBlue.withOpacity(0.22),
                      ),
                    ),
                    child: itemDef.imagePath.isNotEmpty && !isOutOfStock
                        ? Image.asset(
                            itemDef.imagePath,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) {
                              return Icon(
                                Icons.category_rounded,
                                color: AppColors.primaryBlue.withOpacity(0.52),
                              );
                            },
                          )
                        : Icon(
                            Icons.category_rounded,
                            color: AppColors.primaryBlue.withOpacity(
                              isOutOfStock ? 0.22 : 0.62,
                            ),
                          ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          itemDef.nameZh,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isOutOfStock
                                ? AppColors.bodyText.withOpacity(0.52)
                                : AppColors.titleText,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          isOutOfStock ? '已售罄' : '庫存 $stock',
                          style: TextStyle(
                            color: AppColors.bodyText.withOpacity(
                              isOutOfStock ? 0.42 : 0.72,
                            ),
                            fontFamily: 'monospace',
                            fontSize: 9,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_hasMarketArtifactInfo(itemId)) ...[
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: IconButton(
                        tooltip: '製品資訊',
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _showCollectableInfo(itemId),
                        icon: const Icon(
                          Icons.info_outline_rounded,
                          color: AppColors.primaryBlue,
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ] else
                    const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 62),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundDark.withOpacity(0.66),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: AppColors.primaryBlue.withOpacity(0.26),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.monetization_on_rounded,
                          color: Colors.amber,
                          size: 13,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            '$price',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isOutOfStock
                                  ? AppColors.bodyText.withOpacity(0.42)
                                  : AppColors.titleText,
                              fontFamily: 'monospace',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCheckoutPanel(Map<String, dynamic> itemsMap, bool isMyStall) {
    if (_selectedItemId == null) {
      return Container(
        width: double.infinity,
        color: AppColors.cardBackground,
        padding: const EdgeInsets.all(14),
        child: const _MarketEmptyState(
          icon: Icons.touch_app_rounded,
          title: '尚未選擇商品',
          message: '請先從上方目錄選擇商品。',
        ),
      );
    }

    final itemData = itemsMap[_selectedItemId] as Map<String, dynamic>?;
    if (itemData == null) return const SizedBox.shrink();

    final stock = (itemData['stock'] as num?)?.toInt() ?? 0;
    final unitPrice = (itemData['price'] as num?)?.toInt() ?? 0;

    if (_purchaseQuantity > stock) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() => _purchaseQuantity = stock > 0 ? stock : 1);
        }
      });
    }

    final totalCost = _purchaseQuantity * unitPrice;
    final itemDef = _marketDisplayDef(
      _selectedItemId!,
      _artifactByInventoryKey,
    );

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        border: Border(
          top: BorderSide(color: AppColors.primaryBlue.withOpacity(0.18)),
        ),
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(
              icon: Icons.receipt_long_rounded,
              title: itemDef.nameZh,
              trailing: '庫存 $stock',
            ),
            const SizedBox(height: 10),
            _MarketStepper(
              label: '購買數量',
              value: _purchaseQuantity,
              icon: Icons.shopping_bag_rounded,
              onMinus: isMyStall ? null : () => _changeQuantity(-1, stock),
              onPlus: isMyStall ? null : () => _changeQuantity(1, stock),
              onValueTap: isMyStall ? null : () => _editPurchaseQuantity(stock),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MarketMetric(
                    label: '單價',
                    value: '$unitPrice',
                    showCoinIcon: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _MarketMetric(
                    label: '總花費',
                    value: '$totalCost',
                    showCoinIcon: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _PrimaryMarketButton(
              label: isMyStall ? '無法購買自己的商品' : '確認購買',
              icon: isMyStall
                  ? Icons.lock_outline_rounded
                  : Icons.shopping_cart_checkout_rounded,
              onTap: isMyStall ? null : () => _submitPurchase(unitPrice),
              isLoading: _isSubmitting,
            ),
          ],
        ),
      ),
    );
  }
}

class _MarketVinylInfoDialog extends StatefulWidget {
  final String inventoryKey;
  final RadioService radioService;
  final CraftedArtifact? initialArtifact;

  const _MarketVinylInfoDialog({
    required this.inventoryKey,
    required this.radioService,
    this.initialArtifact,
  });

  @override
  State<_MarketVinylInfoDialog> createState() => _MarketVinylInfoDialogState();
}

class _MarketVinylInfoDialogState extends State<_MarketVinylInfoDialog> {
  CraftedArtifact? _artifact;
  bool _isLoading = true;
  bool _isPlaying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _artifact = widget.initialArtifact;
    if (_artifact != null) {
      _isLoading = false;
    } else {
      _loadArtifact();
    }
  }

  @override
  void dispose() {
    unawaited(widget.radioService.stopMusicPlayback(stopVoices: true));
    super.dispose();
  }

  Future<void> _loadArtifact() async {
    final ref = CollectableRef.parse(widget.inventoryKey);
    if (!ref.isArtifactBacked || ref.artifactId == null) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = '找不到這張黑膠的製品 ID。';
      });
      return;
    }

    try {
      final artifact = await widget.radioService.getArtifact(ref.artifactId!);
      if (!mounted) return;
      setState(() {
        _artifact = artifact;
        _isLoading = false;
        _error = artifact == null ? '目前無法取得這張黑膠的製品資料。' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = '讀取製品資料失敗：$e';
      });
    }
  }

  Future<void> _togglePreview() async {
    final artifact = _artifact;
    if (artifact == null) return;

    if (_isPlaying) {
      await widget.radioService.stopMusicPlayback(stopVoices: true);
      if (mounted) setState(() => _isPlaying = false);
      return;
    }

    setState(() => _isPlaying = true);

    try {
      final started = await widget.radioService.playMusicData(
        artifact.craftData,
        confirmInstrumentDownload: (instruments) =>
            showStudioInstrumentDownloadDialog(context, instruments),
        onCompleted: () {
          if (mounted) {
            setState(() => _isPlaying = false);
          }
        },
      );
      if (!started && mounted) {
        setState(() => _isPlaying = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isPlaying = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('試聽失敗：$e'),
            backgroundColor: AppColors.cardBackground,
          ),
        );
    }
  }

  String _dateText(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}.'
        '${local.month.toString().padLeft(2, '0')}.'
        '${local.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final artifact = _artifact;
    final vinylImage = InventoryDictionary.get('[item]mini_vinyl').imagePath;
    final brewImage = 'assets/img/collections/collectable/wine_bottle.png';

    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.primaryBlue.withOpacity(0.35)),
      ),
      titlePadding: const EdgeInsets.fromLTRB(18, 16, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      title: Row(
        children: [
          const Icon(
            Icons.album_rounded,
            color: AppColors.primaryBlue,
            size: 22,
          ),
          const SizedBox(width: 9),
          const Expanded(
            child: Text(
              '黑膠唱片資訊',
              style: TextStyle(
                color: AppColors.titleText,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.close_rounded,
              color: AppColors.bodyText,
              size: 20,
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: _isLoading
            ? const SizedBox(
                height: 180,
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryBlue,
                    strokeWidth: 2,
                  ),
                ),
              )
            : _error != null
            ? SizedBox(
                height: 150,
                child: _MarketEmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: '製品資料無法讀取',
                  message: _error!,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 82,
                        height: 82,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.backgroundDark.withOpacity(0.7),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.primaryBlue.withOpacity(0.25),
                          ),
                        ),
                        child: vinylImage.isNotEmpty
                            ? Image.asset(
                                vinylImage,
                                fit: BoxFit.contain,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.album_rounded,
                                  color: AppColors.primaryBlue,
                                  size: 42,
                                ),
                              )
                            : const Icon(
                                Icons.album_rounded,
                                color: AppColors.primaryBlue,
                                size: 42,
                              ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              artifact!.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.titleText,
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _MarketArtifactMetaRow(
                              label: '製作者',
                              value: artifact.creatorName,
                            ),
                            _MarketArtifactMetaRow(
                              label: '製作站點',
                              value: artifact.stationName.isNotEmpty
                                  ? artifact.stationName
                                  : artifact.stationId,
                            ),
                            _MarketArtifactMetaRow(
                              label: '製作日期',
                              value: _dateText(artifact.createdAt),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _togglePreview,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryBlue,
                        side: BorderSide(
                          color: AppColors.primaryBlue.withOpacity(0.65),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: Icon(
                        _isPlaying
                            ? Icons.stop_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(_isPlaying ? '停止試聽' : '試聽'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _MarketBrewInfoDialog extends StatefulWidget {
  final String inventoryKey;
  final RadioService radioService;
  final CraftedArtifact? initialArtifact;

  const _MarketBrewInfoDialog({
    required this.inventoryKey,
    required this.radioService,
    this.initialArtifact,
  });

  @override
  State<_MarketBrewInfoDialog> createState() => _MarketBrewInfoDialogState();
}

class _MarketBrewInfoDialogState extends State<_MarketBrewInfoDialog> {
  CraftedArtifact? _artifact;
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _artifact = widget.initialArtifact;
    if (_artifact != null) {
      _isLoading = false;
    } else {
      _loadArtifact();
    }
  }

  Future<void> _loadArtifact() async {
    final ref = CollectableRef.parse(widget.inventoryKey);
    if (!ref.isArtifactBacked ||
        ref.craftType != 'brew' ||
        ref.artifactId == null) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = '找不到這支酒的製品 ID。';
      });
      return;
    }

    try {
      final artifact = await widget.radioService.getArtifact(ref.artifactId!);
      if (!mounted) return;
      setState(() {
        _artifact = artifact;
        _isLoading = false;
        _error = artifact == null ? '目前無法取得這支酒的製品資料。' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = '讀取製品資料失敗：$e';
      });
    }
  }

  String _dateText(DateTime value) {
    final local = value.toLocal();
    return '${local.year.toString().padLeft(4, '0')}.'
        '${local.month.toString().padLeft(2, '0')}.'
        '${local.day.toString().padLeft(2, '0')}';
  }

  String _sealedAgeText(DateTime createdAt) {
    final days = DateTime.now().difference(createdAt).inDays.clamp(0, 1 << 30);
    if (days < 365) return '$days 日';
    final years = days ~/ 365;
    final remainingDays = days % 365;
    return '$years年$remainingDays日';
  }

  int _intData(CraftedArtifact artifact, String key) {
    final value = artifact.craftData[key];
    return value is num ? value.toInt() : 0;
  }

  String _dominantName(CraftedArtifact artifact) {
    return switch (artifact.craftData['dominantAttribute']?.toString()) {
      'sweetness' => '甜',
      'aroma' => '香',
      'acidity' => '酸',
      'body' => '醇',
      'tannin' => '澀',
      _ => '未知',
    };
  }

  Color? _wineColor(CraftedArtifact artifact) {
    final raw = artifact.craftData['colorHex']?.toString().trim() ?? '';
    if (raw.isEmpty) return null;

    var hex = raw.toUpperCase();
    if (hex.startsWith('#')) {
      hex = hex.substring(1);
    } else if (hex.startsWith('0X')) {
      hex = hex.substring(2);
    }

    if (hex.length == 6) hex = 'FF$hex';
    if (hex.length != 8) return null;

    final value = int.tryParse(hex, radix: 16);
    return value == null ? null : Color(value);
  }

  String _wineColorHex(CraftedArtifact artifact) {
    final raw = artifact.craftData['colorHex']?.toString().trim();
    if (raw == null || raw.isEmpty) return '未知';
    return raw.toUpperCase();
  }

  Widget _attributeChip(String label, int value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withOpacity(0.64),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.22)),
      ),
      child: Text(
        '$label $value',
        style: const TextStyle(
          color: AppColors.titleText,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          fontFamily: 'monospace',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final artifact = _artifact;
    final wineColor = artifact == null ? null : _wineColor(artifact);
    const brewImage = 'assets/img/collections/collectable/wine_bottle.png';

    return AlertDialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: AppColors.primaryBlue.withOpacity(0.35)),
      ),
      titlePadding: const EdgeInsets.fromLTRB(18, 16, 8, 0),
      contentPadding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      title: Row(
        children: [
          const Icon(
            Icons.wine_bar_rounded,
            color: AppColors.primaryBlue,
            size: 22,
          ),
          const SizedBox(width: 9),
          const Expanded(
            child: Text(
              '釀造酒資訊',
              style: TextStyle(
                color: AppColors.titleText,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(
              Icons.close_rounded,
              color: AppColors.bodyText,
              size: 20,
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 390),
        child: _isLoading
            ? const SizedBox(
                height: 220,
                child: Center(
                  child: CircularProgressIndicator(
                    color: AppColors.primaryBlue,
                    strokeWidth: 2,
                  ),
                ),
              )
            : _error != null
            ? SizedBox(
                height: 150,
                child: _MarketEmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: '製品資料無法讀取',
                  message: _error!,
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 82,
                          height: 82,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.backgroundDark.withOpacity(0.7),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: (wineColor ?? AppColors.primaryBlue)
                                  .withOpacity(0.42),
                            ),
                          ),
                          child: Image.asset(
                            brewImage,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.wine_bar_rounded,
                              color: AppColors.primaryBlue,
                              size: 42,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                artifact!.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.titleText,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 10),
                              _MarketArtifactMetaRow(
                                label: '釀造者',
                                value: artifact.creatorName,
                              ),
                              _MarketArtifactMetaRow(
                                label: '釀造站點',
                                value: artifact.stationName.isNotEmpty
                                    ? artifact.stationName
                                    : artifact.stationId,
                              ),
                              _MarketArtifactMetaRow(
                                label: '釀造日期',
                                value: _dateText(artifact.createdAt),
                              ),
                              _MarketArtifactMetaRow(
                                label: '封存時間',
                                value: _sealedAgeText(artifact.createdAt),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundDark.withOpacity(0.52),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: AppColors.primaryBlue.withOpacity(0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '酒液資料',
                            style: TextStyle(
                              color: AppColors.titleText,
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color:
                                      wineColor ??
                                      AppColors.bodyText.withOpacity(0.24),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.24),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 5),
                          _MarketArtifactMetaRow(
                            label: '濃烈度',
                            value: '${_intData(artifact, 'intensity')}',
                          ),
                          _MarketArtifactMetaRow(
                            label: '釀造時間',
                            value: '${_intData(artifact, 'brewHours')} 小時',
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 7,
                            runSpacing: 7,
                            children: [
                              _attributeChip(
                                '甜',
                                _intData(artifact, 'sweetness'),
                              ),
                              _attributeChip('香', _intData(artifact, 'aroma')),
                              _attributeChip(
                                '酸',
                                _intData(artifact, 'acidity'),
                              ),
                              _attributeChip('醇', _intData(artifact, 'body')),
                              _attributeChip('澀', _intData(artifact, 'tannin')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _MarketArtifactMetaRow extends StatelessWidget {
  final String label;
  final String value;

  const _MarketArtifactMetaRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 58,
            child: Text(
              '$label：',
              style: TextStyle(
                color: AppColors.bodyText.withOpacity(0.7),
                fontSize: 11,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? '未知' : value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
