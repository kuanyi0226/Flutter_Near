// lib/screens/drawer/information_page.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/auth_service.dart'; // 用於更新本地金幣快取

// ============================================================================
// 🎁 兌換碼專屬 Service 邏輯
// ============================================================================
class RedeemService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// 執行兌換邏輯，回傳獲得的獎勵內容，若失敗則拋出 Exception
  static Future<Map<String, int>> claimRedeemCode(String code) async {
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

    return await _firestore.runTransaction((transaction) async {
      final codeSnap = await transaction.get(codeRef);
      final userSnap = await transaction.get(userRef);

      // 1. 檢查兌換碼是否存在
      if (!codeSnap.exists) {
        throw Exception('兌換碼無效或不存在');
      }

      final data = codeSnap.data()!;
      final Timestamp? deadline = data['deadline'];
      final int maxUsage = data['max_usage'] ?? 0; // 0 代表無限次數
      final List<dynamic> usedBy = data['used_by'] ?? [];

      final int coinReward = data['coin'] ?? 0;
      final int paintDropReward = data['paintDrops'] ?? 0;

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
      if (coinReward == 0 && paintDropReward == 0) {
        throw Exception('此兌換碼內沒有任何獎勵');
      }

      // 6. 發放獎勵給使用者
      Map<String, dynamic> userUpdates = {};
      if (coinReward > 0) {
        userUpdates['coin'] = FieldValue.increment(coinReward);
      }
      if (paintDropReward > 0) {
        userUpdates['paintDrops'] = FieldValue.increment(paintDropReward);
      }
      transaction.update(userRef, userUpdates);

      // 7. 將使用者的 ID 加入兌換碼的已領取清單中
      transaction.update(codeRef, {
        'used_by': FieldValue.arrayUnion([user.uid]),
      });

      return {'coin': coinReward, 'paintDrops': paintDropReward};
    });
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
  void _showMessage(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: isError
            ? Colors.redAccent.shade400
            : Colors.cyan.shade800,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      ),
    );
  }

  // 顯示兌換碼輸入 Dialog
  Future<void> _showRedeemDialog() async {
    final TextEditingController codeController = TextEditingController();
    bool isRedeeming = false;

    await showDialog(
      context: context,
      barrierDismissible: false, // 避免點擊背景關閉
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateDialog) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: const Row(
                children: [
                  Icon(
                    Icons.card_giftcard_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  SizedBox(width: 8),
                  Text('輸入兌換碼', style: TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '輸入官方發布的活動序號，即可領取限定獎勵。',
                    style: TextStyle(color: AppColors.bodyText, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: codeController,
                    enabled: !isRedeeming,
                    textCapitalization: TextCapitalization.characters, // 預設大寫
                    decoration: InputDecoration(
                      hintText: '請輸入序號',
                      filled: true,
                      fillColor: Colors.grey.shade100,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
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
                      style: TextStyle(color: Colors.grey),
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
                            // 呼叫 Service 驗證並發放獎勵
                            final rewards = await RedeemService.claimRedeemCode(
                              code,
                            );

                            // 更新本地前端快取
                            if (rewards['coin']! > 0) {
                              await AuthService.incrementUserCoin(
                                amount: rewards['coin']!,
                              );
                            }

                            if (!context.mounted) return;
                            Navigator.of(context).pop(); // 關閉 Dialog

                            // 組合成功提示字串
                            List<String> rewardTexts = [];
                            if (rewards['coin']! > 0) {
                              rewardTexts.add('${rewards['coin']} 枚站緣幣');
                            }
                            if (rewards['paintDrops']! > 0) {
                              rewardTexts.add('${rewards['paintDrops']} 滴顏料');
                            }

                            _showMessage(
                              '兌換成功！獲得 ${rewardTexts.join(' 及 ')} 🎉',
                            );
                          } catch (e) {
                            setStateDialog(() => isRedeeming = false);
                            _showMessage(
                              e.toString().replaceAll('Exception: ', ''),
                              isError: true,
                            );
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: isRedeeming
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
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
      backgroundColor: AppColors.backgroundIvory,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundIvory,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          '更多資訊',
          style: TextStyle(
            color: AppColors.titleText,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.titleText),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Material(
            color: Colors.white,
            elevation: 4,
            shadowColor: AppColors.softShadow,
            borderRadius: BorderRadius.circular(24),
            child: Column(
              children: [
                _buildListTile(
                  icon: Icons.card_giftcard_rounded,
                  title: '兌換碼',
                  iconColor: Colors.amber.shade600,
                  onTap: _showRedeemDialog,
                ),
                const Divider(height: 1, indent: 56, color: Colors.black12),
                _buildListTile(
                  icon: Icons.menu_book_rounded,
                  title: '關於 Near',
                  iconColor: AppColors.titleText,
                  onTap: () => _showMessage('即將開放...'),
                ),
                const Divider(height: 1, indent: 56, color: Colors.black12),
                _buildListTile(
                  icon: Icons.gavel_rounded,
                  title: '服務條款與隱私權',
                  iconColor: AppColors.titleText,
                  onTap: () => _showMessage('即將開放...'),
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
          color: AppColors.backgroundIvory,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: iconColor),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: AppColors.titleText,
        ),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: Colors.black38),
      onTap: onTap,
    );
  }
}
