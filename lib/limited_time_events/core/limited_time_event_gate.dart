import 'dart:async';

import 'package:flutter/material.dart';

import 'limited_time_event_manager.dart';

/// 以共用 LimitedTimeEventManager 控制活動 UI 的顯示期間。
///
/// 只建立一個本機 Timer 等待下一個 phase 邊界；不讀取 Firebase，也不會在
/// build() 觸發副作用。graceEndAt 經過後會立刻移除 child。
class LimitedTimeEventGate extends StatefulWidget {
  final String eventId;
  final LimitedTimeEventAccess access;
  final Widget child;
  final Widget fallback;

  const LimitedTimeEventGate({
    super.key,
    required this.eventId,
    required this.access,
    required this.child,
    this.fallback = const SizedBox.shrink(),
  });

  @override
  State<LimitedTimeEventGate> createState() => _LimitedTimeEventGateState();
}

class _LimitedTimeEventGateState extends State<LimitedTimeEventGate> {
  Timer? _phaseTimer;

  @override
  void initState() {
    super.initState();
    _scheduleNextBoundary();
  }

  @override
  void didUpdateWidget(covariant LimitedTimeEventGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.eventId != widget.eventId ||
        oldWidget.access != widget.access) {
      _scheduleNextBoundary();
    }
  }

  @override
  void dispose() {
    _phaseTimer?.cancel();
    super.dispose();
  }

  void _scheduleNextBoundary() {
    _phaseTimer?.cancel();
    final boundary = LimitedTimeEventManager.instance.nextPhaseBoundary(
      widget.eventId,
    );
    if (boundary == null) return;
    final delay = boundary.difference(DateTime.now());
    _phaseTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (!mounted) return;
      setState(() {});
      _scheduleNextBoundary();
    });
  }

  @override
  Widget build(BuildContext context) {
    final allowed = LimitedTimeEventManager.instance.allows(
      widget.eventId,
      widget.access,
    );
    return allowed ? widget.child : widget.fallback;
  }
}

/// 控制整個「活動訊號」入口。任一活動尚未超過 graceEndAt 時才顯示。
class LimitedTimeEventCatalogGate extends StatefulWidget {
  final Widget child;
  final Widget fallback;

  const LimitedTimeEventCatalogGate({
    super.key,
    required this.child,
    this.fallback = const SizedBox.shrink(),
  });

  @override
  State<LimitedTimeEventCatalogGate> createState() =>
      _LimitedTimeEventCatalogGateState();
}

class _LimitedTimeEventCatalogGateState
    extends State<LimitedTimeEventCatalogGate> {
  Timer? _phaseTimer;

  @override
  void initState() {
    super.initState();
    _scheduleNextBoundary();
  }

  @override
  void dispose() {
    _phaseTimer?.cancel();
    super.dispose();
  }

  void _scheduleNextBoundary() {
    _phaseTimer?.cancel();
    final manager = LimitedTimeEventManager.instance;
    final boundaries =
        manager.allLimitedTimeEvents
            .map(
              (module) =>
                  manager.nextPhaseBoundary(module.limitedTimeEventConfig.id),
            )
            .whereType<DateTime>()
            .toList(growable: false)
          ..sort();
    if (boundaries.isEmpty) return;
    final delay = boundaries.first.difference(DateTime.now());
    _phaseTimer = Timer(delay.isNegative ? Duration.zero : delay, () {
      if (!mounted) return;
      setState(() {});
      _scheduleNextBoundary();
    });
  }

  @override
  Widget build(BuildContext context) {
    return LimitedTimeEventManager.instance.visibleLimitedTimeEvents.isNotEmpty
        ? widget.child
        : widget.fallback;
  }
}
