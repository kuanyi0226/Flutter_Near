import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/badge_service.dart';
import '../../services/init_content_cache_service.dart';

const String _badgeInfoRemoteConfigKey = 'badge_info';

class BadgeWallPage extends StatefulWidget {
  final List<String> badges;

  const BadgeWallPage({super.key, this.badges = const <String>[]});

  @override
  State<BadgeWallPage> createState() => _BadgeWallPageState();
}

class _BadgeWallPageState extends State<BadgeWallPage> {
  late List<String> _badges;
  List<BadgeInfo> _badgeInfos = const <BadgeInfo>[];
  bool _isLoadingInfo = true;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _badges = List<String>.of(widget.badges);
    _loadBadgeInfo();
  }

  Future<void> _loadBadgeInfo() async {
    final cached = await InitContentCacheService.readLatest(
      InitContentCacheService.badgeInfoDataset,
    );
    final raw =
        (cached ??
                FirebaseRemoteConfig.instance.getString(
                  _badgeInfoRemoteConfigKey,
                ))
            .trim();
    final infos = BadgeInfo.fromRemoteConfig(raw);
    if (!mounted) return;
    setState(() {
      _badgeInfos = infos;
      _isLoadingInfo = false;
    });
  }

  Future<void> _toggleBadge(_BadgeRecord record) async {
    final uid = AppData.stationUser?.uid;
    if (uid == null || uid.isEmpty || _isUpdating) return;

    setState(() => _isUpdating = true);
    try {
      final userRef = FirebaseFirestore.instance.collection('users').doc(uid);
      final updatedBadges = await FirebaseFirestore.instance.runTransaction((
        transaction,
      ) async {
        final snapshot = await transaction.get(userRef);
        final data = snapshot.data();
        final currentBadges = _readBadgeStrings(data?['badges']);
        final targetIndex = currentBadges.indexWhere(
          (value) => _stripSelected(value) == record.rawId,
        );

        if (targetIndex < 0) return currentBadges;

        final targetIsSelected = currentBadges[targetIndex].startsWith(
          '[selected]',
        );
        final nextBadges = currentBadges.asMap().entries.map((entry) {
          final rawId = _stripSelected(entry.value);
          if (targetIsSelected) {
            return entry.key == targetIndex ? record.rawId : entry.value;
          }
          return rawId == record.rawId ? '[selected]$rawId' : rawId;
        }).toList();
        transaction.update(userRef, {'badges': nextBadges});
        return nextBadges;
      });

      if (!mounted) return;
      setState(() => _badges = updatedBadges);
      final isSelected = updatedBadges.any(
        (value) => value == '[selected]${record.rawId}',
      );
      _showMessage(isSelected ? '已佩戴「${record.info.nameZh}」' : '已卸下徽章');
    } catch (error) {
      _showMessage('徽章狀態更新失敗：$error');
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  void _showBadgeInfo(_BadgeRecord record) {
    showDialog<void>(
      context: context,
      barrierColor: const Color(0xD905080F),
      builder: (dialogContext) {
        final screenHeight = MediaQuery.sizeOf(dialogContext).height;
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 28,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 420,
              maxHeight: screenHeight * .82,
            ),
            child: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1A2B42), Color(0xFF1D1D2A)],
                ),
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: const Color(0x99E5C477)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x664D94FF),
                    blurRadius: 28,
                    spreadRadius: 1,
                    offset: Offset(0, 10),
                  ),
                  BoxShadow(
                    color: Color(0xAA05070D),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: -58,
                    right: -46,
                    child: IgnorePointer(
                      child: Container(
                        width: 170,
                        height: 170,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0x1FE5C477),
                            width: 18,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const Text(
                              '徽章資訊',
                              style: TextStyle(
                                color: Color(0xFFE5C477),
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
                              tooltip: '關閉',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.close_rounded,
                                color: AppColors.bodyText,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        _buildBadgeInfoImage(record),
                        const SizedBox(height: 18),
                        Text(
                          record.info.nameZh,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.titleText,
                            fontSize: 25,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1,
                          ),
                        ),
                        if (record.info.nameEn.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            record.info.nameEn,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Color(0xFFB8C5D8),
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .8,
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        Container(
                          height: 1,
                          width: double.infinity,
                          color: const Color(0x33E5C477),
                        ),
                        const SizedBox(height: 18),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Row(
                            children: [
                              const Text(
                                '獲得時間',
                                style: TextStyle(
                                  color: AppColors.titleText,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const Spacer(),
                              if (record.isSelected)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0x2EE5C477),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: const Color(0x99E5C477),
                                    ),
                                  ),
                                  child: const Text(
                                    '佩戴中',
                                    style: TextStyle(
                                      color: Color(0xFFE5C477),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 3),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x330A111F),
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(color: const Color(0x1F9EB3D0)),
                          ),
                          child: Text(
                            _BadgeCard._formatDate(record.awardedDate),
                            style: const TextStyle(
                              color: Color(0xFFD8E2F0),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            record.info.description.isEmpty
                                ? '這枚徽章的資料尚未補完。'
                                : record.info.description,
                            style: const TextStyle(
                              color: AppColors.bodyText,
                              height: 1.6,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            label: const Text('關閉徽章檔案'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFE5C477),
                              side: const BorderSide(color: Color(0x99E5C477)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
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

  Widget _buildBadgeInfoImage(_BadgeRecord record) {
    return FutureBuilder<String?>(
      future: BadgeService.imageUrl(record.badgeId),
      builder: (context, snapshot) {
        final url = snapshot.data;
        final child = snapshot.connectionState == ConnectionState.waiting
            ? const SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(
                  color: Color(0xFFE5C477),
                  strokeWidth: 2,
                ),
              )
            : url == null || url.isEmpty
            ? const Icon(
                Icons.military_tech_rounded,
                color: Color(0xFFE5C477),
                size: 74,
              )
            : CachedNetworkImage(
                imageUrl: url,
                cacheManager: BadgeImageCacheManager.instance,
                fit: BoxFit.contain,
                width: 132,
                height: 132,
                placeholder: (_, _) => const SizedBox.square(
                  dimension: 28,
                  child: CircularProgressIndicator(
                    color: Color(0xFFE5C477),
                    strokeWidth: 2,
                  ),
                ),
                errorWidget: (_, _, _) => const Icon(
                  Icons.military_tech_rounded,
                  color: Color(0xFFE5C477),
                  size: 74,
                ),
              );

        return Container(
          width: 168,
          height: 168,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0x660A111F),
            border: Border.all(color: const Color(0xB3E5C477), width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x4DE5C477),
                blurRadius: 24,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Center(child: child),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final infoById = <String, BadgeInfo>{
      for (final info in _badgeInfos) info.id: info,
    };
    final records = _badges
        .map((value) => _BadgeRecord.tryParse(value, infoById))
        .whereType<_BadgeRecord>()
        .toList(growable: false);

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          '徽章牆',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.titleText),
      ),
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _buildHeader(records.length)),
              if (_isLoadingInfo)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(
                      color: AppColors.primaryBlue,
                    ),
                  ),
                )
              else if (records.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyBadgeState(),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final record = records[index];
                      return _BadgeCard(
                        record: record,
                        imageUrl: BadgeService.imageUrl(record.badgeId),
                        onTap: () => _toggleBadge(record),
                        onInfo: () => _showBadgeInfo(record),
                      );
                    }, childCount: records.length),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 14,
                          childAspectRatio: 0.64,
                        ),
                  ),
                ),
            ],
          ),
          if (_isUpdating)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black26,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.cardBackground,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const CircularProgressIndicator(
                      color: AppColors.primaryBlue,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeader(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF263E62), AppColors.cardBackground],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: AppColors.primaryBlue.withValues(alpha: 0.45),
          ),
          boxShadow: const [
            BoxShadow(
              color: AppColors.glowShadow,
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.backgroundDark.withValues(alpha: 0.7),
                border: Border.all(
                  color: AppColors.primaryBlue.withValues(alpha: 0.75),
                ),
              ),
              child: const Icon(
                Icons.military_tech_rounded,
                color: Color(0xFFE5C477),
                size: 30,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '倖存者榮譽記錄',
                    style: TextStyle(
                      color: AppColors.titleText,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '已收集 $count 枚徽章 · 點擊徽章即可佩戴或卸下',
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 12,
                      height: 1.35,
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

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  static List<String> _readBadgeStrings(dynamic value) {
    if (value is! List) return <String>[];
    return value.whereType<String>().toList();
  }

  static String _stripSelected(String value) {
    return value.startsWith('[selected]')
        ? value.substring('[selected]'.length)
        : value;
  }
}

class _BadgeRecord {
  final String rawId;
  final String badgeId;
  final String awardedDate;
  final bool isSelected;
  final BadgeInfo info;

  const _BadgeRecord({
    required this.rawId,
    required this.badgeId,
    required this.awardedDate,
    required this.isSelected,
    required this.info,
  });

  static _BadgeRecord? tryParse(
    String rawValue,
    Map<String, BadgeInfo> infoById,
  ) {
    final isSelected = rawValue.startsWith('[selected]');
    final normalized = isSelected
        ? rawValue.substring('[selected]'.length)
        : rawValue;
    final match = RegExp(r'^(.+)_(\d{8})$').firstMatch(normalized);
    if (match == null) return null;

    final badgeId = match.group(1)!;
    final info =
        infoById[badgeId] ??
        BadgeInfo(id: badgeId, nameZh: badgeId, nameEn: '', description: '');
    return _BadgeRecord(
      rawId: normalized,
      badgeId: badgeId,
      awardedDate: match.group(2)!,
      isSelected: isSelected,
      info: info,
    );
  }
}

class _BadgeCard extends StatelessWidget {
  final _BadgeRecord record;
  final Future<String?> imageUrl;
  final VoidCallback onTap;
  final VoidCallback onInfo;

  const _BadgeCard({
    required this.record,
    required this.imageUrl,
    required this.onTap,
    required this.onInfo,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.cardBackground,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(7, 7, 7, 8),
          child: Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: FutureBuilder<String?>(
                        future: imageUrl,
                        builder: (context, snapshot) {
                          final url = snapshot.data;
                          if (url == null || url.isEmpty) {
                            return const _BadgeImageFallback();
                          }
                          return CachedNetworkImage(
                            imageUrl: url,
                            cacheManager: BadgeImageCacheManager.instance,
                            fit: BoxFit.contain,
                            placeholder: (_, _) =>
                                const _BadgeImageFallback(isLoading: true),
                            errorWidget: (_, _, _) =>
                                const _BadgeImageFallback(),
                          );
                        },
                      ),
                    ),
                    Positioned(
                      top: -8,
                      right: -8,
                      child: IconButton(
                        tooltip: '查看徽章資訊',
                        onPressed: onInfo,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        icon: const Icon(
                          Icons.info_outline_rounded,
                          color: AppColors.bodyText,
                          size: 17,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                record.info.nameZh,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                '${_formatDate(record.awardedDate)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.bodyText, fontSize: 10),
              ),
              const SizedBox(height: 4),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: record.isSelected
                      ? const Color(0xFFE5C477).withValues(alpha: 0.18)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: record.isSelected
                        ? const Color(0xFFE5C477)
                        : Colors.transparent,
                  ),
                ),
                child: Text(
                  record.isSelected ? '佩戴中' : '點擊佩戴',
                  style: TextStyle(
                    color: record.isSelected
                        ? const Color(0xFFE5C477)
                        : AppColors.bodyText,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDate(String value) {
    if (value.length != 8) return value;
    return '${value.substring(0, 4)}/${value.substring(4, 6)}/${value.substring(6)}';
  }
}

class _BadgeImageFallback extends StatelessWidget {
  final bool isLoading;

  const _BadgeImageFallback({this.isLoading = false});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: isLoading
          ? const CircularProgressIndicator(
              color: AppColors.primaryBlue,
              strokeWidth: 2,
            )
          : Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.backgroundDark,
                border: Border.all(
                  color: AppColors.primaryBlue.withValues(alpha: 0.6),
                ),
              ),
              child: const Icon(
                Icons.military_tech_rounded,
                color: Color(0xFFE5C477),
                size: 34,
              ),
            ),
    );
  }
}

class _EmptyBadgeState extends StatelessWidget {
  const _EmptyBadgeState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Text(
              '徽章牆目前還是空白的',
              style: TextStyle(
                color: AppColors.titleText,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 6),
            Text(
              '獲得的徽章會在這裡留下記錄。',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.bodyText, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
