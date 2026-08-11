// lib/screens/drawer/information_page.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:near/screens/drawer/terms_privacy_page.dart';
import 'package:near/screens/drawer/update_history_page.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';
import 'about_near_page.dart';

class RedeemClaimResult {
  final int coins;
  final int oldWorldGold;
  final Map<String, int> items;
  final int coinBalance;
  final int oldWorldGoldBalance;

  const RedeemClaimResult({
    required this.coins,
    required this.oldWorldGold,
    required this.items,
    required this.coinBalance,
    required this.oldWorldGoldBalance,
  });
}

// ============================================================================
// 🎁 兌換碼專屬 Service 邏輯
// ============================================================================
class RedeemService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// 執行兌換邏輯，回傳獲得的獎勵內容，若失敗則拋出 Exception
  static Future<RedeemClaimResult> claimRedeemCode(String code) async {
    final user = AppData.stationUser;
    if (user == null) throw Exception('尚未登入，無法兌換');
    if (code.trim().isEmpty) throw Exception('請輸入兌換碼');

    // 🛡️ 資料庫結構：official (Collection) -> redeem_id (Doc) -> codes (Subcollection) -> 具體兌換碼 (Doc)
    final codeRef = _firestore
        .collection('official')
        .doc('redeem_id')
        .collection('codes')
        .doc(code.trim());

    final userRef = _firestore.collection('users').doc(user.uid);

    final result = await _firestore.runTransaction((transaction) async {
      final codeSnap = await transaction.get(codeRef);

      // 1. 檢查兌換碼是否存在
      if (!codeSnap.exists) {
        throw Exception('兌換碼無效或不存在');
      }

      final data = codeSnap.data()!;
      final deadline = data['deadline'] is Timestamp
          ? data['deadline'] as Timestamp
          : null;
      final maxUsage = (data['max_usage'] as num?)?.toInt() ?? 0;
      final rawUsedBy = data['used_by'];
      final usedBy = rawUsedBy is List
          ? List<dynamic>.from(rawUsedBy)
          : <dynamic>[];

      final coinReward = (data['coin'] as num?)?.toInt() ?? 0;
      final oldWorldGoldReward = (data['old_world_gold'] as num?)?.toInt() ?? 0;
      final itemRewards = <String, int>{};
      final rawItems = data['items'];
      if (rawItems is Map) {
        for (final entry in rawItems.entries) {
          final itemId = entry.key.toString();
          final amount = (entry.value as num?)?.toInt() ?? 0;
          if (amount > 0) itemRewards[itemId] = amount;
        }
      }

      // 2. 檢查是否過期
      if (deadline != null && deadline.toDate().isBefore(DateTime.now())) {
        throw Exception('此兌換碼已經過期囉');
      }

      // 3. 檢查是否已被領完 (若 maxUsage > 0 才檢查限制)
      if (maxUsage > 0 && usedBy.length >= maxUsage) {
        throw Exception('此兌換碼已被兌換完畢');
      }

      // 4. 檢查自己是否已經領過
      if (usedBy.contains(user.uid)) {
        throw Exception('您已經兌換過這個序號了');
      }

      // 5. 確保有獎勵內容
      if (coinReward <= 0 && oldWorldGoldReward <= 0 && itemRewards.isEmpty) {
        throw Exception('此兌換碼內沒有任何獎勵');
      }

      // 6. 發放獎勵給使用者
      // 只有通過兌換碼檢查後才讀取使用者文件，無效或已領取的代碼不增加這次 read。
      final userSnap = await transaction.get(userRef);
      if (!userSnap.exists || userSnap.data() == null) {
        throw Exception('找不到使用者資料');
      }
      final userData = userSnap.data()!;
      final currentCoin = (userData['coin'] as num?)?.toInt() ?? 0;
      final currentOldWorldGold =
          (userData['old_world_gold'] as num?)?.toInt() ?? 0;
      final newCoinBalance = currentCoin + (coinReward > 0 ? coinReward : 0);
      final newOldWorldGoldBalance =
          currentOldWorldGold +
          (oldWorldGoldReward > 0 ? oldWorldGoldReward : 0);
      final userUpdates = <String, dynamic>{};

      if (coinReward > 0) {
        userUpdates['coin'] = newCoinBalance;
      }
      if (oldWorldGoldReward > 0) {
        userUpdates['old_world_gold'] = newOldWorldGoldBalance;
      }
      if (itemRewards.isNotEmpty) {
        final updatedInventory = Map<String, dynamic>.from(
          userData['inventory'] as Map? ?? const <String, dynamic>{},
        );
        for (final entry in itemRewards.entries) {
          final currentAmount =
              (updatedInventory[entry.key] as num?)?.toInt() ?? 0;
          updatedInventory[entry.key] = currentAmount + entry.value;
        }
        userUpdates['inventory'] = updatedInventory;
      }
      transaction.update(userRef, userUpdates);

      // 7. 將使用者的 ID 加入兌換碼的已領取清單中
      transaction.update(codeRef, {
        'used_by': FieldValue.arrayUnion([user.uid]),
      });

      return RedeemClaimResult(
        coins: coinReward > 0 ? coinReward : 0,
        oldWorldGold: oldWorldGoldReward > 0 ? oldWorldGoldReward : 0,
        items: Map<String, int>.unmodifiable(itemRewards),
        coinBalance: newCoinBalance,
        oldWorldGoldBalance: newOldWorldGoldBalance,
      );
    });

    AppData.stationUser = user.copyWith(
      coin: result.coinBalance,
      oldWorldGold: result.oldWorldGoldBalance,
    );
    return result;
  }
}

// ============================================================================
// 📱 更多資訊 介面 (Information Page)
// ============================================================================
class InformationPage extends StatefulWidget {
  const InformationPage({super.key});

  @override
  State<InformationPage> createState() => _InformationPageState();
}

class _InformationPageState extends State<InformationPage> {
  static final Uri _feedbackUri = Uri.https('near-6dcb3.web.app', '/feedback');
  static final Uri _instructionUri = Uri.https(
    'near-6dcb3.web.app',
    '/instruction',
  );

  void _showMessage(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppColors.titleText,
          ),
        ), // 💡 採用珍珠白
        backgroundColor: isError
            ? AppColors
                  .accentPink // 💡 錯誤改用代表溫馨警示的暖色調[cite: 32, 33]
            : AppColors.primaryBlue, // 💡 成功改用高質感科技藍[cite: 32, 33]
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      ),
    );
  }

  Future<void> _openFeedback() async {
    try {
      final launched = await launchUrl(
        _feedbackUri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (!launched && mounted) {
        _showMessage('無法開啟意見回饋頁面，請稍後再試。', isError: true);
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('無法開啟意見回饋頁面，請稍後再試。', isError: true);
    }
  }

  Future<void> _openInstruction() async {
    try {
      final launched = await launchUrl(
        _instructionUri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (!launched && mounted) {
        _showMessage('無法開啟使用教學頁面，請稍後再試。', isError: true);
      }
    } catch (_) {
      if (!mounted) return;
      _showMessage('無法開啟使用教學頁面，請稍後再試。', isError: true);
    }
  }

  // 顯示兌換碼輸入 Dialog
  Future<void> _showRedeemDialog() async {
    final TextEditingController codeController = TextEditingController();
    bool isRedeeming = false;

    await showDialog(
      context: context,
      barrierDismissible: false, // 避免點擊背景關閉[cite: 34]
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              backgroundColor:
                  AppColors.cardBackground, // 💡 套用設計規範深色材質[cite: 32, 33]
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  20.0,
                ), // 💡 統一 20.0 圓角[cite: 32]
              ),
              title: const Row(
                children: [
                  Icon(
                    Icons.card_giftcard_rounded,
                    color: AppColors.primaryBlue, // 💡 採用主要科技藍[cite: 33]
                  ),
                  SizedBox(width: 8),
                  Text(
                    '輸入兌換碼',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.titleText,
                    ), // 💡 採用珍珠白
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '輸入官方發布的活動序號，即可領取限定獎勵。',
                    style: TextStyle(
                      color: AppColors.bodyText,
                      fontSize: 13,
                      height: 1.5,
                    ), // 💡 採用內文灰與行高[cite: 32, 33]
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: codeController,
                    enabled: !isRedeeming,
                    style: const TextStyle(
                      color: AppColors.titleText,
                    ), // 💡 珍珠白輸入文字
                    textCapitalization:
                        TextCapitalization.characters, // 預設大寫[cite: 34]
                    decoration: InputDecoration(
                      hintText: '請輸入序號',
                      hintStyle: const TextStyle(color: AppColors.bodyText),
                      filled: true,
                      fillColor:
                          AppColors.backgroundDark, // 💡 使用較深背景突出輸入框[cite: 33]
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(
                          16.0,
                        ), // 💡 採用溫馨的 16.0 圓角[cite: 32]
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16.0),
                        borderSide: const BorderSide(color: Colors.transparent),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16.0),
                        borderSide: const BorderSide(
                          color: AppColors.primaryBlue,
                          width: 1.5,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                if (!isRedeeming)
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      '取消',
                      style: TextStyle(
                        color: AppColors.bodyText,
                        fontWeight: FontWeight.w600,
                      ), // 💡 採用內文灰[cite: 33]
                    ),
                  ),
                ElevatedButton(
                  onPressed: isRedeeming
                      ? null
                      : () async {
                          final code = codeController.text.trim();
                          if (code.isEmpty) return;

                          setStateDialog(() => isRedeeming = true);

                          try {
                            // 呼叫 Service 驗證並發放獎勵[cite: 34]
                            final rewards = await RedeemService.claimRedeemCode(
                              code,
                            );

                            if (!context.mounted) return;
                            Navigator.of(context).pop(); // 關閉 Dialog[cite: 34]

                            // 組合成功提示字串[cite: 34]
                            final rewardTexts = <String>[];
                            if (rewards.coins > 0) {
                              rewardTexts.add('${rewards.coins} 枚站緣幣');
                            }
                            if (rewards.oldWorldGold > 0) {
                              rewardTexts.add('${rewards.oldWorldGold} 枚舊世金');
                            }
                            for (final entry in rewards.items.entries) {
                              final item = InventoryDictionary.get(entry.key);
                              rewardTexts.add('${item.nameZh} ×${entry.value}');
                            }

                            _showMessage('兌換成功！獲得 ${rewardTexts.join('、')} 🎉');
                          } catch (e) {
                            setStateDialog(() => isRedeeming = false);
                            _showMessage(
                              e.toString().replaceAll('Exception: ', ''),
                              isError: true,
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor:
                        AppColors.primaryBlue, // 💡 主要科技藍[cite: 33]
                    foregroundColor:
                        AppColors.backgroundDark, // 💡 高對比反白文字[cite: 33]
                    disabledBackgroundColor: AppColors.primaryBlue.withOpacity(
                      0.3,
                    ),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        12.0,
                      ), // 💡 圓角化按鈕[cite: 32]
                    ),
                  ),
                  child: isRedeeming
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.backgroundDark, // 💡 高對比反白
                          ),
                        )
                      : const Text(
                          '兌換',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景[cite: 32]
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景[cite: 32]
        elevation: 0, //[cite: 34]
        centerTitle: true, //[cite: 34]
        title: const Text(
          '更多資訊',
          style: TextStyle(
            color: AppColors.titleText, // 💡 採用標題珍珠白[cite: 33]
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(
          color: AppColors.titleText,
        ), // 💡 採用珍珠白返回鍵[cite: 33]
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: 24,
          vertical: 16,
        ), // 💡 套用設計規範寬鬆邊距[cite: 32]
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            20.0,
          ), // 💡 依據設計規範大卡片統一使用 20.0 圓角[cite: 32]
          child: Material(
            color: AppColors.cardBackground, // 💡 套用設計規範卡片表面材質色[cite: 32, 33]
            elevation: 0, // 💡 移除舊版陰影，改用扁平化深色材質疊加[cite: 32]
            child: Column(
              children: [
                _buildListTile(
                  icon: Icons.card_giftcard_rounded,
                  title: '兌換碼',
                  iconColor: Colors.amber.shade600,
                  onTap: _showRedeemDialog,
                ),
                const Divider(height: 1, indent: 56, color: Colors.white10),
                _buildListTile(
                  icon: Icons.book,
                  title: 'Near使用教學',
                  iconColor: AppColors.primaryBlue,
                  onTap: _openInstruction,
                ),
                const Divider(height: 1, indent: 56, color: Colors.white10),
                _buildListTile(
                  icon: Icons.feedback_outlined,
                  title: '意見回饋',
                  iconColor: AppColors.primaryBlue,
                  onTap: _openFeedback,
                ),
                const Divider(
                  height: 1,
                  indent: 56,
                  color: Colors.white10,
                ), // 💡 採用極致暗邊界分割線
                _buildListTile(
                  icon: Icons.menu_book_rounded,
                  title: '關於 Near',
                  iconColor: AppColors.bodyText, // 💡 採用內文灰[cite: 33]
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AboutNearPage(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 56, color: Colors.white10),
                _buildListTile(
                  icon: Icons.gavel_rounded,
                  title: '服務條款與隱私權政策',
                  iconColor: AppColors.bodyText, // 💡 採用內文灰[cite: 33]
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TermsPrivacyPage(),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 56, color: Colors.white10),
                _buildListTile(
                  icon: Icons.system_update_alt_rounded,
                  title: 'App更新日記',
                  iconColor: AppColors.bodyText, // 💡 採用內文灰[cite: 33]
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const UpdateHistoryPage(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildListTile({
    required IconData icon,
    required String title,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: AppColors.backgroundDark, // 💡 設定列表圖示底色，使其具有視覺深度[cite: 33]
          borderRadius: BorderRadius.circular(10.0),
        ),
        child: Icon(icon, size: 20, color: iconColor),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: AppColors.titleText, // 💡 採用標題珍珠白[cite: 33]
        ),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppColors.bodyText,
      ), // 💡 次要箭頭採用內文灰[cite: 33]
      onTap: onTap,
    );
  }
}
