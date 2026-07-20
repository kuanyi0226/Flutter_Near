import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/coffee/cafe_interaction_action.dart';

class CafeInteractionOverlay extends StatefulWidget {
  final bool enabled;
  final bool hasPartner;
  final Future<bool> Function(CafeInteractionAction action) onAction;

  const CafeInteractionOverlay({
    super.key,
    required this.enabled,
    this.hasPartner = true,
    required this.onAction,
  });

  @override
  State<CafeInteractionOverlay> createState() => _CafeInteractionOverlayState();
}

class _CafeInteractionOverlayState extends State<CafeInteractionOverlay> {
  Timer? _feedbackTimer;
  CafeInteractionAction? _feedbackAction;
  bool _isSending = false;

  @override
  void dispose() {
    _feedbackTimer?.cancel();
    super.dispose();
  }

  Future<void> _trigger(CafeInteractionAction action) async {
    if (!widget.enabled || _isSending) return;
    setState(() => _isSending = true);
    var succeeded = false;
    try {
      succeeded = await widget.onAction(action);
    } catch (_) {
      succeeded = false;
    }
    if (!mounted) return;
    if (!succeeded) {
      setState(() => _isSending = false);
      return;
    }

    _feedbackTimer?.cancel();
    setState(() {
      _isSending = false;
      _feedbackAction = action;
    });
    _feedbackTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) setState(() => _feedbackAction = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: _feedbackAction == null
              ? const SizedBox(key: ValueKey('no_feedback'), height: 20)
              : Container(
                  key: ValueKey(_feedbackAction!.id),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF31504E).withValues(alpha: .72),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _actionIcon(_feedbackAction!),
                        color: const Color(0xFF9CEBE1),
                        size: 15,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _feedbackAction!.feedback,
                        style: const TextStyle(
                          color: Color(0xFFBFE9E4),
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        if (!widget.hasPartner)
          const Padding(
            padding: EdgeInsets.only(bottom: 2),
            child: Text(
              '等待對面座位入座後即可互動',
              style: TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 7,
          runSpacing: 5,
          children: [
            for (final action in CafeInteractionAction.values)
              _ActionButton(
                label: action.label,
                icon: _actionIcon(action),
                enabled: widget.enabled && !_isSending,
                onTap: () => _trigger(action),
              ),
          ],
        ),
      ],
    );
  }

  IconData _actionIcon(CafeInteractionAction action) {
    switch (action) {
      case CafeInteractionAction.wave:
        return Icons.waving_hand_outlined;
      case CafeInteractionAction.nod:
        return Icons.face_retouching_natural;
      case CafeInteractionAction.smile:
        return Icons.sentiment_satisfied_alt_rounded;
      case CafeInteractionAction.toast:
        return Icons.local_bar_outlined;
    }
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: enabled ? onTap : null,
      icon: Icon(icon, size: 17),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF98D8D3),
        side: const BorderSide(color: Color(0xFF4F7775)),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      ),
    );
  }
}
