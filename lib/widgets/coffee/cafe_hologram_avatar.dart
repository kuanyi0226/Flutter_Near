import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../models/coffee/cafe_seat_state.dart';
import '../../services/avatar_cache_manager.dart';

class CafeHologramAvatar extends StatefulWidget {
  final CafeSeatState seat;
  final bool isCurrentUser;
  final bool animationsEnabled;
  final bool reducedMotion;
  final bool showName;

  const CafeHologramAvatar({
    super.key,
    required this.seat,
    required this.isCurrentUser,
    required this.animationsEnabled,
    required this.reducedMotion,
    this.showName = false,
  });

  @override
  State<CafeHologramAvatar> createState() => _CafeHologramAvatarState();
}

class _CafeHologramAvatarState extends State<CafeHologramAvatar>
    with TickerProviderStateMixin {
  late final AnimationController _arrivalController;
  late final AnimationController _actionController;
  DateTime? _handledActionAt;

  @override
  void initState() {
    super.initState();
    _arrivalController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    )..forward();
    _actionController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 560),
    );
    _handledActionAt = widget.animationsEnabled ? null : widget.seat.actionAt;
    _playNewAction();
  }

  @override
  void didUpdateWidget(covariant CafeHologramAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.animationsEnabled) {
      _handledActionAt = widget.seat.actionAt;
      _actionController.reset();
      return;
    }
    _playNewAction();
  }

  void _playNewAction() {
    if (widget.reducedMotion ||
        !widget.animationsEnabled ||
        !widget.seat.actionIsNewerThan(_handledActionAt)) {
      return;
    }
    _handledActionAt = widget.seat.actionAt;
    _actionController.forward(from: 0);
  }

  @override
  void dispose() {
    _arrivalController.dispose();
    _actionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.isCurrentUser
        ? const Color(0xFF9CEBE1)
        : const Color(0xFF64B9C2);
    return AnimatedBuilder(
      animation: Listenable.merge([_arrivalController, _actionController]),
      builder: (context, child) {
        final arrival = Curves.easeOut.transform(_arrivalController.value);
        final action = Curves.easeInOut.transform(_actionController.value);
        final nod = widget.seat.lastAction == 'nod'
            ? (action < .5 ? action : 1 - action) * 8
            : 0.0;
        final toast = widget.seat.lastAction == 'toast'
            ? (action < .5 ? action : 1 - action) * 10
            : 0.0;
        final wave = widget.seat.lastAction == 'wave'
            ? (action < .5 ? action : 1 - action) * 7
            : 0.0;
        final smileScale = widget.seat.lastAction == 'smile'
            ? 1 + (action < .5 ? action : 1 - action) * .24
            : 1.0;
        return Opacity(
          opacity: arrival.clamp(0, 1),
          child: Transform.scale(
            scale: smileScale,
            child: Transform.translate(
              offset: Offset(toast + wave, 8 * (1 - arrival) + nod),
              child: child,
            ),
          ),
        );
      },
      child: SizedBox(
        width: widget.showName ? 72 : 34,
        height: widget.showName ? 52 : 34,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 1.5),
                boxShadow: [
                  BoxShadow(color: color.withValues(alpha: .40), blurRadius: 9),
                ],
              ),
              child: ClipOval(child: _avatar(color)),
            ),
            if (widget.showName) ...[
              const SizedBox(height: 3),
              Container(
                constraints: const BoxConstraints(maxWidth: 72),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xDD171A19),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: color.withValues(alpha: .45)),
                ),
                child: Text(
                  widget.seat.userName.trim().isEmpty
                      ? '過客'
                      : widget.seat.userName.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontSize: 8,
                    height: 1.1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _avatar(Color color) {
    final url = widget.seat.avatarUrl;
    if (url == null || url.isEmpty) {
      return ColoredBox(
        color: color.withValues(alpha: .12),
        child: Icon(Icons.face_rounded, color: color, size: 19),
      );
    }
    return ColorFiltered(
      colorFilter: ColorFilter.mode(
        color.withValues(alpha: .8),
        BlendMode.modulate,
      ),
      child: CachedNetworkImage(
        imageUrl: url,
        cacheManager: NearAvatarCacheManager.instance,
        fit: BoxFit.cover,
        placeholder: (_, _) => ColoredBox(color: color.withValues(alpha: .12)),
        errorWidget: (_, _, _) => ColoredBox(
          color: color.withValues(alpha: .12),
          child: Icon(Icons.face_rounded, color: color, size: 19),
        ),
      ),
    );
  }
}
