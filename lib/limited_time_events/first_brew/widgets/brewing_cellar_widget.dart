import 'dart:async';

import 'package:flutter/material.dart';

import '../../../materials/app_colors.dart';
import '../../../materials/app_data.dart';
import '../first_brew_config.dart';
import '../first_brew_models.dart';
import '../first_brew_service.dart';
import 'brewing_recipe_page.dart';

class BrewingCellarWidget extends StatefulWidget {
  final FirstBrewService service;
  final String stationId;
  final String stationNameZh;

  const BrewingCellarWidget({
    super.key,
    required this.service,
    required this.stationId,
    required this.stationNameZh,
  });

  @override
  State<BrewingCellarWidget> createState() => _BrewingCellarWidgetState();
}

class _BrewingCellarWidgetState extends State<BrewingCellarWidget> {
  Timer? _clockTimer;
  StreamSubscription<FirstBrewCellarState>? _cellarSubscription;
  FirstBrewCellarState? _cellarState;
  Map<String, dynamic> _inventory = <String, dynamic>{};
  bool _loading = true;
  bool _inventoryLoaded = false;
  bool _cellarLoaded = false;
  String? _error;
  final Set<int> _claimingSlots = <int>{};

  String? get _uid => AppData.stationUser?.uid;
  String get _userName => AppData.stationUser?.userName ?? '過客';

  @override
  void initState() {
    super.initState();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _loadInitial();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _cellarSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadInitial() async {
    final uid = _uid;
    if (uid == null) {
      setState(() {
        _loading = false;
        _error = '請先登入。';
      });
      return;
    }

    await _cellarSubscription?.cancel();
    if (mounted) {
      setState(() {
        _loading = true;
        _inventoryLoaded = false;
        _cellarLoaded = false;
        _cellarState = null;
        _error = null;
      });
    }

    _cellarSubscription = widget.service
        .watchBrewingSlots(stationId: widget.stationId)
        .listen(
          (state) {
            if (!mounted) return;
            setState(() {
              _cellarState = state;
              _cellarLoaded = true;
              _loading = !(_inventoryLoaded && _cellarLoaded);
              _error = null;
            });
          },
          onError: (Object error) {
            if (!mounted) return;
            setState(() {
              _cellarLoaded = true;
              _loading = false;
              _error = _cleanError(error);
            });
          },
        );

    try {
      final inventory = await widget.service.loadUserInventory(uid);
      if (!mounted) return;
      setState(() {
        _inventory = Map<String, dynamic>.from(inventory);
        _inventoryLoaded = true;
        _loading = !(_inventoryLoaded && _cellarLoaded);
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = _cleanError(error);
      });
    }
  }

  Future<void> _openRecipe(int slotIndex) async {
    final uid = _uid;
    if (uid == null) return;
    if (!widget.service.canStartBrewing) {
      _message('目前已停止接受新的釀造。');
      return;
    }

    final result = await Navigator.of(context).push<FirstBrewStartResult>(
      MaterialPageRoute(
        builder: (_) => BrewingRecipePage(
          service: widget.service,
          stationId: widget.stationId,
          slotIndex: slotIndex,
          userId: uid,
          userName: _userName,
          inventory: Map<String, dynamic>.from(_inventory),
        ),
      ),
    );

    if (result == null || !mounted) return;
    setState(() => _inventory = result.updatedInventory);
  }

  Future<void> _claim(FirstBrewSlot slot) async {
    final uid = _uid;
    if (uid == null || _claimingSlots.contains(slot.index)) return;

    final name = await _askBrewName(slot);
    if (name == null || name.trim().isEmpty || !mounted) return;

    setState(() => _claimingSlots.add(slot.index));
    try {
      final result = await widget.service.claimBrew(
        stationId: widget.stationId,
        slotIndex: slot.index,
        userId: uid,
        creatorName: _userName,
        brewName: name,
      );
      if (!mounted) return;
      setState(() {
        _inventory = result.updatedInventory;
        _claimingSlots.remove(slot.index);
      });
      _message('「${result.artifact.name}」已收入收藏。');
    } catch (error) {
      if (!mounted) return;
      setState(() => _claimingSlots.remove(slot.index));
      _message(_cleanError(error));
    }
  }

  Future<String?> _askBrewName(FirstBrewSlot slot) async {
    var brewName = '';
    final attributes =
        slot.attributes ??
        widget.service.calculateAttributes(
          slot.ingredients,
          attributeSeed: slot.attributeSeed,
        );

    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          '收取初釀',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '釀造 ${slot.brewHours} 小時　濃烈度 ${slot.intensity} / 5',
                style: const TextStyle(color: AppColors.bodyText),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: FirstBrewConfig.dominantPriority
                    .map((attribute) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.backgroundDark,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Text(
                          '${FirstBrewConfig.attributeNameZh(attribute)} ${attributes.valueOf(attribute)}',
                          style: const TextStyle(color: AppColors.titleText),
                        ),
                      );
                    })
                    .toList(growable: false),
              ),
              const SizedBox(height: 16),
              TextField(
                autofocus: true,
                maxLength: 24,
                textInputAction: TextInputAction.done,
                style: const TextStyle(color: AppColors.titleText),
                onChanged: (value) {
                  brewName = value;
                },
                onSubmitted: (value) {
                  final trimmed = value.trim();
                  if (trimmed.isEmpty) return;
                  Navigator.of(dialogContext).pop(trimmed);
                },
                decoration: InputDecoration(
                  labelText: '替這支酒命名',
                  labelStyle: const TextStyle(color: AppColors.bodyText),
                  filled: true,
                  fillColor: AppColors.backgroundDark,
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colors.white12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFC88766)),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () {
              final value = brewName.trim();
              if (value.isEmpty) return;
              Navigator.of(dialogContext).pop(value);
            },
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF95554B),
            ),
            child: const Text('收入收藏'),
          ),
        ],
      ),
    );
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _cleanError(Object error) => error
      .toString()
      .replaceFirst('Bad state: ', '')
      .replaceFirst('StateError: ', '')
      .replaceFirst('Exception: ', '');

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _cellarState == null) {
      return _ErrorState(message: _error!, onRetry: _loadInitial);
    }

    final state = _cellarState;
    if (state == null) {
      return _ErrorState(message: '無法讀取釀酒地窖。', onRetry: _loadInitial);
    }

    final barrelDef = widget.service.getInventoryDefinition(
      FirstBrewConfig.oakBarrelKey,
    );
    final barrelCount =
        (_inventory[FirstBrewConfig.oakBarrelKey] as num?)?.toInt() ?? 0;
    final phaseLabel = widget.service.isActive
        ? '釀造期間'
        : widget.service.isGracePeriod
        ? '成品收取期間'
        : '活動已結束';

    return Container(
      color: AppColors.backgroundDark,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.wine_bar_rounded, color: Color(0xFFC88766)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '釀酒地窖',
                          style: TextStyle(
                            color: AppColors.titleText,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${widget.stationNameZh} · $phaseLabel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF241C18),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF8E674C).withOpacity(0.45),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      height: 34,
                      child: Image.asset(
                        barrelDef.imagePath,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.inventory_2_rounded,
                          color: Color(0xFFC88766),
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        barrelDef.nameZh,
                        style: const TextStyle(color: AppColors.titleText),
                      ),
                    ),
                    Text(
                      '× $barrelCount',
                      style: const TextStyle(
                        color: Color(0xFFD6A179),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (widget.service.isGracePeriod)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    '釀造期間已結束。現在只能等待並收取活動期間已開始的成品。',
                    style: TextStyle(
                      color: Color(0xFFD5A778),
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.only(bottom: 8),
                  physics: const BouncingScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                    childAspectRatio: 1.22,
                  ),
                  itemCount: state.slots.length,
                  itemBuilder: (_, index) => _buildSlot(state.slots[index]),
                ),
              ),
              const Text(
                '同一個站點，一次只能使用一個槽位\n釀酒完成後請在 24 小時內收取，否則會消失',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white30,
                  fontSize: 10,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSlot(FirstBrewSlot slot) {
    final now = DateTime.now();
    final uid = _uid;
    final mine = !slot.isEmpty && slot.userId == uid;
    final ready = slot.isReadyAt(now);
    final expired = slot.isExpiredAt(now);
    final claiming = _claimingSlots.contains(slot.index);

    if (slot.isEmpty || expired) {
      final enabled = widget.service.canStartBrewing;
      return _CellarSlotCard(
        index: slot.index,
        title: '空槽',
        subtitle: enabled ? '點擊開始調配' : '目前不可開始釀造',
        icon: Icons.add_rounded,
        accent: enabled ? const Color(0xFFC88766) : Colors.white24,
        onTap: enabled ? () => _openRecipe(slot.index) : null,
      );
    }

    if (ready) {
      return _CellarSlotCard(
        index: slot.index,
        title: mine ? '釀造完成' : (slot.userName ?? '過客'),
        subtitle: mine ? '點擊命名並收取' : '等待主人收取',
        footer: slot.claimDeadlineAt == null
            ? null
            : '收取期限 ${_formatRemaining(slot.claimDeadlineAt!.difference(now))}',
        icon: Icons.wine_bar_rounded,
        accent: mine ? const Color(0xFFD59A65) : Colors.white38,
        busy: claiming,
        onTap: mine && !claiming ? () => _claim(slot) : null,
      );
    }

    return _CellarSlotCard(
      index: slot.index,
      title: mine ? '你的初釀' : (slot.userName ?? '過客'),
      subtitle: '剩餘 ${_formatRemaining(slot.remainingAt(now))}',
      footer: '${slot.brewHours} 小時釀造',
      icon: Icons.hourglass_bottom_rounded,
      accent: mine ? const Color(0xFFB56D62) : Colors.white38,
    );
  }

  String _formatRemaining(Duration duration) {
    final seconds = duration.inSeconds < 0 ? 0 : duration.inSeconds;
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final secs = seconds % 60;
    return '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}

class _CellarSlotCard extends StatelessWidget {
  final int index;
  final String title;
  final String subtitle;
  final String? footer;
  final IconData icon;
  final Color accent;
  final VoidCallback? onTap;
  final bool busy;

  const _CellarSlotCard({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    this.footer,
    this.onTap,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1A1918),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withOpacity(0.45)),
            boxShadow: [
              BoxShadow(color: accent.withOpacity(0.04), blurRadius: 16),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'SLOT ${(index + 1).toString().padLeft(2, '0')}',
                    style: const TextStyle(
                      color: Colors.white38,
                      fontFamily: 'monospace',
                      fontSize: 10,
                      letterSpacing: 1,
                    ),
                  ),
                  const Spacer(),
                  busy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(icon, color: accent, size: 20),
                ],
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: accent,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.bodyText,
                  fontSize: 11,
                  height: 1.35,
                ),
              ),
              if (footer != null) ...[
                const SizedBox(height: 5),
                Text(
                  footer!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white38, fontSize: 9),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final Future<void> Function() onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.redAccent,
              size: 40,
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.bodyText),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('重新讀取')),
          ],
        ),
      ),
    );
  }
}
