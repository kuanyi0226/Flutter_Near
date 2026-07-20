import 'package:flutter/material.dart';

enum CafeSection { counter, dining }

class CafeNavigationBar extends StatelessWidget {
  final CafeSection selected;
  final ValueChanged<CafeSection> onSelected;

  const CafeNavigationBar({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        height: 54,
        padding: const EdgeInsets.all(6),
        color: const Color(0xFF211812),
        child: Row(
          children: [
            _SectionButton(
              label: '吧台',
              icon: Icons.coffee_maker_outlined,
              selected: selected == CafeSection.counter,
              onTap: () => onSelected(CafeSection.counter),
            ),
            const SizedBox(width: 8),
            _SectionButton(
              label: '用餐區',
              icon: Icons.table_restaurant_outlined,
              selected: selected == CafeSection.dining,
              onTap: () => onSelected(CafeSection.dining),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _SectionButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: selected ? const Color(0xFF755A36) : const Color(0xFF352922),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: const Color(0xFFE4C48C)),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
