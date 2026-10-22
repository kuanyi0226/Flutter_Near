import 'package:flutter/material.dart';
import '../../classes/artifact.dart';
import '../../classes/rv/rv_component.dart';
import '../../materials/app_colors.dart';
import '../../materials/inventory_dictionary.dart';
import '../../services/crash_reporting_service.dart';
import '../../services/station/radio_service.dart';
import '../turntable_widget.dart';
import 'rv_room_scene.dart';

class RVRecordsSheet extends StatefulWidget {
  final String uid;
  final RVComponent component;
  final RadioService radio;
  final bool editable;
  final Future<bool> Function(List<String>) onSave;
  final ValueChanged<bool>? onEditingChanged;
  const RVRecordsSheet({
    super.key,
    required this.uid,
    required this.component,
    required this.radio,
    required this.editable,
    required this.onSave,
    this.onEditingChanged,
  });
  @override
  State<RVRecordsSheet> createState() => _RVRecordsSheetState();
}

class _RVRecordsSheetState extends State<RVRecordsSheet>
    with SingleTickerProviderStateMixin {
  late List<String> _records;
  late final AnimationController _recordRotation;
  final Map<String, int> _available = {};
  Map<String, CraftedArtifact> _artifacts = {};
  bool _loading = true;
  bool _saving = false;
  bool _editingPlaylist = false;
  bool _inventoryLoaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _records = [...widget.component.records];
    _recordRotation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    if (_records.isNotEmpty) _recordRotation.repeat();
    _load();
  }

  @override
  void dispose() {
    _recordRotation.dispose();
    super.dispose();
  }

  void _syncRecordRotation() {
    if (_records.isEmpty) {
      _recordRotation.stop();
      _recordRotation.value = 0;
    } else if (!_recordRotation.isAnimating) {
      _recordRotation.repeat();
    }
  }

  void _updateRecords(VoidCallback update) {
    setState(update);
    _syncRecordRotation();
  }

  Future<void> _load() async {
    try {
      final artifacts = await widget.radio.getArtifacts(_records.toSet());
      if (!mounted) return;
      setState(() {
        _artifacts = artifacts;
        _loading = false;
      });
    } catch (error, stack) {
      await CrashReportingService.recordCaughtError(
        error,
        stack,
        feature: 'rv',
        operation: 'records_load',
      );
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '無法讀取黑膠，請關閉後重試。';
        });
      }
    }
  }

  Future<void> _beginEditing() async {
    if (!widget.editable || _editingPlaylist || _saving) return;
    setState(() {
      _editingPlaylist = true;
      _loading = !_inventoryLoaded;
      _error = null;
    });
    widget.onEditingChanged?.call(true);
    if (_inventoryLoaded) return;
    try {
      final inventory = await widget.radio.loadUserInventory(widget.uid);
      final available = <String, int>{};
      for (final entry in inventory.entries) {
        if (entry.key.startsWith('[collectable]vinyl_') &&
            entry.value is num &&
            entry.value > 0) {
          available[entry.key.substring('[collectable]vinyl_'.length)] =
              (entry.value as num).toInt();
        }
      }
      final artifacts = await widget.radio.getArtifacts({
        ...available.keys,
        ..._records,
      });
      if (!mounted) return;
      setState(() {
        _available
          ..clear()
          ..addAll(available);
        _artifacts = artifacts;
        _inventoryLoaded = true;
        _loading = false;
      });
    } catch (error, stack) {
      await CrashReportingService.recordCaughtError(
        error,
        stack,
        feature: 'rv',
        operation: 'records_inventory_load',
      );
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '無法讀取背包黑膠，請稍後重試。';
      });
    }
  }

  void _cancelEditing() {
    if (_saving) return;
    setState(() {
      _records = [...widget.component.records];
      _editingPlaylist = false;
      _error = null;
    });
    _syncRecordRotation();
    widget.onEditingChanged?.call(false);
  }

  int _remaining(String id) =>
      (_available[id] ?? 0) +
      widget.component.records.where((v) => v == id).length -
      _records.where((v) => v == id).length;

  Future<void> _save() async {
    setState(() => _saving = true);
    final saved = await widget.onSave(List.of(_records));
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    onPopInvokedWithResult: (didPop, result) {
      if (didPop && _editingPlaylist) {
        widget.onEditingChanged?.call(false);
      }
    },
    child: DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.backgroundDark,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      '目前唱片歌單',
                      style: TextStyle(
                        color: AppColors.titleText,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: '關閉',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: AppColors.bodyText,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '此歌單有${_records.length} / ${widget.component.info.recordCapacity} 張唱片',
                style: const TextStyle(color: AppColors.bodyText),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 190,
                child: AnimatedBuilder(
                  animation: _recordRotation,
                  builder: (context, _) => TurntableDeck(
                    hasVinyl: _records.isNotEmpty,
                    vinylImagePath: InventoryDictionary.get(
                      RadioService.miniVinylInventoryKey,
                    ).imagePath,
                    recordTurns: _recordRotation.value,
                    armProgress: _records.isEmpty ? 0 : 1,
                    isPlaying: _records.isNotEmpty,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_loading)
                const SizedBox(
                  height: 20,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '正在讀取黑膠…',
                      style: TextStyle(color: RVPalette.cream, fontSize: 12),
                    ),
                  ),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: const TextStyle(color: AppColors.bodyText),
                ),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      if (_records.isEmpty && !_loading)
                        const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                            '挑一張唱片，讓房車有自己的聲音。',
                            style: TextStyle(color: AppColors.bodyText),
                          ),
                        ),
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: _records.length,
                        onReorderItem: (oldIndex, newIndex) {
                          if (!_editingPlaylist || _saving) return;
                          setState(() {
                            final id = _records.removeAt(oldIndex);
                            _records.insert(newIndex, id);
                          });
                        },
                        itemBuilder: (context, index) {
                          final id = _records[index];
                          return ListTile(
                            key: ValueKey('$index-$id'),
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.album,
                              color: RVPalette.cream,
                            ),
                            title: Text(
                              _artifacts[id]?.name ?? '無法載入的黑膠',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.titleText,
                              ),
                            ),
                            subtitle: Text(
                              '第 ${index + 1} 首',
                              style: const TextStyle(color: AppColors.bodyText),
                            ),
                            trailing: _editingPlaylist
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: '取回背包',
                                        onPressed: _saving
                                            ? null
                                            : () => _updateRecords(
                                                () => _records.removeAt(index),
                                              ),
                                        icon: const Icon(
                                          Icons.remove_circle_outline,
                                          color: AppColors.bodyText,
                                        ),
                                      ),
                                      if (!_saving)
                                        ReorderableDragStartListener(
                                          index: index,
                                          child: const Padding(
                                            padding: EdgeInsets.all(12),
                                            child: Icon(
                                              Icons.drag_handle,
                                              color: AppColors.bodyText,
                                            ),
                                          ),
                                        ),
                                    ],
                                  )
                                : null,
                          );
                        },
                      ),
                      if (_editingPlaylist && !_loading && _error == null) ...[
                        Divider(
                          color: AppColors.bodyText.withValues(alpha: .2),
                        ),
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '歌單順序',
                                style: TextStyle(color: AppColors.titleText),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: _records.length < 2 || _saving
                                  ? null
                                  : () => _updateRecords(
                                      () => _records.sort(
                                        (a, b) => (_artifacts[a]?.name ?? a)
                                            .compareTo(
                                              _artifacts[b]?.name ?? b,
                                            ),
                                      ),
                                    ),
                              icon: const Icon(
                                Icons.sort_by_alpha_rounded,
                                size: 17,
                              ),
                              label: const Text('依名稱排序'),
                            ),
                          ],
                        ),
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: Text(
                              '背包中的黑膠',
                              style: TextStyle(color: AppColors.titleText),
                            ),
                          ),
                        ),
                        if (!_artifacts.keys.any(
                          (id) =>
                              _remaining(id) > 0 &&
                              _artifacts[id]?.craftType == 'vinyl',
                        ))
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              '目前沒有可放入的黑膠。',
                              style: TextStyle(color: AppColors.bodyText),
                            ),
                          ),
                        for (final entry
                            in (_artifacts.entries.toList()..sort(
                              (a, b) => a.value.name.compareTo(b.value.name),
                            )))
                          if (entry.value.craftType == 'vinyl' &&
                              _remaining(entry.key) > 0)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                entry.value.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.titleText,
                                ),
                              ),
                              subtitle: Text(
                                '可放入 ${_remaining(entry.key)} 張',
                                style: const TextStyle(
                                  color: AppColors.bodyText,
                                ),
                              ),
                              trailing: IconButton(
                                tooltip: '放入唱片機',
                                icon: const Icon(
                                  Icons.add_circle_outline,
                                  color: RVPalette.cream,
                                ),
                                onPressed:
                                    _saving ||
                                        _records.length >=
                                            widget.component.info.recordCapacity
                                    ? null
                                    : () => _updateRecords(
                                        () => _records.add(entry.key),
                                      ),
                              ),
                            ),
                      ],
                    ],
                  ),
                ),
              ),
              if (widget.editable && !_editingPlaylist) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _beginEditing,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('編輯歌單'),
                  ),
                ),
              ],
              if (_editingPlaylist) ...[
                const SizedBox(height: 12),
                const Text(
                  '儲存後才會移入或歸還背包。',
                  style: TextStyle(color: AppColors.bodyText, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: _saving ? null : _cancelEditing,
                        child: const Text('取消編輯'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _loading || _saving || _error != null
                            ? null
                            : _save,
                        child: Text(_saving ? '儲存中…' : '儲存唱片順序'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
