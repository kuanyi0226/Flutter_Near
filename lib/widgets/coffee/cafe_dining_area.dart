import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../materials/app_data.dart';
import '../../models/coffee/cafe_dining_room_state.dart';
import '../../models/coffee/cafe_interaction_action.dart';
import '../../models/coffee/cafe_menu_item.dart';
import '../../models/coffee/cafe_topic_round_state.dart';
import '../../services/station/cafe_dining_service.dart';
import 'cafe_interaction_overlay.dart';
import 'cafe_isometric_scene.dart';
import 'cafe_menu_sheet.dart';
import 'cafe_order_panel.dart';
import 'cafe_seat_map_sheet.dart';
import 'cafe_topic_card.dart';

class CafeDiningArea extends StatefulWidget {
  final String stationId;
  final CafeDiningService? service;

  const CafeDiningArea({super.key, required this.stationId, this.service});

  @override
  State<CafeDiningArea> createState() => _CafeDiningAreaState();
}

class _CafeDiningAreaState extends State<CafeDiningArea>
    with WidgetsBindingObserver {
  late final CafeDiningService _service;
  late final Stream<CafeDiningRoomState> _roomStream;
  Timer? _expiryRefreshTimer;
  String? _selectedSeatId;
  CafeMenuItem? _selectedMenuItem;
  DateTime _now = DateTime.now();
  DateTime? _lastInteractionAt;
  bool _isSubmitting = false;
  bool _isAppActive = true;
  int? _focusedTableNumber;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _service = widget.service ?? CafeDiningService(stationId: widget.stationId);
    _roomStream = _service.streamRoom();
    _expiryRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted && _isAppActive) setState(() => _now = DateTime.now());
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppActive = state == AppLifecycleState.resumed;
    if (_isAppActive && mounted) setState(() => _now = DateTime.now());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiryRefreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _startSeatAndOrderFlow(CafeDiningRoomState room) async {
    if (_isSubmitting) return;
    final uid = AppData.stationUser?.uid ?? '';
    final mySeat = room.activeSeatForUser(uid, _now);
    if (mySeat != null) {
      _message('你已在第 ${mySeat.seatId.split('_')[1]} 桌入座。');
      return;
    }

    final seatId = await CafeSeatMapSheet.show(
      context,
      room: room,
      now: _now,
      initialSeatId: _selectedSeatId,
    );
    if (!mounted || seatId == null) return;

    if (room.activeSeat(seatId, _now) != null) {
      _message('這個位置剛被其他過客選走，請再選一席。');
      return;
    }
    setState(() => _selectedSeatId = seatId);
    await _chooseAndConfirmOrder(seatId);
  }

  Future<void> _chooseAndConfirmOrder(String seatId) async {
    if (_isSubmitting) return;
    final menuItem = await CafeMenuSheet.show(context);
    if (!mounted || menuItem == null) return;
    setState(() => _selectedMenuItem = menuItem);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2C211B),
        title: const Text(
          '確認點餐與入座',
          style: TextStyle(color: Color(0xFFE4C48C)),
        ),
        content: Text(
          '${menuItem.nameZh}\n${menuItem.description}\n\n將扣除 ${menuItem.price} 枚站緣幣，並保留座位 ${menuItem.seatDuration.inMinutes} 分鐘。',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('付款入座'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _occupy(seatId, menuItem);
  }

  Future<void> _occupy(String seatId, CafeMenuItem item) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      final remaining = await _service.occupySeat(
        seatId: seatId,
        menuItem: item,
      );
      if (mounted) _message('已入座，剩餘 $remaining 枚站緣幣。');
    } catch (error) {
      if (mounted) _message(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _leave() async {
    if (_isSubmitting) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('離開座位？'),
        content: const Text('座位會立即釋放，已付款餐點不會退款。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('留下'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('離席'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isSubmitting = true);
    try {
      final released = await _service.leaveSeat();
      if (!released) {
        if (mounted) _message('後端沒有找到可釋放的座位，請稍後再試。');
        return;
      }
      if (mounted) {
        setState(() {
          _selectedSeatId = null;
          _selectedMenuItem = null;
          _focusedTableNumber = null;
        });
        _message('已安靜離席。');
      }
    } catch (error) {
      if (mounted) _message(_friendlyError(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<bool> _interact(CafeInteractionAction action) async {
    final now = DateTime.now();
    if (_isSubmitting ||
        !CafeDiningService.interactionAllowed(
          now: now,
          lastSentAt: _lastInteractionAt,
        )) {
      _message('請稍候再互動。');
      return false;
    }
    setState(() {
      _isSubmitting = true;
      _lastInteractionAt = now;
    });
    try {
      await _service.sendInteraction(action.id);
      return true;
    } catch (error) {
      if (mounted) _message(_friendlyError(error));
      return false;
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<bool> _submitTopicResponse(
    CafeTopicRoundState round,
    String? answer,
  ) async {
    if (_isSubmitting) return false;
    setState(() => _isSubmitting = true);
    try {
      await _service.submitTopicResponse(
        roundId: round.roundId,
        answer: answer,
      );
      if (mounted) _message(answer == null ? '已安靜跳過這題。' : '回答已收好。');
      return true;
    } catch (error) {
      if (mounted) _message(_friendlyError(error));
      return false;
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<CafeTopicReveal?> _loadTopicReveal(CafeTopicRoundState round) async {
    try {
      return await _service.fetchTopicReveal(round.roundId);
    } catch (error) {
      if (mounted) _message(_friendlyError(error));
      return null;
    }
  }

  Future<bool> _advanceTopic(CafeTopicRoundState round) async {
    if (!_isAppActive) return false;
    try {
      return await _service.advanceTopic(round.roundId);
    } catch (_) {
      return false;
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _friendlyError(Object error) {
    if (error is FirebaseFunctionsException) {
      switch (error.code) {
        case 'resource-exhausted':
          return '站緣幣不足。';
        case 'already-exists':
          return '你已經有座位了。';
        case 'aborted':
          return '座位剛被其他過客選走，請再選一席。';
        case 'failed-precondition':
          return error.message ?? '目前無法執行此操作。';
      }
      return error.message ?? '連線暫時不穩定，請稍後再試。';
    }
    return '操作失敗，請稍後再試。';
  }

  @override
  Widget build(BuildContext context) {
    final uid = AppData.stationUser?.uid ?? '';
    final routeIsCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final animationsEnabled = _isAppActive && routeIsCurrent;
    final systemReduceMotion = MediaQuery.disableAnimationsOf(context);
    return StreamBuilder<CafeDiningRoomState>(
      stream: _roomStream,
      initialData: const CafeDiningRoomState(),
      builder: (context, snapshot) {
        final room = snapshot.data ?? const CafeDiningRoomState();
        final mySeat = room.activeSeatForUser(uid, _now);
        final selectedOccupant = _selectedSeatId == null
            ? null
            : room.activeSeat(_selectedSeatId!, _now);
        final partner = mySeat == null
            ? null
            : room.tablePartner(mySeat.seatId, _now);
        final topicRound = mySeat == null || partner == null
            ? null
            : room.topicForSeat(mySeat.seatId);
        final activeTopicRound =
            partner != null &&
                topicRound != null &&
                topicRound.includesUser(uid) &&
                topicRound.includesUser(partner.uid)
            ? topicRound
            : null;
        final myTableNumber = mySeat == null
            ? null
            : int.tryParse(mySeat.seatId.split('_')[1]);
        final focusedTableNumber = myTableNumber == null
            ? null
            : _focusedTableNumber;
        return ColoredBox(
          color: const Color(0xFF171412),
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: CafeIsometricScene(
                    room: room,
                    now: _now,
                    currentUid: uid,
                    selectedSeatId: _selectedSeatId,
                    animationsEnabled: animationsEnabled,
                    reducedMotion: systemReduceMotion,
                    focusedTableNumber: focusedTableNumber,
                    onSeatTap: (_) {},
                  ),
                ),
              ),
              if (activeTopicRound != null)
                CafeTopicCard(
                  round: activeTopicRound,
                  currentUid: uid,
                  onSubmit: (answer) =>
                      _submitTopicResponse(activeTopicRound, answer),
                  onLoadReveal: () => _loadTopicReveal(activeTopicRound),
                  onAdvance: () => _advanceTopic(activeTopicRound),
                ),
              if (mySeat != null && myTableNumber != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 5, 10, 0),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () => setState(() {
                        _focusedTableNumber = _focusedTableNumber == null
                            ? myTableNumber
                            : null;
                      }),
                      icon: Icon(
                        _focusedTableNumber == null
                            ? Icons.center_focus_strong
                            : Icons.grid_view_rounded,
                        size: 17,
                      ),
                      label: Text(_focusedTableNumber == null ? '聚焦本桌' : '返回'),
                    ),
                  ),
                ),
              if (mySeat != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: CafeInteractionOverlay(
                    enabled: partner != null && !_isSubmitting,
                    hasPartner: partner != null,
                    onAction: _interact,
                  ),
                ),
              CafeOrderPanel(
                selectedSeatId: _selectedSeatId ?? mySeat?.seatId,
                selectedOccupant: selectedOccupant ?? mySeat,
                mySeat: mySeat,
                selectedMenuItem: _selectedMenuItem,
                isSubmitting: _isSubmitting,
                onOrder: () => _startSeatAndOrderFlow(room),
                onLeave: _leave,
              ),
            ],
          ),
        );
      },
    );
  }
}
