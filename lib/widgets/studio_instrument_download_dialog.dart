import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../services/station/radio_service.dart';

Future<bool> showStudioInstrumentDownloadDialog(
  BuildContext context,
  List<StudioInstrumentDefinition> instruments,
) async {
  if (!context.mounted || instruments.isEmpty) return false;
  final totalFiles = instruments.fold<int>(
    0,
    (total, instrument) => total + instrument.files.length,
  );

  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: AppColors.cardBackground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            icon: const Icon(
              Icons.download_rounded,
              color: AppColors.primaryBlue,
              size: 38,
            ),
            title: const Text(
              '需要下載樂器音檔',
              style: TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  '這張黑膠使用的部分音色尚未儲存在本機。是否現在下載？下載完成後會保留在本機供之後播放。',
                  style: TextStyle(color: AppColors.bodyText, height: 1.5),
                ),
                const SizedBox(height: 12),
                for (final instrument in instruments)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '• ${instrument.nameZh}（${instrument.files.length} 個音檔）',
                      style: const TextStyle(
                        color: AppColors.titleText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  '合計 $totalFiles 個音檔；建議使用穩定網路。',
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('稍後'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                icon: const Icon(Icons.download_rounded, size: 18),
                label: const Text('下載並播放'),
              ),
            ],
          );
        },
      ) ??
      false;
}
