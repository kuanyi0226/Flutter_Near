import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../materials/inventory_dictionary.dart';

Future<void> showInventoryItemInfoDialog(
  BuildContext context,
  InventoryItemDef item,
) {
  final category = item.id.startsWith('[material]')
      ? '素材'
      : item.id.startsWith('[decoration]')
      ? '房車裝飾'
      : '道具';

  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: AppColors.cardBackground,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4),
        side: BorderSide(color: AppColors.primaryBlue.withValues(alpha: .42)),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 360,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * .72,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 118,
                child: item.imagePath.isEmpty
                    ? const _InventoryItemImageFallback()
                    : Image.asset(
                        item.imagePath,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) =>
                            const _InventoryItemImageFallback(),
                      ),
              ),
              const SizedBox(height: 14),
              Text(
                item.nameZh,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.titleText,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.nameEn,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.primaryBlue,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                category,
                style: TextStyle(
                  color: AppColors.bodyText.withValues(alpha: .8),
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  item.description,
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 13,
                    height: 1.55,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('關閉'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _InventoryItemImageFallback extends StatelessWidget {
  const _InventoryItemImageFallback();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.backgroundDark,
      child: Center(
        child: Icon(
          Icons.inventory_2_outlined,
          color: AppColors.bodyText,
          size: 42,
        ),
      ),
    );
  }
}
