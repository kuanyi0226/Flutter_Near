import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../classes/rv/rv_component.dart';
import '../materials/rv_component_info.dart';
import '../materials/app_data.dart';
import '../materials/app_colors.dart';
import '../services/crash_reporting_service.dart';
import '../services/rv/rv_service.dart';
import '../services/rv/rv_playlist_controller.dart';
import '../services/station/radio_service.dart';
import '../widgets/rv/rv_room_scene.dart';
import '../widgets/rv/rv_component_interaction.dart';
import '../widgets/rv/rv_guest_history_sheet.dart';
import '../widgets/studio_instrument_download_dialog.dart';

enum _RVWarehouseCategory { functionalSlot, decoration }

class RVPage extends StatefulWidget {
  final String uid;
  final String? ownerName;
  final RVService? service;
  final RadioService? radioService;
  const RVPage({
    super.key,
    required this.uid,
    this.ownerName,
    this.service,
    this.radioService,
  });
  @override
  State<RVPage> createState() => _RVPageState();
}

class _RVPageState extends State<RVPage> with WidgetsBindingObserver {
  late final _service = widget.service ?? RVService();
  late final _radio = widget.radioService ?? RadioService();
  final _scroll = ScrollController();
  late final RVPlaylistController _playlist;
  final GlobalKey<ScaffoldMessengerState> _rvMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  RVStatus _status = const RVStatus();
  List<RVComponent> _draft = [];
  String? _selected;
  String? _error;
  String? _pendingDigest;
  String? _pendingId;
  bool _loading = true;
  bool _editing = false;
  bool _saving = false;
  bool _foreground = true;
  bool _covered = false;
  bool _playbackDialogOpen = false;
  bool _keepPlaybackUnderOverlay = false;
  bool _visitRecordAttempted = false;
  bool _syncScheduled = false;
  bool _decorationInventoryLoading = false;
  Map<String, int> _decorationInventory = const {};
  final Map<String, RVComponent> _pendingAvatarEffectComponents = {};
  Timer? _avatarEffectSyncTimer;
  bool _avatarEffectSyncing = false;
  _RVWarehouseCategory _warehouseCategory = _RVWarehouseCategory.functionalSlot;
  StreamSubscription<RVStatus>? _statusSubscription;
  int _statusSequence = 0;
  Animation<double>? _routeAnimation;

  bool get _owner => _service.currentUid == widget.uid;
  String get _name =>
      widget.ownerName ??
      (_owner ? AppData.stationUser?.userName : null) ??
      _status.ownerName ??
      '旅人';

  List<RVComponent> get _displayComponents => _status.components
      .map(
        (component) =>
            _pendingAvatarEffectComponents[component.id] ?? component,
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _playlist = RVPlaylistController(
      radio: _radio,
      confirmDownload: (instruments) async {
        if (!mounted ||
            !_foreground ||
            (_covered && !_keepPlaybackUnderOverlay)) {
          return false;
        }
        _playbackDialogOpen = true;
        _syncPlayback();
        try {
          return await showStudioInstrumentDownloadDialog(context, instruments);
        } finally {
          _playbackDialogOpen = false;
          if (mounted) _syncPlayback();
        }
      },
    );
    _subscribeToStatus();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animation = ModalRoute.of(context)?.secondaryAnimation;
    if (_routeAnimation != animation) {
      _routeAnimation?.removeListener(_routeChanged);
      _routeAnimation = animation;
      animation?.addListener(_routeChanged);
    }
    if (!_syncScheduled) {
      _syncScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _syncScheduled = false;
        if (mounted) _syncPlayback();
      });
    }
  }

  void _routeChanged() => _syncPlayback();
  void _syncPlayback() {
    _playlist.setSystemMuted(AppData.stationUser?.settings['bgmMuted'] == true);
    _playlist.setActive(
      mounted &&
          _foreground &&
          (!_covered || _keepPlaybackUnderOverlay) &&
          !_editing &&
          !_loading &&
          ((ModalRoute.of(context)?.isCurrent ?? false) ||
              _playbackDialogOpen ||
              _keepPlaybackUnderOverlay),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _routeAnimation?.removeListener(_routeChanged);
    _statusSubscription?.cancel();
    _avatarEffectSyncTimer?.cancel();
    _playlist.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _subscribeToStatus() {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    _syncPlayback();
    _statusSubscription?.cancel();
    _statusSubscription = _service
        .watch(
          widget.uid,
          ownerName:
              widget.ownerName ??
              (_owner ? AppData.stationUser?.userName : null),
        )
        .listen(_receiveStatus, onError: _receiveStatusError);
  }

  Future<void> _receiveStatus(RVStatus status) async {
    if (!mounted || status.revision < _status.revision) return;
    final sequence = ++_statusSequence;
    setState(() {
      _status = status;
      if (_editing) {
        _draft = _draft.map((draft) {
          final live = status.components
              .where((component) => component.id == draft.id)
              .firstOrNull;
          if (live == null || live.kind != draft.kind) return draft;
          return RVComponent(
            id: draft.id,
            kind: draft.kind,
            surface: draft.surface,
            x: draft.x,
            y: draft.y,
            records: live.records,
            plant: live.plant,
          );
        }).toList();
      } else {
        _draft = [...status.components];
      }
      _loading = false;
      _error = null;
    });
    unawaited(_recordVisitOnce());
    await _playlist.setRecords(
      status.components.expand((component) => component.records).toList(),
    );
    if (mounted && sequence == _statusSequence) _syncPlayback();
  }

  Future<void> _recordVisitOnce() async {
    if (_visitRecordAttempted || _owner || _service.currentUid == null) return;
    _visitRecordAttempted = true;
    try {
      await _service.recordVisit(widget.uid);
    } catch (_) {
      // 訪客記錄失敗不能阻擋房車載入；Service 已統一回報錯誤。
    }
  }

  void _receiveStatusError(Object error, StackTrace stackTrace) {
    unawaited(
      CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'rv',
        operation: 'watch_status',
      ),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = _statusErrorMessage(error);
    });
    _syncPlayback();
  }

  String _statusErrorMessage(Object error) {
    if (error is FormatException) {
      return '房車資料格式異常：${error.message}';
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' => '目前沒有權限讀取這間房車。',
        'unauthenticated' => '登入狀態已失效，請重新登入後再試。',
        'unavailable' || 'deadline-exceeded' => '房車服務暫時無法連線，請稍後重新載入。',
        _ => '房車暫時無法讀取（${error.code}）。',
      };
    }
    return '房車暫時無法讀取，請重新載入。';
  }

  Future<bool> _save(List<RVComponent> next) async {
    if (_saving || !_owner) return false;
    final digest = jsonEncode({
      'revision': _status.revision,
      'components': next.map((c) => c.toLayoutMap()).toList(),
    });
    if (_pendingDigest != digest) {
      _pendingId = RVService.newId();
      _pendingDigest = digest;
    }
    setState(() => _saving = true);
    try {
      final result = await _service.save(
        base: _status,
        components: next,
        mutationId: _pendingId!,
      );
      if (!mounted) return true;
      setState(() {
        _status = result;
        _draft = [...result.components];
        _editing = false;
        _selected = null;
        _pendingDigest = null;
        _pendingId = null;
      });
      await _playlist.setRecords(
        result.components.expand((c) => c.records).toList(),
      );
      return true;
    } catch (error) {
      if (mounted) _message(error.toString().replaceFirst('Exception: ', ''));
      return false;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        _syncPlayback();
      }
    }
  }

  Future<bool> _saveAvatarProjection({
    required String componentId,
    required String? avatarId,
    required bool effectEnabled,
  }) async {
    if (!_owner) return false;
    final persisted = _status.components
        .where((component) => component.id == componentId)
        .firstOrNull;
    if (persisted == null) return false;

    final pending = _pendingAvatarEffectComponents[componentId];
    final currentAvatarId = pending?.avatarId ?? persisted.avatarId;
    if (avatarId == currentAvatarId && avatarId == persisted.avatarId) {
      _queueAvatarEffect(
        componentId: componentId,
        avatarId: avatarId,
        effectEnabled: effectEnabled,
        persisted: persisted,
      );
      return true;
    }

    // 更換或清除英靈仍要立即儲存；特效開關則維持五秒同步節流。
    final next = _status.components
        .map(
          (component) => component.id == componentId
              ? component.withAvatarProjection(
                  avatarId: avatarId,
                  effectEnabled: component.avatarEffectEnabled,
                )
              : component,
        )
        .toList();
    final saved = await _save(next);
    if (saved && effectEnabled != persisted.avatarEffectEnabled) {
      final updated = _status.components
          .where((component) => component.id == componentId)
          .firstOrNull;
      if (updated != null && updated.avatarId == avatarId) {
        _queueAvatarEffect(
          componentId: componentId,
          avatarId: avatarId,
          effectEnabled: effectEnabled,
          persisted: updated,
        );
      }
    }
    return saved;
  }

  void _queueAvatarEffect({
    required String componentId,
    required String? avatarId,
    required bool effectEnabled,
    required RVComponent persisted,
  }) {
    if (effectEnabled == persisted.avatarEffectEnabled) {
      _pendingAvatarEffectComponents.remove(componentId);
      if (_pendingAvatarEffectComponents.isEmpty) {
        _avatarEffectSyncTimer?.cancel();
        _avatarEffectSyncTimer = null;
      }
      if (mounted) setState(() {});
      return;
    }

    _pendingAvatarEffectComponents[componentId] = persisted
        .withAvatarProjection(avatarId: avatarId, effectEnabled: effectEnabled);
    if (mounted) setState(() {});
    // 以第一次切換為起點固定五秒同步一次；期間的後續切換只更新
    // 本地待同步值，不重新建立寫入，避免透過連點浪費 Firestore writes。
    _avatarEffectSyncTimer ??= Timer(const Duration(seconds: 5), () {
      _avatarEffectSyncTimer = null;
      unawaited(_flushAvatarEffectChanges());
    });
  }

  Future<void> _flushAvatarEffectChanges() async {
    if (!mounted || _pendingAvatarEffectComponents.isEmpty || !_owner) return;
    if (_saving || _avatarEffectSyncing) {
      _avatarEffectSyncTimer = Timer(const Duration(seconds: 5), () {
        _avatarEffectSyncTimer = null;
        unawaited(_flushAvatarEffectChanges());
      });
      return;
    }

    final pending = Map<String, RVComponent>.from(
      _pendingAvatarEffectComponents,
    );
    final next = _status.components
        .map((component) => pending[component.id] ?? component)
        .toList();
    _avatarEffectSyncing = true;
    try {
      final saved = await _save(next);
      if (!saved) {
        _avatarEffectSyncTimer = Timer(const Duration(seconds: 5), () {
          _avatarEffectSyncTimer = null;
          unawaited(_flushAvatarEffectChanges());
        });
        return;
      }
      for (final entry in pending.entries) {
        final latest = _pendingAvatarEffectComponents[entry.key];
        if (latest?.avatarEffectEnabled == entry.value.avatarEffectEnabled &&
            latest?.avatarId == entry.value.avatarId) {
          _pendingAvatarEffectComponents.remove(entry.key);
        }
      }
    } finally {
      _avatarEffectSyncing = false;
    }
  }

  void _message(String message) {
    final messenger = _rvMessengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: message.contains('重新載入')
              ? SnackBarAction(label: '重新載入', onPressed: _refresh)
              : null,
        ),
      );
  }

  Future<void> _refresh() async {
    if (_loading || _saving) return;
    final changed =
        _editing &&
        jsonEncode(_draft.map((c) => c.toLayoutMap()).toList()) !=
            jsonEncode(_status.components.map((c) => c.toLayoutMap()).toList());
    if (changed && !await _confirm('重新載入房車？', '尚未儲存的佈置會取消；已存入的黑膠仍由房車保管。')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _editing = false;
      _draft = [..._status.components];
      _selected = null;
    });
  }

  Future<bool> _confirm(String title, String message) async {
    _covered = true;
    _syncPlayback();
    final answer = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.cardBackground,
        title: Text(title, style: const TextStyle(color: AppColors.titleText)),
        content: SingleChildScrollView(
          child: Text(
            message,
            style: const TextStyle(color: AppColors.bodyText),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('確定'),
          ),
        ],
      ),
    );
    _covered = false;
    if (mounted) _syncPlayback();
    return answer ?? false;
  }

  Future<void> _beginEdit() async {
    setState(() {
      _editing = true;
      _draft = [..._status.components];
      _selected = null;
      _decorationInventoryLoading = true;
      _warehouseCategory = _RVWarehouseCategory.functionalSlot;
    });
    _syncPlayback();
    try {
      final inventory = await _service.loadDecorationInventory();
      if (!mounted || !_editing) return;
      setState(() => _decorationInventory = inventory);
    } catch (error) {
      if (mounted) {
        _message('暫時無法讀取房車裝飾背包。');
      }
    } finally {
      if (mounted) setState(() => _decorationInventoryLoading = false);
    }
  }

  Future<void> _cancelEdit() async {
    final changed =
        jsonEncode(_draft.map((c) => c.toLayoutMap()).toList()) !=
        jsonEncode(_status.components.map((c) => c.toLayoutMap()).toList());
    if (changed && !await _confirm('放棄這次佈置？', '尚未儲存的位置與收回操作將取消，背包不會變更。')) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _editing = false;
      _draft = [..._status.components];
      _selected = null;
    });
    _syncPlayback();
  }

  void _add(RVComponentInfo info, {int? preferredX, int? preferredY}) {
    final categoryCount = _draft
        .where((component) => component.info.category == info.category)
        .length;
    if (info.category == RVComponentCategory.functionalSlot &&
        categoryCount >= RVComponent.maxFunctionalSlots) {
      _message('功能槽最多只能擺放 ${RVComponent.maxFunctionalSlots} 個。');
      return;
    }
    if (info.category == RVComponentCategory.decoration &&
        categoryCount >= RVComponent.maxDecorations) {
      _message('房車裝飾最多只能擺放 ${RVComponent.maxDecorations} 個。');
      return;
    }
    if (info.category == RVComponentCategory.decoration &&
        !_decorationAvailable(info)) {
      _message('背包中沒有這個裝飾。');
      return;
    }
    if (!RVComponent.canAdd(info, _draft)) {
      _message('已達該家具數量上限');
      return;
    }
    final id = RVService.newId();
    if (preferredX != null && preferredY != null) {
      final preferred = RVComponent(
        id: id,
        kind: info.kind,
        surface: info.surface,
        x: preferredX,
        y: preferredY,
      );
      if (RVComponent.canPlace(preferred, _draft)) {
        setState(() {
          _draft = [..._draft, preferred];
          _selected = id;
        });
        _focus(preferred);
        return;
      }
      _message('這裡已經有家具了。');
      return;
    }
    final rows = info.surface == RVSurface.wall
        ? RVComponent.wallRows
        : RVComponent.floorRows;
    for (var y = 0; y <= rows - info.gridDepth; y++) {
      for (var x = 1; x < RVComponent.columns; x++) {
        final component = RVComponent(id: id, kind: info.kind, x: x, y: y);
        if (RVComponent.canPlace(component, _draft)) {
          setState(() {
            _draft = [..._draft, component];
            _selected = id;
          });
          _focus(component);
          return;
        }
      }
    }
    _message('沒有足夠的空間，請先移動其他家具。');
  }

  void _focus(RVComponent item) {
    if (!_scroll.hasClients) return;
    final viewport = _scroll.position.viewportDimension;
    final worldWidth = _scroll.position.maxScrollExtent + viewport;
    final cell = worldWidth / RVComponent.columns;
    final target = ((item.x + item.width / 2) * cell - viewport / 2).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
  }

  void _move(RVComponent item) {
    if (!RVComponent.canPlace(item, _draft)) {
      _message('這裡已經有家具了。');
      return;
    }
    setState(
      () => _draft = _draft.map((c) => c.id == item.id ? item : c).toList(),
    );
  }

  Future<void> _remove(RVComponent item) async {
    if (item.kind == RVComponentKind.flowerpot &&
        item.plant != null &&
        !await _confirm('收回花盆？', '回收花盆會清空花盆內植物，是否收回？')) {
      return;
    }
    if (item.records.isNotEmpty &&
        !await _confirm(
          '收回${item.info.nameZh}？',
          '裡面還有 ${item.records.length} 張黑膠。按「完成」儲存後，會連同唱片一起歸還背包；取消佈置則維持原狀。',
        )) {
      return;
    }
    if (mounted) {
      setState(() {
        _draft = _draft.where((c) => c.id != item.id).toList();
        _selected = null;
      });
    }
  }

  void _applyPlantStatus(RVStatus status) {
    if (!mounted) return;
    setState(() {
      _status = status;
      _draft = [...status.components];
    });
  }

  Future<void> _open(RVComponent item) async {
    if (_editing) {
      setState(() => _selected = item.id);
      return;
    }
    if (item.info.interaction == RVComponentInteraction.none) return;
    // 查看日記或歌單都是房車內的閱讀動作，維持房車背景播放。
    // 只有真正開始編輯歌單時，onRecordsEditingChanged 才會暫停播放。
    _keepPlaybackUnderOverlay = true;
    _covered = true;
    _syncPlayback();
    try {
      await RVComponentInteractionLauncher.open(
        context: context,
        uid: widget.uid,
        ownerName: _name,
        component: item,
        radio: _radio,
        editable: _owner,
        service: _service,
        flowerpotNumber:
            (_status.components
                    .where(
                      (component) =>
                          component.kind == RVComponentKind.flowerpot,
                    )
                    .toList()
                  ..sort((a, b) => a.id.compareTo(b.id)))
                .indexWhere((component) => component.id == item.id) +
            1,
        onStatusChanged: _applyPlantStatus,
        onRecordsEditingChanged: (editing) {
          _keepPlaybackUnderOverlay = !editing;
          _syncPlayback();
        },
        onRecordsSave: (records) => _save(
          _status.components
              .map(
                (c) => c.id == item.id
                    ? RVComponent(
                        id: c.id,
                        kind: c.kind,
                        surface: c.surface,
                        x: c.x,
                        y: c.y,
                        records: records,
                      )
                    : c,
              )
              .toList(),
        ),
        onMessageBoardTextSave: (text, alignment) => _save(
          _status.components
              .map(
                (component) => component.id == item.id
                    ? component.withMessageBoardContent(
                        text: text,
                        alignment: alignment,
                      )
                    : component,
              )
              .toList(),
        ),
        onAvatarProjectionSave: (avatarId, effectEnabled) =>
            _saveAvatarProjection(
              componentId: item.id,
              avatarId: avatarId,
              effectEnabled: effectEnabled,
            ),
      );
    } finally {
      _keepPlaybackUnderOverlay = false;
      _covered = false;
      if (mounted) _syncPlayback();
    }
  }

  Future<void> _showGuestHistory() async {
    if (!_owner || _saving) return;
    _keepPlaybackUnderOverlay = true;
    _covered = true;
    _syncPlayback();
    try {
      await showModalBottomSheet<void>(
        context: context,
        isDismissible: true,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (context) => FractionallySizedBox(
          heightFactor: .72,
          child: RVGuestHistorySheet(ownerUid: widget.uid, service: _service),
        ),
      );
    } finally {
      _keepPlaybackUnderOverlay = false;
      _covered = false;
      if (mounted) _syncPlayback();
    }
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(
      colorScheme: const ColorScheme.dark(
        primary: RVPalette.cream,
        onPrimary: AppColors.backgroundDark,
        surface: AppColors.cardBackground,
        onSurface: AppColors.titleText,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: RVPalette.cream,
          foregroundColor: AppColors.backgroundDark,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: RVPalette.cream),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.backgroundDark,
        labelStyle: const TextStyle(color: AppColors.titleText),
        side: BorderSide.none,
      ),
    ),
    child: ScaffoldMessenger(
      key: _rvMessengerKey,
      child: PopScope(
        canPop: !_editing && !_saving,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && !_saving && _editing) _cancelEdit();
        },
        child: Scaffold(
          backgroundColor: AppColors.backgroundDark,
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: Card(
                    elevation: 0,
                    color: AppColors.cardBackground,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                      side: BorderSide(
                        color: RVPalette.cream.withValues(alpha: .28),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: '返回',
                            onPressed: _saving
                                ? null
                                : () => Navigator.maybePop(context),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              color: RVPalette.cream,
                            ),
                          ),
                          Expanded(
                            child: ListenableBuilder(
                              listenable: _playlist,
                              builder: (context, _) {
                                final hasRecords = _status.components.any(
                                  (component) => component.records.isNotEmpty,
                                );
                                final playback = !hasRecords
                                    ? ''
                                    : _playlist.muted
                                    ? '唱片機已暫停'
                                    : _playlist.label;
                                return Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$_name的房車',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: AppColors.titleText,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(
                                      height: 16,
                                      child: playback.isEmpty
                                          ? null
                                          : _RVMarqueeText(
                                              text: playback,
                                              style: const TextStyle(
                                                color: RVPalette.cream,
                                                fontSize: 11,
                                              ),
                                            ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                          ListenableBuilder(
                            listenable: _playlist,
                            builder: (context, _) {
                              final hasRecords = _status.components.any(
                                (component) => component.records.isNotEmpty,
                              );
                              if (!hasRecords) {
                                return const SizedBox(width: 48);
                              }
                              return IconButton(
                                tooltip: _playlist.systemMuted
                                    ? '已在設定中關閉 BGM'
                                    : _playlist.muted
                                    ? '繼續播放'
                                    : '暫停播放',
                                onPressed: _playlist.systemMuted
                                    ? null
                                    : _playlist.toggleMute,
                                icon: Icon(
                                  _playlist.muted
                                      ? Icons.volume_off_outlined
                                      : Icons.volume_up_outlined,
                                  color: RVPalette.cream,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _loading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _error!,
                                  style: const TextStyle(
                                    color: AppColors.bodyText,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _subscribeToStatus,
                                  child: const Text('重新載入'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : LayoutBuilder(
                          builder: (context, bounds) {
                            final panelHeight = _editing
                                ? math.min(230.0, bounds.maxHeight * .38)
                                : math.min(
                                    _owner ? 126.0 : 88.0,
                                    bounds.maxHeight * .28,
                                  );
                            return Column(
                              children: [
                                Expanded(
                                  child: RVRoomScene(
                                    components: _editing
                                        ? _draft
                                        : _displayComponents,
                                    editing: _editing && !_saving,
                                    owner: _owner,
                                    viewerUid: _service.currentUid,
                                    selectedId: _selected,
                                    controller: _scroll,
                                    onSelect: _saving ? (_) {} : _open,
                                    onMove: _move,
                                    onAdd: (info, x, y) => _add(
                                      info,
                                      preferredX: x,
                                      preferredY: y,
                                    ),
                                    onRemove: (item) => _remove(item),
                                    onInteract: _saving ? null : _open,
                                    design: _status.design,
                                    onDeselect: () =>
                                        setState(() => _selected = null),
                                  ),
                                ),
                                SizedBox(
                                  height: panelHeight,
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    child: _editing ? _editor() : _footer(),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _footer() => Padding(
    key: const ValueKey('view'),
    padding: const EdgeInsets.fromLTRB(24, 10, 24, 12),
    child: SingleChildScrollView(
      child: Column(
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.swipe, size: 16, color: AppColors.bodyText),
              SizedBox(width: 8),
              Text(
                '左右滑動，逛逛房車',
                style: TextStyle(color: AppColors.bodyText, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_owner)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: RVPalette.cream,
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      side: BorderSide(
                        color: RVPalette.cream.withValues(alpha: .34),
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _saving ? null : _showGuestHistory,
                    icon: const Icon(Icons.door_front_door_outlined, size: 18),
                    label: const Text('訪客記錄'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: RVPalette.cream,
                      foregroundColor: AppColors.backgroundDark,
                      minimumSize: const Size(0, 46),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: _saving ? null : _beginEdit,
                    icon: const Icon(Icons.chair_outlined, size: 18),
                    label: const Text('編輯房車'),
                  ),
                ),
              ],
            ),
          if (_status.components.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _owner ? '先放下日記，或為房車挑一首歌。' : '這間房車還在慢慢佈置。',
                style: const TextStyle(color: AppColors.bodyText, fontSize: 12),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _editor() {
    final functionalCount = _draft
        .where(
          (component) =>
              component.info.category == RVComponentCategory.functionalSlot,
        )
        .length;
    final decorationCount = _draft
        .where(
          (component) =>
              component.info.category == RVComponentCategory.decoration,
        )
        .length;
    final catalogItems = switch (_warehouseCategory) {
      _RVWarehouseCategory.functionalSlot =>
        RVComponentCatalog.functionalSlots.toList(growable: false),
      _RVWarehouseCategory.decoration =>
        RVComponentCatalog.decorations
            .where(_decorationAvailable)
            .toList(growable: false),
    };
    return Material(
      key: const ValueKey('edit'),
      color: AppColors.cardBackground,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '房車倉庫',
                    style: const TextStyle(
                      color: AppColors.titleText,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _saving ? null : _cancelEdit,
                  child: const Text(
                    '取消',
                    style: TextStyle(color: AppColors.bodyText),
                  ),
                ),
                FilledButton(
                  onPressed: _saving ? null : () => _save(_draft),
                  child: Text(_saving ? '儲存中…' : '完成'),
                ),
              ],
            ),
            const Text(
              '直接拖動家具到房車格線；選取後可用四周箭頭微調一格。',
              style: TextStyle(color: AppColors.bodyText, fontSize: 11),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _warehouseTab(
                    category: _RVWarehouseCategory.functionalSlot,
                    label:
                        '功能槽 $functionalCount / ${RVComponent.maxFunctionalSlots}',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _warehouseTab(
                    category: _RVWarehouseCategory.decoration,
                    label:
                        '裝飾 $decorationCount / ${RVComponent.maxDecorations}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 88,
              child:
                  _warehouseCategory == _RVWarehouseCategory.decoration &&
                      _decorationInventoryLoading
                  ? const Center(child: CircularProgressIndicator())
                  : catalogItems.isEmpty
                  ? Center(
                      child: Text(
                        _warehouseCategory == _RVWarehouseCategory.decoration
                            ? '背包中沒有可放置的房車裝飾'
                            : '目前沒有可放置的功能槽',
                        style: const TextStyle(
                          color: AppColors.bodyText,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final info in catalogItems) _catalogItem(info),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _warehouseTab({
    required _RVWarehouseCategory category,
    required String label,
  }) {
    final selected = _warehouseCategory == category;
    return Material(
      color: selected
          ? RVPalette.cream.withValues(alpha: .18)
          : AppColors.backgroundDark,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: ValueKey('rv-warehouse-${category.name}'),
        onTap: _saving
            ? null
            : () => setState(() => _warehouseCategory = category),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: 32,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: RVPalette.cream.withValues(alpha: selected ? .62 : .24),
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: selected ? RVPalette.cream : AppColors.bodyText,
              fontSize: 11,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  }

  Widget _catalogItem(RVComponentInfo info) {
    final item = RVComponent(id: 'preview', kind: info.kind, x: 0, y: 0);
    final placementLimitReached = !RVComponent.canAdd(info, _draft);
    final categoryCount = _draft
        .where((component) => component.info.category == info.category)
        .length;
    final slotLimitReached =
        info.category == RVComponentCategory.functionalSlot &&
        categoryCount >= RVComponent.maxFunctionalSlots;
    final decorationLimitReached =
        info.category == RVComponentCategory.decoration &&
        categoryCount >= RVComponent.maxDecorations;
    final decorationUnavailable =
        info.category == RVComponentCategory.decoration &&
        !_decorationAvailable(info);
    final disabled =
        _saving ||
        slotLimitReached ||
        decorationLimitReached ||
        placementLimitReached ||
        decorationUnavailable ||
        (info.category == RVComponentCategory.decoration &&
            _decorationInventoryLoading);
    final disabledMessage = slotLimitReached
        ? '功能槽最多只能擺放 ${RVComponent.maxFunctionalSlots} 個。'
        : decorationLimitReached
        ? '房車裝飾最多只能擺放 ${RVComponent.maxDecorations} 個。'
        : placementLimitReached
        ? '已達該家具數量上限'
        : decorationUnavailable && !_decorationInventoryLoading
        ? '背包中沒有這個裝飾。'
        : null;
    final card = Container(
      width: 105,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: disabled
              ? AppColors.bodyText.withValues(alpha: .18)
              : RVPalette.cream.withValues(alpha: .42),
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child:
                info.imagePath == null ||
                    info.kind == RVComponentKind.avatarProjector
                ? RVFurnitureThumbnail(component: item)
                : Image.asset(
                    info.imagePath!,
                    fit: BoxFit.contain,
                    filterQuality: FilterQuality.medium,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.chair_outlined,
                      color: RVPalette.cream,
                    ),
                  ),
          ),
          Text(
            item.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: disabled ? AppColors.bodyText : AppColors.titleText,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
    final decorationRemaining = info.category == RVComponentCategory.decoration
        ? _decorationRemaining(info)
        : null;
    final functionalPlaced = info.category == RVComponentCategory.functionalSlot
        ? _draft.where((component) => component.kind == info.kind).length
        : null;
    final countLabel = decorationRemaining != null
        ? 'x$decorationRemaining'
        : functionalPlaced != null
        ? '$functionalPlaced/${info.maxPlacementCount ?? '∞'}'
        : null;
    final countKey = decorationRemaining != null
        ? ValueKey('rv-decoration-count-${info.id}')
        : functionalPlaced != null
        ? ValueKey('rv-functional-count-${info.id}')
        : null;
    final child = countLabel == null
        ? card
        : Stack(
            children: [
              card,
              Positioned(
                top: 5,
                right: 7,
                child: IgnorePointer(
                  child: DecoratedBox(
                    key: countKey,
                    decoration: BoxDecoration(
                      color: AppColors.backgroundDark.withValues(alpha: .82),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: RVPalette.cream.withValues(alpha: .42),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        countLabel,
                        style: const TextStyle(
                          color: RVPalette.cream,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
    final semanticChild = Semantics(
      button: true,
      enabled: !disabled,
      label: '拖曳${info.nameZh}到房車',
      child: InkWell(
        onTap: disabledMessage == null && !_saving ? () => _add(info) : null,
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
    );
    final interaction = disabled
        ? GestureDetector(
            key: ValueKey('rv-add-${info.id}'),
            behavior: HitTestBehavior.opaque,
            onTap: disabledMessage == null
                ? null
                : () => _message(disabledMessage),
            onVerticalDragStart: disabledMessage == null
                ? null
                : (_) => _message(disabledMessage),
            child: semanticChild,
          )
        : Draggable<RVComponentInfo>(
            key: ValueKey('rv-add-${info.id}'),
            data: info,
            affinity: Axis.vertical,
            maxSimultaneousDrags: 1,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            // 房車場景會依手指位置顯示吸附格線的實際家具預覽；若這裡
            // 再畫 Draggable feedback，畫面上就會同時出現兩份家具。
            feedback: const SizedBox.shrink(),
            childWhenDragging: Opacity(opacity: .35, child: child),
            child: semanticChild,
          );
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: interaction,
    );
  }

  bool _decorationAvailable(RVComponentInfo info) {
    if (info.category != RVComponentCategory.decoration) return true;
    return _decorationRemaining(info) > 0;
  }

  int _decorationRemaining(RVComponentInfo info) {
    if (info.category != RVComponentCategory.decoration) return 0;
    final inventoryId = info.inventoryId;
    if (inventoryId == null) return 0;
    final stored = _decorationInventory[inventoryId] ?? 0;
    final alreadyInRV = _status.components
        .where((component) => component.kind == info.kind)
        .length;
    final inDraft = _draft
        .where((component) => component.kind == info.kind)
        .length;
    return math.max(0, stored + alreadyInRV - inDraft);
  }
}

class _RVMarqueeText extends StatefulWidget {
  final String text;
  final TextStyle style;

  const _RVMarqueeText({required this.text, required this.style});

  @override
  State<_RVMarqueeText> createState() => _RVMarqueeTextState();
}

class _RVMarqueeTextState extends State<_RVMarqueeText>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const double _gap = 32;
  static const double _pixelsPerSecond = 28;
  final _viewportKey = GlobalKey();
  late final AnimationController _controller;
  double _textWidth = 0;
  double _lineHeight = 0;
  bool _overflow = false;
  bool _measurementScheduled = false;
  bool _foreground = true;

  String get _text => widget.text.replaceAll(RegExp(r'[\r\n]+'), ' ');

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleMeasurement();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant _RVMarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text || oldWidget.style != widget.style) {
      _controller.reset();
      _scheduleMeasurement();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _syncAnimation();
  }

  void _syncAnimation() {
    if (_overflow && _foreground && TickerMode.valuesOf(context).enabled) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
    }
  }

  void _scheduleMeasurement() {
    if (_measurementScheduled) return;
    _measurementScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measurementScheduled = false;
      if (!mounted) return;
      final viewport = _viewportKey.currentContext?.findRenderObject();
      if (viewport is! RenderBox || !viewport.hasSize) return;
      final painter = TextPainter(
        text: TextSpan(
          text: _text,
          style: DefaultTextStyle.of(context).style.merge(widget.style),
        ),
        maxLines: 1,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      )..layout();
      final width = painter.width;
      final lineHeight = painter.height;
      painter.dispose();
      final overflow = viewport.size.width > 0 && width > viewport.size.width;
      if (_textWidth == width &&
          _lineHeight == lineHeight &&
          _overflow == overflow) {
        _syncAnimation();
        return;
      }
      _controller
        ..stop()
        ..value = 0
        ..duration = Duration(
          milliseconds: ((width + _gap) / _pixelsPerSecond * 1000).round(),
        );
      setState(() {
        _textWidth = width;
        _lineHeight = lineHeight;
        _overflow = overflow;
      });
      _syncAnimation();
    });
  }

  Widget _label() => Text(
    _text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.clip,
    style: widget.style,
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    key: _viewportKey,
    child: !_overflow
        ? SizedBox(width: double.infinity, child: _label())
        : Semantics(
            label: _text,
            child: ExcludeSemantics(
              child: SizedBox(
                width: double.infinity,
                height: _lineHeight,
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) => Transform.translate(
                    offset: Offset(-_controller.value * (_textWidth + _gap), 0),
                    child: child,
                  ),
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: _textWidth * 2 + _gap,
                    maxWidth: _textWidth * 2 + _gap,
                    child: Row(
                      textDirection: TextDirection.ltr,
                      children: [
                        SizedBox(width: _textWidth, child: _label()),
                        const SizedBox(width: _gap),
                        SizedBox(width: _textWidth, child: _label()),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
  );
}
