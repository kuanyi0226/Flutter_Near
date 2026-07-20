import 'package:flutter/material.dart';

import '../../models/coffee/cafe_menu_item.dart';

class CafeMenuSheet extends StatelessWidget {
  const CafeMenuSheet({super.key});

  static Future<CafeMenuItem?> show(BuildContext context) {
    return showModalBottomSheet<CafeMenuItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF211A16),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => const SafeArea(child: CafeMenuSheet()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .72,
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
        children: [
          const Text(
            '選一份甜點，再找個位置坐下',
            style: TextStyle(
              color: Color(0xFFE6C78F),
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            '付款成功後才會占用座位；正常離席不退款。',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 14),
          for (final item in CafeMenuItem.diningMenu)
            Card(
              color: const Color(0xFF352A23),
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                minVerticalPadding: 12,
                leading: const Icon(
                  Icons.bakery_dining_outlined,
                  color: Color(0xFFD3AB69),
                ),
                title: Text(
                  item.nameZh,
                  style: const TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  '${item.description}\n可停留 ${item.seatDuration.inMinutes} 分鐘',
                  style: const TextStyle(color: Colors.white60, height: 1.35),
                ),
                isThreeLine: true,
                trailing: Text(
                  '${item.price} 幣',
                  style: const TextStyle(
                    color: Color(0xFFE6C78F),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onTap: () => Navigator.pop(context, item),
              ),
            ),
        ],
      ),
    );
  }
}
