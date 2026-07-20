import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/coffee/cafe_interaction_action.dart';

class CafeTableActionEffect extends StatefulWidget {
  final CafeInteractionAction action;
  final bool compact;
  final bool reducedMotion;

  const CafeTableActionEffect({
    super.key,
    required this.action,
    this.compact = false,
    this.reducedMotion = false,
  });

  @override
  State<CafeTableActionEffect> createState() => _CafeTableActionEffectState();
}

class _CafeTableActionEffectState extends State<CafeTableActionEffect>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = _color(widget.action);
    final size = widget.compact ? 29.0 : 48.0;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final progress = _controller.value;
          final fadeIn = (progress / .12).clamp(0.0, 1.0);
          final fadeOut = ((1 - progress) / .28).clamp(0.0, 1.0);
          final transform = widget.reducedMotion
              ? const _EffectTransform()
              : _transform(widget.action, progress);
          return Opacity(
            opacity: math.min(fadeIn, fadeOut),
            child: Transform.translate(
              offset: transform.offset,
              child: Transform.rotate(
                angle: transform.angle,
                child: Transform.scale(scale: transform.scale, child: child),
              ),
            ),
          );
        },
        child: Container(
          key: Key('cafe_table_effect_${widget.action.id}'),
          padding: EdgeInsets.symmetric(
            horizontal: widget.compact ? 5 : 9,
            vertical: widget.compact ? 5 : 7,
          ),
          decoration: BoxDecoration(
            color: const Color(0xE6211C19),
            borderRadius: BorderRadius.circular(widget.compact ? 20 : 14),
            border: Border.all(color: color.withValues(alpha: .8)),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: .45),
                blurRadius: widget.compact ? 8 : 15,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_icon(widget.action), color: color, size: size),
              if (!widget.compact) ...[
                const SizedBox(width: 6),
                Text(
                  widget.action.label,
                  style: TextStyle(
                    color: color,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  _EffectTransform _transform(CafeInteractionAction action, double progress) {
    switch (action) {
      case CafeInteractionAction.wave:
        return _EffectTransform(
          angle: math.sin(progress * math.pi * 6) * .22 * (1 - progress),
          offset: Offset(0, -10 * math.sin(progress * math.pi)),
        );
      case CafeInteractionAction.nod:
        return _EffectTransform(
          offset: Offset(0, math.sin(progress * math.pi * 4).abs() * 6),
        );
      case CafeInteractionAction.smile:
        return _EffectTransform(scale: 1 + math.sin(progress * math.pi) * .24);
      case CafeInteractionAction.toast:
        return _EffectTransform(
          angle: -.20 + Curves.easeInOut.transform(progress) * .40,
          offset: Offset(0, -12 * math.sin(progress * math.pi)),
          scale: 1 + math.sin(progress * math.pi) * .10,
        );
    }
  }

  IconData _icon(CafeInteractionAction action) {
    switch (action) {
      case CafeInteractionAction.wave:
        return Icons.waving_hand_rounded;
      case CafeInteractionAction.nod:
        return Icons.keyboard_arrow_down_rounded;
      case CafeInteractionAction.smile:
        return Icons.sentiment_satisfied_alt_rounded;
      case CafeInteractionAction.toast:
        return Icons.local_bar_rounded;
    }
  }

  Color _color(CafeInteractionAction action) {
    switch (action) {
      case CafeInteractionAction.wave:
        return const Color(0xFFE7C778);
      case CafeInteractionAction.nod:
        return const Color(0xFF8FDCD5);
      case CafeInteractionAction.smile:
        return const Color(0xFFE6A982);
      case CafeInteractionAction.toast:
        return const Color(0xFFB5BCE8);
    }
  }
}

class _EffectTransform {
  final Offset offset;
  final double angle;
  final double scale;

  const _EffectTransform({
    this.offset = Offset.zero,
    this.angle = 0,
    this.scale = 1,
  });
}
