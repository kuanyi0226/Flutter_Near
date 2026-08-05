import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'civilization_echo/civilization_echo_characters.dart';
import 'civilization_echo/civilization_echo_game_page.dart';
import 'civilization_echo/civilization_echo_models.dart';
import 'civilization_echo/civilization_echo_service.dart';
import '../classes/station.dart';
import '../materials/app_colors.dart';
import '../materials/app_data.dart';
import '../materials/guardian_info.dart';
import '../materials/inventory_dictionary.dart';
import 'regional_event_game_page.dart';
import 'regional_event_models.dart';
import 'regional_event_service.dart';

class RegionalEventPage extends StatefulWidget {
  final Station station;

  const RegionalEventPage({super.key, required this.station});

  @override
  State<RegionalEventPage> createState() => _RegionalEventPageState();
}

class _RegionalEventPageState extends State<RegionalEventPage> {
  late final RegionalEventService _service;
  late final CivilizationEchoService _civilizationEchoService;
  late Future<RegionalEventOverview> _overviewFuture;
  CivilizationEchoDailyStatus _civilizationStatus =
      const CivilizationEchoDailyStatus(completedCount: 0);
  bool _loadingCivilizationStatus = true;

  @override
  void initState() {
    super.initState();
    _service = RegionalEventService(stationId: widget.station.id);
    _civilizationEchoService = CivilizationEchoService(
      stationId: widget.station.id,
    );
    _overviewFuture = _service.loadOverview();
    _loadCivilizationStatus();
  }

  Future<void> _loadCivilizationStatus() async {
    try {
      final overview = await _overviewFuture;
      final status = await _civilizationEchoService.loadDailyStatus(
        dateKey: overview.dateKey,
      );
      if (!mounted) return;
      setState(() {
        _civilizationStatus = status;
        _loadingCivilizationStatus = false;
      });
    } on RegionalEventException catch (error) {
      if (!mounted) return;
      setState(() => _loadingCivilizationStatus = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  void _refresh() {
    setState(() {
      _overviewFuture = _service.loadOverview(force: true);
      _loadingCivilizationStatus = true;
    });
    _loadCivilizationStatus();
  }

  Future<bool> _startEvent(
    RegionalEventOverview overview,
    RegionalEventInstance event,
  ) async {
    final definition =
        RegionalEventCatalog.definitionFor(event.templateId) ??
        RegionalEventCatalog.bastet;
    final dailyLocked = overview.isParticipationLocked(definition);
    if (event.status != RegionalEventStatus.active) {
      return false;
    }
    if (dailyLocked) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('今天已完成一次區域事件，明天再回應新的訊號。')));
      }
      return false;
    }
    try {
      await _service.beginEvent(event);
      if (!mounted) return false;
      final result = await Navigator.of(context)
          .push<RegionalEventCompletionResult>(
            MaterialPageRoute(
              builder: (_) => RegionalEventGamePage(
                event: event,
                service: _service,
                stationName: widget.station.nameZh,
              ),
            ),
          );
      if (result == null) {
        _service.releaseLocalAttempt(event.eventId);
      }
      if (!mounted) return result != null;
      if (result != null) {
        _refresh();
      }
      return result != null;
    } on RegionalEventException catch (error) {
      if (!mounted) return false;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
      return false;
    }
  }

  Future<void> _openEventDetails(
    RegionalEventOverview overview,
    RegionalEventInstance event,
  ) async {
    final definition =
        RegionalEventCatalog.definitionFor(event.templateId) ??
        RegionalEventCatalog.bastet;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _RegionalEventDetailPage(
          overview: overview,
          event: event,
          definition: definition,
          onStart: () => _startEvent(overview, event),
          onStory: () => _showStory(definition),
        ),
      ),
    );
  }

  Future<void> _showStory(RegionalEventDefinition definition) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: const Color(0xFF1C1A19),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480, maxHeight: 620),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  definition.storyTitle,
                  style: const TextStyle(
                    color: Color(0xFFE3C581),
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                for (final section in definition.story) ...[
                  Text(
                    section.title,
                    style: const TextStyle(
                      color: Color(0xFFD8BC7C),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    section.body,
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      height: 1.65,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const Divider(color: Colors.white12),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('收起紀錄'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openEventShop(RegionalEventOverview overview) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _RegionalEventShopPage(
          initialOverview: overview,
          service: _service,
          onOverviewChanged: (updated) {
            if (!mounted) return;
            setState(() {
              _overviewFuture = Future.value(updated);
            });
          },
        ),
      ),
    );
  }

  Future<void> _startCivilizationEcho(RegionalEventOverview overview) async {
    if (_civilizationStatus.remainingCount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('今天的三次文明回響都已完成，明天再回應新的文明訊號。')),
      );
      return;
    }

    var selectedCharacterId = AppData.stationUser?.civilizationEchoCharacter;
    if (selectedCharacterId == null) {
      selectedCharacterId = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _CivilizationCharacterSelectionDialog(
          service: _civilizationEchoService,
          isChanging: false,
        ),
      );
      if (selectedCharacterId == null || !mounted) return;
    }
    var character = CivilizationEchoCharacterCatalog.tryById(
      selectedCharacterId,
    );
    if (character == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已保存的文明角色資料無效，請重新登入後再試。')));
      return;
    }
    final dungeon = _civilizationEchoService.assignedDungeon;
    final materialNames = dungeon.dropTables.values
        .expand((table) => table.entries)
        .map((entry) => InventoryDictionary.get(entry.itemId).nameZh)
        .toSet()
        .take(10)
        .join(' · ');

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: AppColors.cardBackground,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: AspectRatio(
                    aspectRatio: 2.2,
                    child: Image.asset(
                      dungeon.backgroundAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: AppColors.backgroundDark,
                        child: Center(
                          child: Icon(
                            Icons.forest_rounded,
                            color: AppColors.primaryBlue,
                            size: 42,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  dungeon.name,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  dungeon.entryDescription,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '目前文明英靈：${character!.name}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF2E7CF),
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: () async {
                        final changedId = await showDialog<String>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => _CivilizationCharacterSelectionDialog(
                            service: _civilizationEchoService,
                            isChanging: true,
                            currentCharacterId: character!.id,
                          ),
                        );
                        if (changedId == null || !context.mounted) return;
                        final changedCharacter =
                            CivilizationEchoCharacterCatalog.tryById(changedId);
                        if (changedCharacter == null) return;
                        setSheetState(() => character = changedCharacter);
                      },
                      child: const Text('更換角色'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  '可能帶回',
                  style: TextStyle(
                    color: AppColors.accentPink,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  materialNames,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '今日剩餘 ${_civilizationStatus.remainingCount} / '
                  '$civilizationEchoDailyLimit 次。'
                  '只有成功通關並結算素材才會消耗一次。',
                  style: const TextStyle(
                    color: Color(0xFF84C8BF),
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  '左右移動　·　淨化　·　觀察危險前兆',
                  style: TextStyle(color: AppColors.primaryBlue, fontSize: 12),
                ),
                const SizedBox(height: 8),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context, true),
                    label: const Text('進入文明回響'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final run = _civilizationEchoService.createRun(
        dateKey: overview.dateKey,
        dailyStatus: _civilizationStatus,
        selectedCharacterId: character!.id,
        dungeon: dungeon,
      );
      final result = await Navigator.of(context).push<CivilizationEchoResult>(
        MaterialPageRoute(
          builder: (_) => CivilizationEchoGamePage(
            run: run,
            service: _civilizationEchoService,
          ),
        ),
      );

      if (result != null && mounted) {
        _refresh();
      }
    } on RegionalEventException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('區域事件'),
            Text(
              widget.station.nameZh,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
            ),
          ],
        ),
        actions: [
          FutureBuilder<RegionalEventOverview>(
            future: _overviewFuture,
            builder: (context, snapshot) {
              return IconButton(
                tooltip: '事件商店',
                onPressed: snapshot.hasData
                    ? () => _openEventShop(snapshot.data!)
                    : null,
                icon: const Icon(Icons.storefront_rounded),
              );
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: FutureBuilder<RegionalEventOverview>(
        future: _overviewFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return _ErrorState(
              message: snapshot.error.toString(),
              onRetry: _refresh,
            );
          }
          final overview = snapshot.data!;
          final events = overview.availableEvents;
          return RefreshIndicator(
            onRefresh: () async {
              _refresh();
              await _overviewFuture;
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
              children: [
                _ModeStatusCard(
                  icon: Icons.hub_rounded,
                  title: '今日回應狀態',
                  message:
                      '${overview.dailyCompleted ? '區域異常已完成 1 / 1 次' : '區域異常剩餘 1 / 1 次'}'
                      '　·　文明回響剩餘 '
                      '${_civilizationStatus.remainingCount} / '
                      '$civilizationEchoDailyLimit 次',
                  color: const Color(0xFF76BFB7),
                ),
                const SizedBox(height: 18),
                _SectionHeader(
                  title: '目前站點事件',
                  subtitle: '${events.length + 1} 個可執行項目',
                  icon: Icons.sensors_rounded,
                ),
                const SizedBox(height: 10),
                for (final event in events) ...[
                  _EventListTile(
                    event: event,
                    overview: overview,
                    definition:
                        RegionalEventCatalog.definitionFor(event.templateId) ??
                        RegionalEventCatalog.bastet,
                    onTap: () => _openEventDetails(overview, event),
                  ),
                  const SizedBox(height: 12),
                ],
                _CivilizationEchoCard(
                  dungeon: _civilizationEchoService.assignedDungeon,
                  remaining: _civilizationStatus.remainingCount,
                  loading: _loadingCivilizationStatus,
                  onTap: () => _startCivilizationEcho(overview),
                ),
                const SizedBox(height: 12),
                if (events.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      '目前沒有區域異常；文明回響仍可進入。',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.bodyText, fontSize: 12),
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

class _CivilizationCharacterSelectionDialog extends StatefulWidget {
  static const String reheritageKeyId = '[item]key_of_reheritage';

  final CivilizationEchoService service;
  final bool isChanging;
  final String? currentCharacterId;

  const _CivilizationCharacterSelectionDialog({
    required this.service,
    required this.isChanging,
    this.currentCharacterId,
  });

  @override
  State<_CivilizationCharacterSelectionDialog> createState() =>
      _CivilizationCharacterSelectionDialogState();
}

class _CivilizationCharacterSelectionDialogState
    extends State<_CivilizationCharacterSelectionDialog> {
  String? _selectedId;
  String? _error;
  bool _saving = false;

  Future<void> _confirm() async {
    final selectedId = _selectedId;
    if (selectedId == null || _saving) return;

    final character = CivilizationEchoCharacterCatalog.byId(selectedId);
    final keyDefinition = InventoryDictionary.get(
      _CivilizationCharacterSelectionDialog.reheritageKeyId,
    );
    final isSameCharacter = selectedId == widget.currentCharacterId;

    if (widget.isChanging && isSameCharacter) {
      setState(() => _error = '目前使用的就是「${character.name}」，請選擇其他文明英靈。');
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: Text(
          widget.isChanging
              ? '更換為「${character.name}」？'
              : '選擇「${character.name}」？',
        ),
        content: Text(
          widget.isChanging
              ? '更換文明英靈將消耗 1 個「${keyDefinition.nameZh}」。確認後會立即扣除道具並套用新的投影。'
              : '首次映照文明英靈不需消耗道具。確認後會將「${character.name}」設為目前文明英靈。',
          style: const TextStyle(color: AppColors.bodyText, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('再想一下'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(widget.isChanging ? '確認更換' : '確認選擇'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      if (widget.isChanging) {
        await _changeCharacterWithKey(selectedId);
      } else {
        await widget.service.saveCharacterSelection(selectedId);
      }
      if (!mounted) return;
      Navigator.pop(context, selectedId);
    } on RegionalEventException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '角色資料儲存失敗，請檢查網路後再試。';
      });
    }
  }

  Future<void> _changeCharacterWithKey(String selectedId) async {
    final localUser = AppData.stationUser;
    if (localUser == null || localUser.uid.isEmpty) {
      throw const RegionalEventException('請重新登入後再更換文明角色。');
    }

    final userRef = FirebaseFirestore.instance
        .collection('users')
        .doc(localUser.uid);
    const keyId = _CivilizationCharacterSelectionDialog.reheritageKeyId;
    final keyName = InventoryDictionary.get(keyId).nameZh;

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(userRef);
        if (!snapshot.exists) {
          throw const RegionalEventException('找不到使用者資料。');
        }

        final data = snapshot.data()!;
        final storedCharacterId = data['civilization_echo_character'] is String
            ? data['civilization_echo_character'] as String
            : null;
        if (storedCharacterId == null) {
          throw const RegionalEventException('目前尚未選擇文明角色，請關閉視窗後重新免費選取。');
        }
        if (storedCharacterId == selectedId) {
          throw const RegionalEventException('不能更換成目前正在使用的文明英靈。');
        }

        final inventory = data['inventory'] is Map
            ? Map<String, dynamic>.from(data['inventory'] as Map)
            : <String, dynamic>{};
        final currentAmount = (inventory[keyId] as num?)?.toInt() ?? 0;
        if (currentAmount <= 0) {
          throw RegionalEventException('「$keyName」數量不足，無法更換文明英靈。');
        }

        if (currentAmount == 1) {
          inventory.remove(keyId);
        } else {
          inventory[keyId] = currentAmount - 1;
        }

        transaction.update(userRef, {
          'civilization_echo_character': selectedId,
          'inventory': inventory,
        });
      });

      final currentUser = AppData.stationUser;
      if (currentUser != null && currentUser.uid == localUser.uid) {
        AppData.stationUser = currentUser.copyWith(
          civilizationEchoCharacter: selectedId,
        );
      }
    } on FirebaseException catch (error) {
      throw RegionalEventException(
        error.code == 'permission-denied'
            ? '目前沒有更換文明英靈的權限。'
            : '更換角色失敗，請檢查網路後再試。',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final characters = CivilizationEchoCharacterCatalog.all.values.toList(
      growable: false,
    );
    final screen = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      backgroundColor: const Color(0xFF171922),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 820,
          maxHeight: screen.height * .9,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '選擇文明英靈投影',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFF2E7CF),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '暫不選擇',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              Text(
                widget.isChanging
                    ? '選擇新的文明英靈投影。更換成功時會消耗 1 個「${InventoryDictionary.get(_CivilizationCharacterSelectionDialog.reheritageKeyId).nameZh}」。'
                    : '光精靈正在召募能淨化站點周圍、修復星塵風暴影響地區的人。它依循不同文明世代傳承的淨化技藝，製作特殊的英靈投影，並映射在玩家身上。',
                style: TextStyle(
                  color: AppColors.bodyText,
                  height: 1.55,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final cardWidth = constraints.maxWidth >= 620
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final character in characters)
                        SizedBox(
                          width: cardWidth,
                          child: _CivilizationCharacterChoiceCard(
                            character: character,
                            selected: character.id == _selectedId,
                            current: character.id == widget.currentCharacterId,
                            onTap: _saving
                                ? null
                                : () => setState(
                                    () => _selectedId = character.id,
                                  ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFFFF8D82)),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _selectedId == null || _saving ? null : _confirm,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome_rounded),
                label: Text(
                  _saving
                      ? '正在保存角色…'
                      : widget.isChanging
                      ? '確認更換'
                      : '確認選擇',
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.isChanging ? '道具只會在角色更換成功時扣除。' : '選取後不得任意更換角色。',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.bodyText, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CivilizationCharacterChoiceCard extends StatelessWidget {
  final CivilizationCharacterDefinition character;
  final bool selected;
  final bool current;
  final VoidCallback? onTap;

  const _CivilizationCharacterChoiceCard({
    required this.character,
    required this.selected,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ritual = character.action(character.previewAction);
    return Material(
      color: selected ? const Color(0xFF25283A) : const Color(0xFF1D202A),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? const Color(0xFFD8B75F)
                  : const Color(0xFF414553),
              width: selected ? 2.2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.35,
                child: _CharacterSpritePreview(
                  assetPath: ritual.assetPath,
                  columns: ritual.columns,
                  fallbackColor: character.visualId == 'dawn_priest'
                      ? const Color(0xFFD8B75F)
                      : AppColors.accentPink,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      character.name,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (current) ...[
                    const Text(
                      '目前',
                      style: TextStyle(
                        color: Color(0xFF83C9C6),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFFD8B75F),
                    ),
                ],
              ),
              Text(
                character.subtitle,
                style: const TextStyle(
                  color: Color(0xFF83C9C6),
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              for (final skill in character.skills)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${skill.name}｜${skill.description}',
                    style: const TextStyle(
                      color: AppColors.bodyText,
                      height: 1.35,
                      fontSize: 11,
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

class _CharacterSpritePreview extends StatelessWidget {
  final String assetPath;
  final int columns;
  final Color fallbackColor;

  const _CharacterSpritePreview({
    required this.assetPath,
    required this.columns,
    required this.fallbackColor,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => ClipRect(
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: constraints.maxWidth * columns,
          maxWidth: constraints.maxWidth * columns,
          minHeight: constraints.maxHeight,
          maxHeight: constraints.maxHeight,
          child: Image.asset(
            assetPath,
            width: constraints.maxWidth * columns,
            height: constraints.maxHeight,
            fit: BoxFit.contain,
            alignment: Alignment.centerLeft,
            errorBuilder: (_, _, _) => ColoredBox(
              color: const Color(0xFF11131A),
              child: Center(
                child: Icon(
                  Icons.person_rounded,
                  size: 96,
                  color: fallbackColor.withValues(alpha: .72),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CivilizationEchoCard extends StatelessWidget {
  final CivilizationDungeonDefinition dungeon;
  final int remaining;
  final bool loading;
  final VoidCallback onTap;

  const _CivilizationEchoCard({
    required this.dungeon,
    required this.remaining,
    required this.loading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accentPink;
    final materialNames = dungeon.dropTables.values
        .expand((table) => table.entries)
        .map((entry) => InventoryDictionary.get(entry.itemId).nameZh)
        .toSet()
        .take(10)
        .join(' · ');
    final available = !loading && remaining > 0;

    return _SurfaceCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: available ? onTap : null,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _EventCategoryBadge(label: '文明回響', color: accent),
              const SizedBox(height: 9),
              Row(
                children: [
                  _InventoryAssetImage(
                    asset: dungeon.backgroundAsset,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    borderRadius: 14,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dungeon.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          materialNames,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: accent, fontSize: 11),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          loading
                              ? '正在讀取今日狀態'
                              : remaining > 0
                              ? '今日剩餘 $remaining / '
                                    '$civilizationEchoDailyLimit 次'
                              : '今日次數已完成',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: available ? accent : Colors.white38,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (loading)
                    const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      remaining > 0
                          ? Icons.arrow_forward_ios_rounded
                          : Icons.lock_rounded,
                      color: remaining > 0 ? accent : Colors.white30,
                      size: 17,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeStatusCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Color color;

  const _ModeStatusCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: color.withValues(alpha: .30)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 12,
                    height: 1.4,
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

class _RegionalEventDetailPage extends StatefulWidget {
  final RegionalEventOverview overview;
  final RegionalEventInstance event;
  final RegionalEventDefinition definition;
  final Future<bool> Function() onStart;
  final VoidCallback onStory;

  const _RegionalEventDetailPage({
    required this.overview,
    required this.event,
    required this.definition,
    required this.onStart,
    required this.onStory,
  });

  @override
  State<_RegionalEventDetailPage> createState() =>
      _RegionalEventDetailPageState();
}

class _RegionalEventDetailPageState extends State<_RegionalEventDetailPage> {
  bool _isStarting = false;

  Future<void> _start() async {
    if (_isStarting) return;
    setState(() => _isStarting = true);
    final completed = await widget.onStart();
    if (!mounted) return;
    setState(() => _isStarting = false);
    if (completed) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        title: Text(
          widget.definition.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _EventCatalogCard(
              event: widget.event,
              overview: widget.overview,
              definition: widget.definition,
              isStarting: _isStarting,
              onStart: _start,
              onStory: widget.onStory,
            ),
          ],
        ),
      ),
    );
  }
}

class _EventListTile extends StatelessWidget {
  final RegionalEventInstance event;
  final RegionalEventOverview overview;
  final RegionalEventDefinition definition;
  final VoidCallback onTap;

  const _EventListTile({
    required this.event,
    required this.overview,
    required this.definition,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final completedThisEvent =
        definition.participationMode ==
            RegionalEventParticipationMode.dailyOnce &&
        overview.isEventCompleted(event);
    final dailyLocked = overview.isParticipationLocked(definition);
    final stateLabel = completedThisEvent
        ? '今日已完成'
        : dailyLocked
        ? '今日已回應其他區域事件'
        : event.status == RegionalEventStatus.active
        ? '剩餘 ${_remainingLabel(event.endsAt)}'
        : '目前無法進入';
    return _SurfaceCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _EventCategoryBadge(
                label: '區域異常',
                color: Color(0xFF73C9C4),
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  _InventoryAssetImage(
                    asset: definition.backgroundAsset,
                    width: 72,
                    height: 72,
                    fit: BoxFit.cover,
                    borderRadius: 14,
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          definition.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          definition.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.bodyText,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          stateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: dailyLocked
                                ? const Color(0xFF9AA39F)
                                : const Color(0xFF73C9C4),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 17,
                    color: AppColors.bodyText,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _remainingLabel(DateTime endAt) {
    final remaining = endAt.difference(DateTime.now());
    if (remaining.isNegative) return '已結束';
    return '${remaining.inHours}時 ${remaining.inMinutes.remainder(60)}分';
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const _SectionHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFF202827),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFF6ACAC4), size: 20),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(color: AppColors.bodyText, fontSize: 11),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EventTag extends StatelessWidget {
  final String text;

  const _EventTag({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xCC171A19),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x335ACBC5)),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Color(0xFFB8D9D5), fontSize: 10),
      ),
    );
  }
}

class _EventCategoryBadge extends StatelessWidget {
  final String label;
  final Color color;

  const _EventCategoryBadge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .32)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _EventCatalogCard extends StatelessWidget {
  final RegionalEventInstance event;
  final RegionalEventOverview overview;
  final RegionalEventDefinition definition;
  final bool isStarting;
  final VoidCallback onStart;
  final VoidCallback onStory;

  const _EventCatalogCard({
    required this.event,
    required this.overview,
    required this.definition,
    required this.isStarting,
    required this.onStart,
    required this.onStory,
  });

  @override
  Widget build(BuildContext context) {
    final completedThisEvent =
        definition.participationMode ==
            RegionalEventParticipationMode.dailyOnce &&
        overview.isEventCompleted(event);
    final dailyLocked = overview.isParticipationLocked(definition);
    final guardian = GuardianDictionary.get(definition.guardianId);
    final state = overview.eventStates[event.eventId];
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: SizedBox(
              height: 154,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _InventoryAssetImage(
                    asset: definition.backgroundAsset,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.cover,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x22000000), Color(0xE9131413)],
                      ),
                    ),
                  ),
                  Positioned(left: 12, top: 11, child: _EventTag(text: '區域異常')),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          definition.title,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${guardian.nameZh} · ${definition.subtitle}',
                          style: const TextStyle(
                            color: Color(0xFFE0C17C),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            definition.description,
            style: const TextStyle(color: AppColors.bodyText, height: 1.45),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _EventTag(
                text:
                    definition.participationMode ==
                        RegionalEventParticipationMode.dailyOnce
                    ? '每日只能參與1次區域事件'
                    : '可重複參與',
              ),
              _EventTag(text: '剩餘 ${_remainingLabel(event.endsAt)}'),
              if (state != null && state.status == 'in_progress')
                const _EventTag(text: '未通關不計入每日次數'),
            ],
          ),
          const SizedBox(height: 12),
          _EventRewardLine(definition: definition),
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton.icon(
                onPressed: onStory,
                icon: const Icon(Icons.menu_book_outlined),
                label: const Text('事件紀錄'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: dailyLocked || isStarting ? null : onStart,
                  icon: isStarting
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          dailyLocked ? Icons.lock_clock : Icons.door_back_door,
                        ),
                  label: Text(
                    completedThisEvent
                        ? '今日已完成'
                        : dailyLocked
                        ? '今日次數已耗盡'
                        : '進入事件',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _remainingLabel(DateTime endAt) {
    final remaining = endAt.difference(DateTime.now());
    if (remaining.isNegative) return '已結束';
    return '${remaining.inHours}時 ${remaining.inMinutes.remainder(60)}分';
  }
}

class _EventRewardLine extends StatelessWidget {
  final RegionalEventDefinition definition;

  const _EventRewardLine({required this.definition});

  @override
  Widget build(BuildContext context) {
    final reward = RegionalEventCatalog.rewardFor(definition.templateId);
    final drop = reward.primaryDrop;
    return Row(
      children: [
        _InventoryAssetImage(
          asset: drop.asset,
          width: 45,
          height: 45,
          fit: BoxFit.cover,
          borderRadius: 13,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '獎勵：${reward.coinAmount} 枚站緣幣 · '
                '有機率獲得${drop.name}',
                style: const TextStyle(color: AppColors.bodyText, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RegionalEventShopPage extends StatefulWidget {
  final RegionalEventOverview initialOverview;
  final RegionalEventService service;
  final ValueChanged<RegionalEventOverview> onOverviewChanged;

  const _RegionalEventShopPage({
    required this.initialOverview,
    required this.service,
    required this.onOverviewChanged,
  });

  @override
  State<_RegionalEventShopPage> createState() => _RegionalEventShopPageState();
}

class _RegionalEventShopPageState extends State<_RegionalEventShopPage> {
  late RegionalEventOverview _overview;
  final Set<String> _busyItemIds = {};

  @override
  void initState() {
    super.initState();
    _overview = widget.initialOverview;
  }

  void _showBottomMessage(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: error
              ? const Color(0xFF7B3030)
              : const Color(0xFF243F3D),
        ),
      );
  }

  Future<void> _exchange(RegionalEventShopItemDefinition item) async {
    if (_busyItemIds.contains(item.shopItemId)) return;

    final costCount = _overview.inventoryCount(item.costItemId);

    if (costCount < item.costAmount) {
      final missing = item.costAmount - costCount;
      _showBottomMessage('${item.costName}不足，還缺 $missing 個。', error: true);
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF20262D),
        title: Text('兌換${item.rewardName}'),
        content: Text(
          '消耗 ${item.costAmount} 個${item.costName}，'
          '兌換 ${item.rewardAmount} 個${item.rewardName}？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('確認兌換'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _busyItemIds.add(item.shopItemId));

    try {
      final updated = await widget.service.exchangeShopItem(item);
      if (!mounted) return;

      setState(() {
        _overview = updated;
        _busyItemIds.remove(item.shopItemId);
      });

      widget.onOverviewChanged(updated);
      _showBottomMessage('${item.rewardName}已放入背包。');
    } on RegionalEventException catch (error) {
      if (!mounted) return;
      setState(() => _busyItemIds.remove(item.shopItemId));
      _showBottomMessage(error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busyItemIds.remove(item.shopItemId));
      _showBottomMessage('兌換失敗，請稍後再試。', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = RegionalEventCatalog.shopItems.toList(growable: false);

    return Scaffold(
      backgroundColor: const Color(0xFF17202A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF17202A),
        title: const Text('事件商店'),
      ),
      body: SafeArea(
        top: false,
        child: items.isEmpty
            ? const Center(
                child: Text(
                  '目前沒有可兌換的限定物品。',
                  style: TextStyle(color: AppColors.bodyText),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 28),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 7),
                itemBuilder: (context, index) {
                  final item = items[index];
                  final costCount = _overview.inventoryCount(item.costItemId);
                  final enough = costCount >= item.costAmount;
                  final busy = _busyItemIds.contains(item.shopItemId);

                  return _EventShopRow(
                    item: item,
                    costCount: costCount,
                    enough: enough,
                    busy: busy,
                    onTap: () => _exchange(item),
                  );
                },
              ),
      ),
    );
  }
}

class _EventShopRow extends StatelessWidget {
  final RegionalEventShopItemDefinition item;
  final int costCount;
  final bool enough;
  final bool busy;
  final VoidCallback onTap;

  const _EventShopRow({
    required this.item,
    required this.costCount,
    required this.enough,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final statusText = enough ? '可兌換' : '素材不足';

    final statusColor = enough
        ? const Color(0xFF74E03C)
        : const Color(0xFFE6A6A0);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(4),
        child: Ink(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF334050), Color(0xFF263341)],
            ),
            border: Border.all(
              color: enough ? const Color(0x99E9D9AE) : const Color(0x66596977),
              width: enough ? 1.5 : 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33000000),
                blurRadius: 5,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 86),
            child: Row(
              children: [
                Container(
                  width: 76,
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF31566A),
                    border: Border.all(color: const Color(0x667FC2D6)),
                  ),
                  child: Center(
                    child: _InventoryAssetImage(
                      asset: item.rewardAsset,
                      width: 58,
                      height: 58,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.rewardName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFFF2EEE4),
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            _InventoryAssetImage(
                              asset: item.costItem.imagePath,
                              width: 25,
                              height: 25,
                              borderRadius: 5,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '${item.costName}  $costCount / ${item.costAmount}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: enough
                                      ? const Color(0xFFD9E7DF)
                                      : const Color(0xFFFFB5AD),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(right: 11),
                  child: busy
                      ? const SizedBox.square(
                          dimension: 23,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        )
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              statusText,
                              style: TextStyle(
                                color: statusColor,
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              enough ? '點擊兌換' : '素材不足',
                              style: const TextStyle(
                                color: Color(0xFFBCC5CC),
                                fontSize: 10,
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
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.signal_wifi_connected_no_internet_4, size: 40),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('重新接收')),
          ],
        ),
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _SurfaceCard({
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: const Color(0xFF1E1C1B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: child,
    );
  }
}

class _InventoryAssetImage extends StatelessWidget {
  final String asset;
  final double width;
  final double height;
  final BoxFit fit;
  final double borderRadius;

  const _InventoryAssetImage({
    required this.asset,
    required this.width,
    required this.height,
    this.fit = BoxFit.contain,
    this.borderRadius = 0,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: width,
        height: height,
        child: Image.asset(
          asset,
          fit: fit,
          errorBuilder: (context, error, stackTrace) => ColoredBox(
            color: const Color(0xFF272422),
            child: const Center(
              child: Icon(
                Icons.image_not_supported_outlined,
                color: Color(0xFF756F68),
                size: 24,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
