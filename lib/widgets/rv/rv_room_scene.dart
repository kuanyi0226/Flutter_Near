import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../classes/rv/rv_component.dart';
import '../../materials/rv_component_info.dart';
import '../../materials/inventory_dictionary.dart';
import 'rv_avatar_projector_art.dart';

/// 房車場景本身維持低飽和手繪色；場景外控制介面使用 Near 深色設計系統。
abstract final class RVPalette {
  static const wall = Color(0xFF748077);
  static const floor = Color(0xFF9A9076);
  static const wood = Color(0xFF736E59);
  static const cream = Color(0xFFE0DBC6);
  static const ink = Color(0xFF38433C);
  static const warmGlow = Color(0x26E0DBC6);
}

class RVRoomScene extends StatefulWidget {
  final List<RVComponent> components;
  final RVRoomDesign design;
  final bool editing;
  final bool owner;
  final String? viewerUid;
  final String? selectedId;
  final ValueChanged<RVComponent> onSelect;
  final ValueChanged<RVComponent> onMove;
  final void Function(RVComponentInfo info, int x, int y)? onAdd;
  final ValueChanged<RVComponent>? onRemove;
  final ValueChanged<RVComponent>? onInteract;
  final ScrollController controller;
  final VoidCallback? onDeselect;

  const RVRoomScene({
    super.key,
    required this.components,
    this.design = const RVRoomDesign(),
    required this.editing,
    this.owner = false,
    this.viewerUid,
    required this.selectedId,
    required this.onSelect,
    required this.onMove,
    this.onAdd,
    this.onRemove,
    this.onInteract,
    required this.controller,
    this.onDeselect,
  });

  @override
  State<RVRoomScene> createState() => _RVRoomSceneState();
}

class _RVRoomSceneState extends State<RVRoomScene> {
  RVComponent? _drag;
  RVComponent? _dragOrigin;
  RVComponent? _catalogPreview;
  Offset _dragDistance = Offset.zero;
  Offset _dragVisualDelta = Offset.zero;
  bool _valid = true;
  double _scrollAtStart = 0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      // 一般直向手機固定顯示 12 欄；極小螢幕則縮小格子，避免最下列被裁掉。
      // 牆面 9 列、地板 6 列；完整房車寬度約為 2 個手機畫面。
      final cell = math.min(
        constraints.maxWidth / 12,
        constraints.maxHeight / (RVComponent.wallRows + RVComponent.floorRows),
      );
      final worldWidth = cell * RVComponent.columns;
      final roomHeight = cell * (RVComponent.wallRows + RVComponent.floorRows);
      final roomTop = math.max(0.0, (constraints.maxHeight - roomHeight) / 2);
      final floorTop = roomTop + cell * RVComponent.wallRows;
      final roomBottom = roomTop + roomHeight;
      final items = [...widget.components];
      if (_catalogPreview case final preview?) items.add(preview);
      items.sort(_compareDepth);

      return DragTarget<RVComponentInfo>(
        onMove: widget.editing
            ? (details) => _previewCatalogDrop(
                details,
                cell: cell,
                roomTop: roomTop,
                floorTop: floorTop,
                viewportWidth: constraints.maxWidth,
              )
            : null,
        onLeave: (_) {
          if (_catalogPreview != null) setState(() => _catalogPreview = null);
        },
        onAcceptWithDetails: widget.editing
            ? (details) {
                final preview = _catalogPreview;
                setState(() => _catalogPreview = null);
                if (preview != null) {
                  widget.onAdd?.call(details.data, preview.x, preview.y);
                }
              }
            : null,
        builder: (context, _, _) => ClipRect(
          child: SingleChildScrollView(
            controller: widget.controller,
            scrollDirection: Axis.horizontal,
            physics: widget.editing && widget.selectedId != null
                ? const NeverScrollableScrollPhysics()
                : const ClampingScrollPhysics(),
            child: SizedBox(
              width: worldWidth,
              height: constraints.maxHeight,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned.fill(
                    child: ColoredBox(color: RVPalette.wall),
                  ),
                  Positioned(
                    left: 0,
                    top: floorTop,
                    width: worldWidth,
                    bottom: 0,
                    child: const ColoredBox(color: RVPalette.floor),
                  ),
                  Positioned(
                    left: 0,
                    top: roomTop,
                    width: worldWidth,
                    height: cell * RVComponent.wallRows,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _RVWallPainter(
                          cell: cell,
                          editing: widget.editing,
                          style: widget.design.wall,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    top: floorTop,
                    width: worldWidth,
                    height: cell * RVComponent.floorRows,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _RVFloorPainter(
                          cell: cell,
                          editing: widget.editing,
                          style: widget.design.floor,
                        ),
                      ),
                    ),
                  ),
                  for (final item in items)
                    _furniture(item, cell, roomTop, floorTop),
                  if (widget.editing)
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (details) => _selectAt(
                          details.localPosition,
                          cell,
                          roomTop,
                          floorTop,
                        ),
                        onPanStart: (details) => _startMove(
                          details.localPosition,
                          cell,
                          roomTop,
                          floorTop,
                        ),
                        onPanUpdate: (details) => _updateMove(
                          details,
                          cell: cell,
                          viewportWidth: constraints.maxWidth,
                        ),
                        onPanEnd: (_) => _finishMove(),
                        onPanCancel: _cancelMove,
                      ),
                    ),
                  if (widget.editing &&
                      widget.selectedId != null &&
                      _dragOrigin == null)
                    ..._selectionControls(
                      cell: cell,
                      roomTop: roomTop,
                      floorTop: floorTop,
                      worldWidth: worldWidth,
                      roomBottom: roomBottom,
                    ),
                  if (!widget.editing)
                    for (final placement in _interactionPlacements(
                      cell: cell,
                      roomTop: roomTop,
                      floorTop: floorTop,
                      worldWidth: worldWidth,
                      roomBottom: roomBottom,
                    ))
                      Positioned.fromRect(
                        rect: placement.rect,
                        child: _RVInteractionButton(
                          key: ValueKey('rv-action-${placement.item.id}'),
                          label: placement.label,
                          onPressed: () =>
                              widget.onInteract?.call(placement.item),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  int _compareDepth(RVComponent a, RVComponent b) {
    if (a.surface != b.surface) return a.surface == RVSurface.wall ? -1 : 1;
    final depth = a.y.compareTo(b.y);
    return depth == 0 ? a.id.compareTo(b.id) : depth;
  }

  Rect _visualRect(
    RVComponent item,
    double cell,
    double roomTop,
    double floorTop,
  ) {
    final footprintWidth = item.width * cell;
    final width = footprintWidth * item.info.imageDisplayWidthScale;
    final bounds = item.info.imageContentBounds;
    final canvas = item.info.imageCanvasSize;
    final aspect = bounds.width <= 0 || canvas.width <= 0
        ? 1.0
        : (bounds.height * canvas.height) / (bounds.width * canvas.width);
    final height =
        (item.kind == RVComponentKind.flowerpot
            ? item.visualHeight * cell
            : width * aspect) *
        item.info.imageDisplayHeightScale;
    final baseY = item.surface == RVSurface.wall
        ? roomTop + (item.y + item.depth) * cell
        : floorTop + (item.y + item.depth) * cell;
    final left = item.x * cell + (footprintWidth - width) / 2;
    return Rect.fromLTWH(left, baseY - height, width, height);
  }

  Rect _footprintRect(
    RVComponent item,
    double cell,
    double roomTop,
    double floorTop,
  ) {
    final surfaceTop = item.surface == RVSurface.wall ? roomTop : floorTop;
    return Rect.fromLTWH(
      item.x * cell,
      surfaceTop + item.y * cell,
      item.width * cell,
      item.depth * cell,
    );
  }

  Rect _interactionAnchorRect(
    RVComponent item,
    double cell,
    double roomTop,
    double floorTop,
  ) {
    final visual = _visualRect(item, cell, roomTop, floorTop);
    if (item.kind != RVComponentKind.flowerpot) return visual;

    // 花盆使用固定畫布繪製，但不同成長階段實際可見的植株高度不同。
    // 按鈕以當前可見內容為錨點，才能停在植株上方；採收後也會自然
    // 回到空盆附近，而不是留在原本成熟植株的高度。
    final visibleTopFraction = _flowerpotVisibleTopFraction(
      item.plant?.stageAt(DateTime.now()),
    );
    return Rect.fromLTRB(
      visual.left,
      visual.top + visual.height * visibleTopFraction,
      visual.right,
      visual.bottom,
    );
  }

  Widget _furniture(
    RVComponent item,
    double cell,
    double roomTop,
    double floorTop,
  ) {
    final dragging = _dragOrigin?.id == item.id;
    final rect = dragging
        ? _visualRect(item, cell, roomTop, floorTop).shift(_dragVisualDelta)
        : _visualRect(item, cell, roomTop, floorTop);
    final preview = item.id == '__catalog_preview__';
    final active = widget.selectedId == item.id;
    final shadowWidth = item.width * cell * .92;
    final shadowHeight = (cell * .32).clamp(7.0, 18.0);
    return Positioned.fromRect(
      key: ValueKey(item.id),
      rect: rect,
      child: Opacity(
        opacity: preview
            ? (_valid ? .62 : .28)
            : widget.editing && widget.selectedId != null && !active
            ? .72
            : 1,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (item.surface == RVSurface.floor)
              Positioned(
                key: ValueKey('rv-ground-shadow-${item.id}'),
                left: (rect.width - shadowWidth) / 2,
                bottom: -shadowHeight * .55,
                width: shadowWidth,
                height: shadowHeight,
                child: const IgnorePointer(
                  child: CustomPaint(painter: _RVGroundShadowPainter()),
                ),
              ),
            Positioned.fill(child: RVFurnitureArt(component: item)),
          ],
        ),
      ),
    );
  }

  List<RVComponent> _hitItems(
    Offset point,
    double cell,
    double roomTop,
    double floorTop,
  ) {
    final hits =
        widget.components
            .where(
              (item) =>
                  _visualRect(item, cell, roomTop, floorTop).contains(point),
            )
            .toList()
          ..sort(_compareDepth);
    return hits.reversed.toList();
  }

  void _selectAt(Offset point, double cell, double roomTop, double floorTop) {
    final hits = _hitItems(point, cell, roomTop, floorTop);
    if (hits.isEmpty) {
      widget.onDeselect?.call();
      return;
    }
    final current = hits.indexWhere((item) => item.id == widget.selectedId);
    widget.onSelect(hits[current < 0 ? 0 : (current + 1) % hits.length]);
  }

  void _startMove(Offset point, double cell, double roomTop, double floorTop) {
    final hits = _hitItems(point, cell, roomTop, floorTop);
    if (hits.isEmpty) return;
    final selected = hits
        .where((item) => item.id == widget.selectedId)
        .firstOrNull;
    final item = selected ?? hits.first;
    widget.onSelect(item);
    _scrollAtStart = widget.controller.hasClients
        ? widget.controller.offset
        : 0;
    setState(() {
      _dragOrigin = item;
      _drag = item;
      _dragDistance = Offset.zero;
      _dragVisualDelta = Offset.zero;
      _valid = true;
    });
  }

  void _updateMove(
    DragUpdateDetails details, {
    required double cell,
    required double viewportWidth,
  }) {
    final origin = _dragOrigin;
    if (origin == null) return;
    _dragDistance += details.delta;
    final render = context.findRenderObject() as RenderBox?;
    final local =
        render?.globalToLocal(details.globalPosition).dx ?? viewportWidth / 2;
    final step = local < 36
        ? -10.0
        : local > viewportWidth - 36
        ? 10.0
        : 0.0;
    if (step != 0 && widget.controller.hasClients) {
      widget.controller.jumpTo(
        (widget.controller.offset + step).clamp(
          0.0,
          widget.controller.position.maxScrollExtent,
        ),
      );
    }
    final scrollDelta = widget.controller.hasClients
        ? widget.controller.offset - _scrollAtStart
        : 0.0;
    final candidate = RVSnapGrid.nearest(
      item: origin,
      deltaX: _dragDistance.dx + scrollDelta,
      deltaY: _dragDistance.dy,
      columnWidth: cell,
      wallRowHeight: cell,
      floorRowHeight: cell,
    );
    final nearest = _nearestValidPosition(candidate);
    setState(() {
      _dragVisualDelta = Offset(
        _dragDistance.dx + scrollDelta,
        _dragDistance.dy,
      );
      _drag = nearest ?? candidate;
      _valid = nearest != null;
    });
  }

  RVComponent? _nearestValidPosition(RVComponent target) {
    final rows = target.surface == RVSurface.wall
        ? RVComponent.wallRows
        : RVComponent.floorRows;
    RVComponent? best;
    var bestDistance = 1 << 30;
    for (var y = 0; y <= rows - target.depth; y++) {
      for (var x = 0; x <= RVComponent.columns - target.width; x++) {
        final candidate = target.moved(x, y);
        if (!RVComponent.canPlace(candidate, widget.components)) continue;
        final dx = x - target.x;
        final dy = y - target.y;
        final distance = dx * dx + dy * dy;
        if (distance < bestDistance) {
          best = candidate;
          bestDistance = distance;
        }
      }
    }
    return best;
  }

  void _finishMove() {
    final moved = _drag;
    if (moved != null && _valid) widget.onMove(moved);
    setState(() {
      _drag = null;
      _dragOrigin = null;
      _dragVisualDelta = Offset.zero;
    });
  }

  void _cancelMove() {
    if (_dragOrigin == null) return;
    setState(() {
      _drag = null;
      _dragOrigin = null;
      _dragVisualDelta = Offset.zero;
    });
  }

  void _previewCatalogDrop(
    DragTargetDetails<RVComponentInfo> details, {
    required double cell,
    required double roomTop,
    required double floorTop,
    required double viewportWidth,
  }) {
    final render = context.findRenderObject() as RenderBox?;
    if (render == null) return;
    final local = render.globalToLocal(details.offset);
    final step = local.dx < 36
        ? -10.0
        : local.dx > viewportWidth - 36
        ? 10.0
        : 0.0;
    if (step != 0 && widget.controller.hasClients) {
      widget.controller.jumpTo(
        (widget.controller.offset + step).clamp(
          0.0,
          widget.controller.position.maxScrollExtent,
        ),
      );
    }
    final info = details.data;
    final scroll = widget.controller.hasClients
        ? widget.controller.offset
        : 0.0;
    final x = ((local.dx + scroll) / cell - info.gridWidth / 2).round();
    final surfaceTop = info.surface == RVSurface.wall ? roomTop : floorTop;
    final y = ((local.dy - surfaceTop) / cell - info.gridDepth / 2).round();
    final rows = info.surface == RVSurface.wall
        ? RVComponent.wallRows
        : RVComponent.floorRows;
    final preview = RVComponent(
      id: '__catalog_preview__',
      kind: info.kind,
      surface: info.surface,
      x: x.clamp(0, RVComponent.columns - info.gridWidth),
      y: y.clamp(0, rows - info.gridDepth),
    );
    final valid =
        RVComponent.canAdd(info, widget.components) &&
        RVComponent.canPlace(preview, widget.components);
    if (_catalogPreview?.x != preview.x ||
        _catalogPreview?.y != preview.y ||
        _catalogPreview?.kind != preview.kind ||
        _valid != valid) {
      setState(() {
        _catalogPreview = preview;
        _valid = valid;
      });
    }
  }

  List<Widget> _selectionControls({
    required double cell,
    required double roomTop,
    required double floorTop,
    required double worldWidth,
    required double roomBottom,
  }) {
    final item = widget.components
        .where((component) => component.id == widget.selectedId)
        .firstOrNull;
    if (item == null) return const [];
    final rect = _footprintRect(item, cell, roomTop, floorTop);
    const control = 38.0;
    final centerX = rect.center.dx;
    final centerY = rect.center.dy;
    final upTop = math.max(roomTop + 42, rect.top - control - 5);
    final downTop = math.min(roomBottom - control, rect.bottom + 5);
    final left = math.max(0.0, rect.left - control - 5);
    final right = math.min(worldWidth - control, rect.right + 5);
    final toolbarLeft = (centerX - 64).clamp(4.0, worldWidth - 132.0);
    final toolbarTop = math.max(roomTop + 2, upTop - 42);
    final up = item.moved(item.x, item.y - 1);
    final down = item.moved(item.x, item.y + 1);
    final moveLeft = item.moved(item.x - 1, item.y);
    final moveRight = item.moved(item.x + 1, item.y);
    return [
      Positioned.fromRect(
        rect: rect,
        child: IgnorePointer(
          child: DecoratedBox(
            key: ValueKey('rv-selection-${item.id}'),
            decoration: BoxDecoration(
              border: Border.all(color: RVPalette.cream, width: 2),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
      Positioned(
        left: toolbarLeft,
        top: toolbarTop,
        width: 128,
        height: 36,
        child: _RVToolbarButton(onPressed: () => widget.onRemove?.call(item)),
      ),
      if (RVComponent.canPlace(up, widget.components))
        _arrow(
          left: centerX - control / 2,
          top: upTop,
          icon: Icons.keyboard_arrow_up_rounded,
          tooltip: '往後一格',
          onPressed: () => widget.onMove(up),
        ),
      if (RVComponent.canPlace(down, widget.components))
        _arrow(
          left: centerX - control / 2,
          top: downTop,
          icon: Icons.keyboard_arrow_down_rounded,
          tooltip: '往前一格',
          onPressed: () => widget.onMove(down),
        ),
      if (RVComponent.canPlace(moveLeft, widget.components))
        _arrow(
          left: left,
          top: centerY - control / 2,
          icon: Icons.keyboard_arrow_left_rounded,
          tooltip: '往左一格',
          onPressed: () => widget.onMove(moveLeft),
        ),
      if (RVComponent.canPlace(moveRight, widget.components))
        _arrow(
          left: right,
          top: centerY - control / 2,
          icon: Icons.keyboard_arrow_right_rounded,
          tooltip: '往右一格',
          onPressed: () => widget.onMove(moveRight),
        ),
    ];
  }

  Widget _arrow({
    required double left,
    required double top,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) => Positioned(
    left: left,
    top: top,
    width: 38,
    height: 38,
    child: Material(
      color: RVPalette.cream,
      shape: const CircleBorder(),
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: RVPalette.ink),
      ),
    ),
  );

  List<_ActionPlacement> _interactionPlacements({
    required double cell,
    required double roomTop,
    required double floorTop,
    required double worldWidth,
    required double roomBottom,
  }) {
    const height = 36.0;
    const gap = 7.0;
    const edgePadding = 4.0;
    const collisionPadding = 4.0;
    const maxRaisedLevels = 2;
    final occupied = <Rect>[];
    final result = <_ActionPlacement>[];
    final flowerpots =
        widget.components
            .where((item) => item.kind == RVComponentKind.flowerpot)
            .toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    final interactiveItems =
        widget.components
            .where(
              (item) => item.info.interaction != RVComponentInteraction.none,
            )
            .toList()
          ..sort((a, b) {
            final aAnchor = _interactionAnchorRect(a, cell, roomTop, floorTop);
            final bAnchor = _interactionAnchorRect(b, cell, roomTop, floorTop);
            final horizontal = aAnchor.center.dx.compareTo(bAnchor.center.dx);
            if (horizontal != 0) return horizontal;
            final vertical = aAnchor.top.compareTo(bAnchor.top);
            return vertical != 0 ? vertical : a.id.compareTo(b.id);
          });
    for (final item in interactiveItems) {
      final action = item.actionLabel(
        owner: widget.owner,
        viewerUid: widget.viewerUid,
        now: DateTime.now(),
      );
      if (action == null) continue;
      final label = item.kind == RVComponentKind.flowerpot
          ? '花盆 ${flowerpots.indexWhere((pot) => pot.id == item.id) + 1} · $action'
          : action;
      final labelPainter = TextPainter(
        text: TextSpan(text: label, style: _RVInteractionButton.labelStyle),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = (labelPainter.width.ceilToDouble() + 40)
          .clamp(84.0, math.min(180.0, worldWidth - 8))
          .toDouble();
      labelPainter.dispose();
      final furniture = _interactionAnchorRect(item, cell, roomTop, floorTop);
      final idealX = (furniture.center.dx - width / 2).clamp(
        edgePadding,
        worldWidth - width - edgePadding,
      );
      Rect? chosen;

      bool canUse(Rect candidate) {
        if (candidate.top < roomTop + edgePadding ||
            candidate.bottom > roomBottom - edgePadding) {
          return false;
        }
        return occupied.every(
          (other) => !other.inflate(collisionPadding).overlaps(candidate),
        );
      }

      // 嚴格固定順序：功能槽緊鄰上方，再有限次往上避讓。上方超出
      // 房車範圍或仍碰撞時，才改從緊鄰下方開始逐級往下。所有候選
      // 都維持水平置中，避免按鈕為了閃避而漂到其他功能槽旁邊。
      for (var level = 0; level <= maxRaisedLevels; level++) {
        final candidate = Rect.fromLTWH(
          idealX,
          furniture.top - height - gap - level * (height + collisionPadding),
          width,
          height,
        );
        if (canUse(candidate)) {
          chosen = candidate;
          break;
        }
      }

      if (chosen == null) {
        for (var level = 0; ; level++) {
          final top =
              furniture.bottom + gap + level * (height + collisionPadding);
          if (top + height > roomBottom - edgePadding) break;
          final candidate = Rect.fromLTWH(idealX, top, width, height);
          if (canUse(candidate)) {
            chosen = candidate;
            break;
          }
        }
      }
      if (chosen == null) continue;
      occupied.add(chosen);
      result.add(_ActionPlacement(item: item, label: label, rect: chosen));
    }
    return result;
  }
}

class _ActionPlacement {
  final RVComponent item;
  final String label;
  final Rect rect;
  const _ActionPlacement({
    required this.item,
    required this.label,
    required this.rect,
  });
}

class _RVInteractionButton extends StatelessWidget {
  static const labelStyle = TextStyle(
    color: RVPalette.ink,
    fontSize: 12,
    fontWeight: FontWeight.w600,
  );

  final String label;
  final VoidCallback onPressed;
  const _RVInteractionButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: RVPalette.cream.withValues(alpha: .25),
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: RVPalette.cream.withValues(alpha: .62),
            width: .7,
          ),
          boxShadow: const [
            BoxShadow(color: RVPalette.warmGlow, blurRadius: 10),
          ],
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: labelStyle,
        ),
      ),
    ),
  );
}

class _RVToolbarButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _RVToolbarButton({required this.onPressed});

  @override
  Widget build(BuildContext context) => Material(
    color: RVPalette.cream,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18)),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inventory_2_outlined, size: 17, color: RVPalette.ink),
            SizedBox(width: 6),
            Flexible(
              child: Text(
                '放回倉庫',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: RVPalette.ink, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class RVFurnitureArt extends StatelessWidget {
  final RVComponent component;
  const RVFurnitureArt({super.key, required this.component});

  @override
  Widget build(BuildContext context) {
    final info = component.info;
    if (component.kind == RVComponentKind.flowerpot) {
      return _RVFlowerpotArt(component: component);
    }
    if (component.kind == RVComponentKind.avatarProjector) {
      return RVAvatarProjectorArt(component: component);
    }
    if (component.kind == RVComponentKind.messageBoard) {
      return _RVMessageBoardArt(component: component);
    }
    if (info.graphicBuilder != null) return info.graphicBuilder!(context);
    final canvas = info.imageCanvasSize;
    final content = info.imageContentBounds;
    final bounds = Rect.fromLTRB(
      content.left * canvas.width,
      content.top * canvas.height,
      content.right * canvas.width,
      content.bottom * canvas.height,
    );
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox(
        width: bounds.width,
        height: bounds.height,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: -bounds.left,
                top: -bounds.top,
                width: canvas.width,
                height: canvas.height,
                child: Image.asset(
                  info.imagePath!,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.chair_outlined,
                    color: RVPalette.cream,
                    size: 400,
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

class _RVMessageBoardArt extends StatelessWidget {
  final RVComponent component;
  const _RVMessageBoardArt({required this.component});

  @override
  Widget build(BuildContext context) {
    final info = component.info;
    final canvas = info.imageCanvasSize;
    final content = info.imageContentBounds;
    final contentBounds = Rect.fromLTRB(
      content.left * canvas.width,
      content.top * canvas.height,
      content.right * canvas.width,
      content.bottom * canvas.height,
    );
    final writing = RVComponentCatalog.messageBoardWritingBounds;
    final writingBounds = Rect.fromLTRB(
      writing.left * canvas.width - contentBounds.left,
      writing.top * canvas.height - contentBounds.top,
      writing.right * canvas.width - contentBounds.left,
      writing.bottom * canvas.height - contentBounds.top,
    );

    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox(
        width: contentBounds.width,
        height: contentBounds.height,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: -contentBounds.left,
                top: -contentBounds.top,
                width: canvas.width,
                height: canvas.height,
                child: Image.asset(
                  info.imagePath!,
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => const Icon(
                    Icons.chair_outlined,
                    color: RVPalette.cream,
                    size: 400,
                  ),
                ),
              ),
              if (component.messageBoardText.isNotEmpty)
                Positioned.fromRect(
                  rect: writingBounds,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: switch (component.messageBoardTextAlignment) {
                        RVMessageBoardTextAlignment.left =>
                          Alignment.centerLeft,
                        RVMessageBoardTextAlignment.center => Alignment.center,
                        RVMessageBoardTextAlignment.right =>
                          Alignment.centerRight,
                      },
                      child: Text(
                        component.messageBoardText,
                        softWrap: false,
                        maxLines: null,
                        overflow: TextOverflow.visible,
                        textAlign: switch (component
                            .messageBoardTextAlignment) {
                          RVMessageBoardTextAlignment.left => TextAlign.left,
                          RVMessageBoardTextAlignment.center =>
                            TextAlign.center,
                          RVMessageBoardTextAlignment.right => TextAlign.right,
                        },
                        style: const TextStyle(
                          color: Color(0xffe6dfc7),
                          fontSize: 24,
                          height: 1.18,
                          letterSpacing: .35,
                        ),
                      ),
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

class _RVGroundShadowPainter extends CustomPainter {
  const _RVGroundShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: .24)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.2);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: size.width * .94,
        height: size.height * .48,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RVGroundShadowPainter oldDelegate) => false;
}

/// 在正方形倉庫格與資訊列中保留家具原始比例，不把場景用長畫布硬壓成方形。
class RVFurnitureThumbnail extends StatelessWidget {
  final RVComponent component;
  const RVFurnitureThumbnail({super.key, required this.component});

  @override
  Widget build(BuildContext context) {
    final widthFactor = switch (component.width) {
      >= 5 => 1.0,
      4 => .84,
      3 => .68,
      _ => .48,
    };
    if (component.kind != RVComponentKind.flowerpot) {
      final bounds = component.info.imageContentBounds;
      final canvas = component.info.imageCanvasSize;
      final aspectRatio = bounds.height <= 0
          ? 1.0
          : bounds.width * canvas.width / (bounds.height * canvas.height);
      return Center(
        child: FractionallySizedBox(
          widthFactor: widthFactor,
          child: AspectRatio(
            aspectRatio: aspectRatio,
            child: RVFurnitureArt(component: component),
          ),
        ),
      );
    }

    const virtualWidth = 200.0;
    final virtualHeight = component.visualHeight * 100;
    final stage = component.plant?.stageAt(DateTime.now());
    final cropTop = virtualHeight * _flowerpotVisibleTopFraction(stage);
    final visibleHeight = virtualHeight - cropTop;
    return Center(
      child: FractionallySizedBox(
        widthFactor: widthFactor,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: virtualWidth,
            height: visibleHeight,
            child: ClipRect(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    top: -cropTop,
                    width: virtualWidth,
                    height: virtualHeight,
                    child: RVFurnitureArt(component: component),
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

double _flowerpotVisibleTopFraction(RVPlantStage? stage) => switch (stage) {
  null => .73,
  RVPlantStage.seedling => .59,
  RVPlantStage.growing => .26,
  RVPlantStage.mature => .11,
  RVPlantStage.dead => .34,
};

class _RVFlowerpotArt extends StatelessWidget {
  final RVComponent component;
  const _RVFlowerpotArt({required this.component});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final plant = component.plant;
      final stage = plant?.stageAt(DateTime.now());
      return Stack(
        alignment: Alignment.bottomCenter,
        clipBehavior: Clip.none,
        children: [
          if (plant != null) _plant(plant, stage!, constraints),
          Positioned(
            left: constraints.maxWidth * .04,
            right: constraints.maxWidth * .04,
            bottom: 0,
            height: constraints.maxHeight * .27,
            child: _RVCroppedAsset(
              key: ValueKey('rv-pot-${component.id}'),
              path: component.info.imagePath!,
              contentBounds: component.info.imageContentBounds,
            ),
          ),
        ],
      );
    },
  );

  Widget _plant(
    RVPlantState plant,
    RVPlantStage stage,
    BoxConstraints constraints,
  ) {
    final height = constraints.maxHeight;
    final width = constraints.maxWidth;
    switch (stage) {
      case RVPlantStage.seedling:
        return Positioned(
          left: width * .29,
          right: width * .29,
          bottom: height * .20,
          height: height * .21,
          child: _RVCroppedAsset(
            key: ValueKey('rv-plant-${component.id}'),
            path: RVComponentCatalog.flowerpotSeedlingImage,
            contentBounds: RVComponentCatalog.flowerpotSeedlingImageBounds,
          ),
        );
      case RVPlantStage.growing:
        return Positioned(
          left: width * .15,
          right: width * .15,
          bottom: height * .20,
          height: height * .54,
          child: _RVCroppedAsset(
            key: ValueKey('rv-plant-${component.id}'),
            path: RVComponentCatalog.flowerpotGrowingImage,
            contentBounds: RVComponentCatalog.flowerpotGrowingImageBounds,
          ),
        );
      case RVPlantStage.mature:
        final scale = switch (plant.species) {
          RVPlantSpecies.redSpiderLily => 1.2,
          RVPlantSpecies.pinkTulip => 0.6,
          RVPlantSpecies.sunflower => 1.1,
          RVPlantSpecies.lily => 1.2,
          _ => 0.75,
        };

        return Positioned(
          left: width * .08,
          right: width * .08,
          top: height * .11,
          bottom: height * .20,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.bottomCenter,
            child: _RVCroppedAsset(
              key: ValueKey('rv-plant-${component.id}'),
              path: InventoryDictionary.get(plant.species.materialId).imagePath,
              contentBounds: RVComponentCatalog.flowerMaterialImageBoundsFor(
                plant.species.id,
              ),
            ),
          ),
        );
      case RVPlantStage.dead:
        return Positioned(
          left: width * .18,
          right: width * .18,
          top: height * .34,
          bottom: height * .20,
          child: _RVCroppedAsset(
            key: ValueKey('rv-plant-${component.id}'),
            path: RVComponentCatalog.flowerpotDeadImage,
            contentBounds: RVComponentCatalog.flowerpotDeadImageBounds,
          ),
        );
    }
  }
}

class _RVCroppedAsset extends StatelessWidget {
  final String path;
  final Rect contentBounds;
  const _RVCroppedAsset({
    super.key,
    required this.path,
    required this.contentBounds,
  });

  @override
  Widget build(BuildContext context) {
    const extent = 256.0;
    final bounds = Rect.fromLTRB(
      contentBounds.left * extent,
      contentBounds.top * extent,
      contentBounds.right * extent,
      contentBounds.bottom * extent,
    );
    return FittedBox(
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      child: SizedBox(
        width: bounds.width,
        height: bounds.height,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: -bounds.left,
                top: -bounds.top,
                width: extent,
                height: extent,
                child: Image.asset(
                  path,
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RVWallPainter extends CustomPainter {
  final double cell;
  final bool editing;
  final String style;
  const _RVWallPainter({
    required this.cell,
    required this.editing,
    required this.style,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = RVPalette.wall;
    canvas.drawRect(Offset.zero & size, p);
    _rvGrain(canvas, size, 27);
    if (editing) _drawSquareGrid(canvas, size, cell);
  }

  @override
  bool shouldRepaint(covariant _RVWallPainter old) =>
      old.cell != cell || old.editing != editing || old.style != style;
}

class _RVFloorPainter extends CustomPainter {
  final double cell;
  final bool editing;
  final String style;
  const _RVFloorPainter({
    required this.cell,
    required this.editing,
    required this.style,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = RVPalette.floor;
    canvas.drawRect(Offset.zero & size, p);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, 4),
      p..color = RVPalette.wood,
    );
    _rvGrain(canvas, size, 73);
    if (editing) _drawSquareGrid(canvas, size, cell);
  }

  @override
  bool shouldRepaint(covariant _RVFloorPainter old) =>
      old.cell != cell || old.editing != editing || old.style != style;
}

void _drawSquareGrid(Canvas canvas, Size size, double cell) {
  final p = Paint()
    ..color = RVPalette.cream.withValues(alpha: .24)
    ..strokeWidth = .8;
  for (var col = 1; col < RVComponent.columns; col++) {
    final x = col * cell;
    canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
  }
  final rows = (size.height / cell).round();
  for (var row = 1; row < rows; row++) {
    final y = row * cell;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
  }
}

void _rvGrain(Canvas canvas, Size size, int seed) {
  final random = math.Random(seed);
  final p = Paint()..color = RVPalette.ink.withValues(alpha: .035);
  for (var i = 0; i < 1200; i++) {
    canvas.drawCircle(
      Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      ),
      .45,
      p,
    );
  }
}
