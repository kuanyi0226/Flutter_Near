// lib/screens/drawer/guardian_page.dart

import 'dart:async';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../materials/guardian_info.dart';
import '../../materials/inventory_dictionary.dart';

class GuardianPage extends StatefulWidget {
  const GuardianPage({super.key});

  @override
  State<GuardianPage> createState() => _GuardianPageState();
}

class _GuardianPageState extends State<GuardianPage> {
  static const Duration _tokenInterval = Duration(hours: 24);
  static const String _selectedPrefix = '[selected]';

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isClaiming = false;

  List<String> _ownedGuardianIds = <String>[];
  String? _equippedGuardianId;
  int? _selectedIndex;

  DateTime? _nextTokenAt;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _loadGuardianList();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _equippedGuardianId != null) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  DocumentReference<Map<String, dynamic>>? get _guardianListRef {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return null;

    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('guardian')
        .doc('guardian_list');
  }

  Future<void> _loadGuardianList() async {
    final ref = _guardianListRef;
    if (ref == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final snapshot = await ref.get();
      final data = snapshot.data() ?? const <String, dynamic>{};
      final storedIds = List<String>.from(
        data['guardian_ids'] as List? ?? const <String>[],
      );

      String? equippedId;
      final ownedIds = <String>[];

      for (final rawId in storedIds) {
        if (rawId.startsWith(_selectedPrefix)) {
          final id = rawId.substring(_selectedPrefix.length);
          if (id.isNotEmpty) {
            equippedId ??= id;
            ownedIds.add(id);
          }
        } else if (rawId.isNotEmpty) {
          ownedIds.add(rawId);
        }
      }

      final uniqueIds = ownedIds.toSet().toList(growable: true);
      final nextTokenTimestamp = data['next_token_at'] as Timestamp?;

      _syncGuardianIdsToAppData(storedIds); // Update AppData

      if (!mounted) return;
      setState(() {
        _ownedGuardianIds = uniqueIds;
        _equippedGuardianId = uniqueIds.contains(equippedId)
            ? equippedId
            : null;
        _nextTokenAt = nextTokenTimestamp?.toDate();
        _selectedIndex = uniqueIds.isEmpty ? null : 0;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMessage('載入守護神失敗：$error');
    }
  }

  GuardianInfo? get _selectedGuardian {
    final index = _selectedIndex;
    if (index == null || index < 0 || index >= _ownedGuardianIds.length) {
      return null;
    }
    return GuardianDictionary.get(_ownedGuardianIds[index]);
  }

  bool get _canClaimToken {
    if (_equippedGuardianId == null) return false;

    // 尚未建立共用計時器時，代表可以立即領取第一次信物。
    final nextTokenAt = _nextTokenAt;
    return nextTokenAt == null || !DateTime.now().isBefore(nextTokenAt);
  }

  String get _tokenCountdownText {
    if (_equippedGuardianId == null) return '尚未邀請守護神陪伴';
    if (_nextTokenAt == null) return '信物已生成';

    var remaining = _nextTokenAt!.difference(DateTime.now());
    if (remaining.isNegative) remaining = Duration.zero;

    if (remaining == Duration.zero) return '信物已生成';

    final hours = remaining.inHours;
    final minutes = remaining.inMinutes.remainder(60);
    final seconds = remaining.inSeconds.remainder(60);

    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  List<String> _serializedGuardianIds({String? selectedId}) {
    return _ownedGuardianIds
        .map((id) {
          return id == selectedId ? '$_selectedPrefix$id' : id;
        })
        .toList(growable: false);
  }

  Future<void> _equipGuardian(String guardianId) async {
    if (_isSaving || _equippedGuardianId == guardianId) return;

    final ref = _guardianListRef;
    if (ref == null) return;

    final updatedGuardianIds = _serializedGuardianIds(selectedId: guardianId);

    setState(() => _isSaving = true);

    try {
      await ref.set({
        'guardian_ids': updatedGuardianIds,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _syncGuardianIdsToAppData(updatedGuardianIds);

      if (!mounted) return;
      setState(() {
        _equippedGuardianId = guardianId;
      });

      _showMessage('已邀請 ${GuardianDictionary.get(guardianId).nameZh}');
    } catch (error) {
      _showMessage('裝備失敗：$error');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // Update AppData.stationUser.guardianIds
  void _syncGuardianIdsToAppData(List<String> guardianIds) {
    final currentUser = AppData.stationUser;
    if (currentUser == null) return;

    AppData.stationUser = currentUser.copyWith(
      guardianIds: List<String>.unmodifiable(guardianIds),
    );
  }

  Future<void> _unequipGuardian() async {
    if (_isSaving || _equippedGuardianId == null) return;

    final ref = _guardianListRef;
    if (ref == null) return;

    final updatedGuardianIds = _serializedGuardianIds();

    setState(() => _isSaving = true);

    try {
      await ref.set({
        'guardian_ids': updatedGuardianIds,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      _syncGuardianIdsToAppData(updatedGuardianIds);

      if (!mounted) return;
      setState(() {
        _equippedGuardianId = null;
      });

      _showMessage('守護神已暫別');
    } catch (error) {
      _showMessage('卸下失敗：$error');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _claimToken() async {
    if (_isClaiming || !_canClaimToken) return;

    final uid = AppData.stationUser?.uid;
    final guardianId = _equippedGuardianId;
    final guardianRef = _guardianListRef;

    if (uid == null || guardianId == null || guardianRef == null) return;

    final userRef = FirebaseFirestore.instance.collection('users').doc(uid);
    final tokenItemId = '[item]guardian_token_$guardianId';
    final nextTokenAt = DateTime.now().add(_tokenInterval);

    setState(() => _isClaiming = true);

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final userSnapshot = await transaction.get(userRef);
        final guardianSnapshot = await transaction.get(guardianRef);

        if (!userSnapshot.exists || !guardianSnapshot.exists) {
          throw Exception('守護神資料不存在');
        }

        final guardianData =
            guardianSnapshot.data() ?? const <String, dynamic>{};
        final storedIds = List<String>.from(
          guardianData['guardian_ids'] as List? ?? const <String>[],
        );
        final storedSelected = storedIds
            .where((id) => id.startsWith(_selectedPrefix))
            .map((id) => id.substring(_selectedPrefix.length))
            .cast<String?>()
            .firstWhere(
              (id) => id != null && id.isNotEmpty,
              orElse: () => null,
            );

        if (storedSelected != guardianId) {
          throw Exception('目前陪伴的守護神已變更');
        }

        final storedNextAt = (guardianData['next_token_at'] as Timestamp?)
            ?.toDate();

        // next_token_at 尚未建立時，允許立即領取第一次信物。
        if (storedNextAt != null && DateTime.now().isBefore(storedNextAt)) {
          throw Exception('信物尚未生成');
        }

        final inventory = Map<String, dynamic>.from(
          userSnapshot.data()?['inventory'] as Map? ??
              const <String, dynamic>{},
        );
        inventory[tokenItemId] =
            ((inventory[tokenItemId] as num?)?.toInt() ?? 0) + 1;

        transaction.set(userRef, {
          'inventory': inventory,
        }, SetOptions(merge: true));

        transaction.set(guardianRef, {
          'next_token_at': Timestamp.fromDate(nextTokenAt),
          'token_guardian_id': guardianId,
          'last_token_claimed_at': FieldValue.serverTimestamp(),
          'updated_at': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });

      if (!mounted) return;
      setState(() => _nextTokenAt = nextTokenAt);

      final tokenDef = InventoryDictionary.get(tokenItemId);
      _showMessage('已領取 ${tokenDef.nameZh}');
    } catch (error) {
      _showMessage(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isClaiming = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted || message.trim().isEmpty) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: const TextStyle(
              color: AppColors.titleText,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.cardBackground,
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.primaryBlue.withOpacity(0.35)),
          ),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _openCatalog() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const GuardianCatalogPage()),
    );
  }

  Future<void> _openBlessingHistory() {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const GuardianBlessingHistoryPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.titleText),
        title: const Text(
          '守護神',
          style: TextStyle(
            color: AppColors.titleText,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: '守護神工具列',
            color: AppColors.cardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            icon: const Icon(
              Icons.more_horiz_rounded,
              color: Color(0xFFD7B56D),
            ),
            onSelected: (value) {
              switch (value) {
                case 'catalog':
                  _openCatalog();
                case 'blessings':
                  _openBlessingHistory();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem<String>(
                value: 'catalog',
                child: Row(
                  children: [
                    Icon(Icons.grid_view_rounded, color: Color(0xFFD7B56D)),
                    SizedBox(width: 10),
                    Text('圖鑑', style: TextStyle(color: AppColors.titleText)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'blessings',
                child: Row(
                  children: [
                    Icon(
                      Icons.volunteer_activism_rounded,
                      color: Color(0xFFD7B56D),
                    ),
                    SizedBox(width: 10),
                    Text('收到的祝福', style: TextStyle(color: AppColors.titleText)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.primaryBlue),
            )
          : Column(
              children: [
                _buildTokenClaimPanel(),
                Expanded(
                  flex: 5,
                  child: Container(
                    margin: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.cardBackground,
                      border: Border.all(
                        color: AppColors.primaryBlue.withOpacity(0.15),
                      ),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [
                        BoxShadow(
                          color: AppColors.softShadow,
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: _buildGuardianGrid(),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32, vertical: 4),
                  child: Divider(color: Colors.white10),
                ),
                Expanded(flex: 4, child: _buildDetailPanel()),
              ],
            ),
    );
  }

  Widget _buildTokenClaimPanel() {
    final equippedId = _equippedGuardianId;
    final equippedGuardian = equippedId == null
        ? null
        : GuardianDictionary.get(equippedId);
    final tokenDef = equippedId == null
        ? null
        : InventoryDictionary.get('[item]guardian_token_$equippedId');

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.backgroundDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: tokenDef == null || tokenDef.imagePath.isEmpty
                ? const Icon(
                    Icons.temple_buddhist_rounded,
                    color: AppColors.primaryBlue,
                  )
                : Image.asset(
                    tokenDef.imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.broken_image_rounded,
                      color: AppColors.bodyText,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  equippedGuardian == null
                      ? '尚未裝備守護神'
                      : '${equippedGuardian.nameZh}的信物',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _tokenCountdownText,
                  style: TextStyle(
                    color: _canClaimToken
                        ? const Color(0xFFD7B56D)
                        : AppColors.bodyText,
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton.icon(
            onPressed: _canClaimToken && !_isClaiming ? _claimToken : null,
            icon: _isClaiming
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.backgroundDark,
                    ),
                  )
                : const Icon(Icons.redeem_rounded, size: 16),
            label: const Text(
              '領取',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryBlue,
              foregroundColor: AppColors.backgroundDark,
              disabledBackgroundColor: Colors.white12,
              disabledForegroundColor: Colors.white38,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuardianGrid() {
    const totalSlots = 25;

    return GridView.builder(
      physics: const BouncingScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: totalSlots,
      itemBuilder: (context, index) {
        final hasGuardian = index < _ownedGuardianIds.length;
        final isSelected = index == _selectedIndex;

        return GestureDetector(
          onTap: hasGuardian
              ? () => setState(() => _selectedIndex = index)
              : null,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.backgroundDark,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? AppColors.primaryBlue : Colors.white10,
                width: isSelected ? 2.5 : 1,
              ),
              boxShadow: isSelected
                  ? const [
                      BoxShadow(
                        color: AppColors.glowShadow,
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: hasGuardian
                ? _GuardianStaticPreview(
                    guardian: GuardianDictionary.get(_ownedGuardianIds[index]),
                    equipped: _equippedGuardianId == _ownedGuardianIds[index],
                  )
                : null,
          ),
        );
      },
    );
  }

  Widget _buildDetailPanel() {
    final guardian = _selectedGuardian;
    if (guardian == null) {
      return Center(
        child: Text(
          _ownedGuardianIds.isEmpty ? '尚未擁有守護神' : '未選擇守護神',
          style: TextStyle(
            color: AppColors.bodyText.withOpacity(0.55),
            fontSize: 16,
          ),
        ),
      );
    }

    final isEquipped = _equippedGuardianId == guardian.id;

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        children: [
          Container(
            width: 118,
            height: 138,
            decoration: BoxDecoration(
              color: AppColors.backgroundDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isEquipped ? const Color(0xFFD7B56D) : Colors.white10,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Image.asset(
                guardian.imagePath,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.broken_image_rounded,
                  color: AppColors.bodyText,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    guardian.nameEn,
                    maxLines: 1,
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  guardian.nameZh,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Text(
                      guardian.description,
                      style: const TextStyle(
                        color: AppColors.bodyText,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _isSaving
                          ? null
                          : isEquipped
                          ? _unequipGuardian
                          : () => _equipGuardian(guardian.id),
                      icon: Icon(
                        isEquipped
                            ? Icons.link_off_rounded
                            : Icons.auto_awesome_rounded,
                        size: 16,
                      ),
                      label: Text(
                        isEquipped ? '暫別' : '邀請陪伴',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isEquipped
                            ? AppColors.accentPink
                            : AppColors.primaryBlue,
                        foregroundColor: AppColors.backgroundDark,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    if (isEquipped)
                      const Chip(
                        avatar: Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: Color(0xFFD7B56D),
                        ),
                        label: Text('陪伴中'),
                        backgroundColor: AppColors.backgroundDark,
                        labelStyle: TextStyle(
                          color: Color(0xFFD7B56D),
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GuardianStaticPreview extends StatelessWidget {
  const _GuardianStaticPreview({
    required this.guardian,
    required this.equipped,
  });

  final GuardianInfo guardian;
  final bool equipped;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Padding(
          padding: const EdgeInsets.all(5),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: _StaticFirstFrameAsset(
              assetPath: guardian.imagePath,
              fit: BoxFit.contain,
            ),
          ),
        ),
        if (equipped)
          const Positioned(
            right: 4,
            top: 4,
            child: Icon(
              Icons.check_circle_rounded,
              size: 17,
              color: Color(0xFFD7B56D),
            ),
          ),
      ],
    );
  }
}

class GuardianCatalogPage extends StatelessWidget {
  const GuardianCatalogPage({super.key});

  @override
  Widget build(BuildContext context) {
    final guardians = GuardianDictionary.guardians.values.toList(
      growable: false,
    );

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        iconTheme: const IconThemeData(color: AppColors.titleText),
        title: const Text(
          '守護神圖鑑',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(20),
        physics: const BouncingScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.78,
        ),
        itemCount: guardians.length,
        itemBuilder: (context, index) {
          final guardian = guardians[index];

          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.cardBackground,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: AppColors.primaryBlue.withOpacity(0.22),
              ),
            ),
            child: Column(
              children: [
                Expanded(
                  child: _StaticFirstFrameAsset(
                    assetPath: guardian.imagePath,
                    fit: BoxFit.contain,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  guardian.nameZh,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class GuardianBlessingHistoryPage extends StatefulWidget {
  const GuardianBlessingHistoryPage({super.key});

  @override
  State<GuardianBlessingHistoryPage> createState() =>
      _GuardianBlessingHistoryPageState();
}

class _GuardianBlessingHistoryPageState
    extends State<GuardianBlessingHistoryPage> {
  late Future<List<_GuardianBlessingHistoryEntry>> _future;

  @override
  void initState() {
    super.initState();
    _future = _loadHistory();
  }

  Future<List<_GuardianBlessingHistoryEntry>> _loadHistory() async {
    final uid = AppData.stationUser?.uid;
    if (uid == null) return const [];

    // Only one Firestore document read whenever this page is opened/refreshed.
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('history')
        .doc('blessing_history')
        .get();
    final raw = snapshot.data()?['blessings'];
    if (raw is! List) return const [];

    final entries = <_GuardianBlessingHistoryEntry>[];
    for (final value in raw) {
      if (value is Map) {
        entries.add(
          _GuardianBlessingHistoryEntry.fromMap(
            Map<String, dynamic>.from(value),
          ),
        );
      }
    }
    entries.sort((a, b) => b.claimedAt.compareTo(a.claimedAt));
    return entries;
  }

  Future<void> _refresh() async {
    final next = _loadHistory();
    setState(() => _future = next);
    await next;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        iconTheme: const IconThemeData(color: AppColors.titleText),
        title: const Text(
          '收到的祝福',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: FutureBuilder<List<_GuardianBlessingHistoryEntry>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: AppColors.primaryBlue),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_rounded,
                      color: AppColors.bodyText,
                      size: 42,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '載入祝福失敗：${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.bodyText),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _refresh,
                      child: const Text('重新讀取'),
                    ),
                  ],
                ),
              ),
            );
          }

          final entries = snapshot.data ?? const [];
          if (entries.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: const [
                  SizedBox(height: 180),
                  Icon(
                    Icons.volunteer_activism_outlined,
                    color: AppColors.bodyText,
                    size: 46,
                  ),
                  SizedBox(height: 12),
                  Center(
                    child: Text(
                      '尚未收到守護神祝福',
                      style: TextStyle(color: AppColors.bodyText),
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, index) =>
                  _BlessingHistoryCard(entry: entries[index]),
            ),
          );
        },
      ),
    );
  }
}

class _GuardianBlessingHistoryEntry {
  final String messageId;
  final String guardianId;
  final String tokenItemId;
  final String blessingText;
  final String senderName;
  final String stationId;
  final DateTime claimedAt;

  const _GuardianBlessingHistoryEntry({
    required this.messageId,
    required this.guardianId,
    required this.tokenItemId,
    required this.blessingText,
    required this.senderName,
    required this.stationId,
    required this.claimedAt,
  });

  String get guardianName {
    try {
      return GuardianDictionary.get(guardianId).nameZh;
    } catch (_) {
      return '守護神';
    }
  }

  factory _GuardianBlessingHistoryEntry.fromMap(Map<String, dynamic> map) {
    final timestamp = map['claimedAt'];
    return _GuardianBlessingHistoryEntry(
      messageId: map['messageId'] as String? ?? '',
      guardianId: map['guardianId'] as String? ?? '',
      tokenItemId: map['tokenItemId'] as String? ?? '',
      blessingText: map['blessingText'] as String? ?? '',
      senderName: map['senderName'] as String? ?? '過客',
      stationId: map['stationId'] as String? ?? '',
      claimedAt: timestamp is Timestamp
          ? timestamp.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

class _BlessingHistoryCard extends StatelessWidget {
  final _GuardianBlessingHistoryEntry entry;

  const _BlessingHistoryCard({required this.entry});

  @override
  Widget build(BuildContext context) {
    final token = InventoryDictionary.get(entry.tokenItemId);
    final date = entry.claimedAt;
    final dateLabel =
        '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x44D7B56D)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 62,
            height: 62,
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: AppColors.backgroundDark,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white10),
            ),
            child: token.imagePath.isEmpty
                ? const Icon(Icons.redeem_rounded, color: Color(0xFFD7B56D))
                : Image.asset(
                    token.imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.redeem_rounded,
                      color: Color(0xFFD7B56D),
                    ),
                  ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.guardianName}的祝福',
                  style: const TextStyle(
                    color: Color(0xFFD7B56D),
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '來自 ${entry.senderName}',
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 9),
                Text(
                  entry.blessingText,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 14,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  dateLabel,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StaticFirstFrameAsset extends StatefulWidget {
  const _StaticFirstFrameAsset({required this.assetPath, required this.fit});

  final String assetPath;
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
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();

      if (!mounted) {
        frame.image.dispose();
        return;
      }

      setState(() => _image = frame.image);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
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
      return const Center(
        child: Icon(Icons.broken_image_rounded, color: AppColors.bodyText),
      );
    }

    final image = _image;
    if (image == null) {
      return const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.primaryBlue,
          ),
        ),
      );
    }

    return RawImage(
      image: image,
      fit: widget.fit,
      filterQuality: FilterQuality.medium,
    );
  }
}
