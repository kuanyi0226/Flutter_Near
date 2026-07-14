// lib/screens/mailbox_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/mail_service.dart';
import '../../materials/app_data.dart';
import 'package:intl/intl.dart';
import '../../materials/app_colors.dart';

/// 🌟 建立一個共用的信件模型，用來統合「私人信件」與「全服信件」
class MailItem {
  final String id;
  final String title;
  final String senderName;
  final String content;
  final bool isRead;
  final DateTime createdAt;
  final bool isGlobal;
  final String type;
  final String envelopeType;

  MailItem({
    required this.id,
    required this.title,
    required this.senderName,
    required this.content,
    required this.isRead,
    required this.createdAt,
    required this.isGlobal,
    required this.type,
    required this.envelopeType,
  });
}

/// 🌟 新增：結構化信紙樣式管理器（高擴充性設計，方便日後添加新款式）
class EnvelopeConfig {
  final Color backgroundColor;
  final Color titleColor;
  final Color subtitleColor;
  final Color closeButtonBorderColor;
  final Color closeButtonTextColor;
  final Color unreadBorderColor;
  final Color unreadDotColor;
  final IconData leadingIcon;
  final Color iconColor;
  final bool hasHeartWatermark;

  const EnvelopeConfig({
    required this.backgroundColor,
    required this.titleColor,
    required this.subtitleColor,
    required this.closeButtonBorderColor,
    required this.closeButtonTextColor,
    required this.unreadBorderColor,
    required this.unreadDotColor,
    required this.leadingIcon,
    required this.iconColor,
    this.hasHeartWatermark = false,
  });

  /// 依據信紙種類、郵件類型、已讀狀態與全域狀態快速獲取配置
  static EnvelopeConfig getConfig({
    required String envelopeType,
    required String mailType,
    required bool isRead,
    required bool isGlobal,
  }) {
    final bool isPinkHeart = envelopeType == 'pinkHeart';

    // 1. 基礎信紙主題色系配置 (微調為 Premium Dark Theme 配色)
    Color bg = isPinkHeart ? const Color(0xFF200F12) : AppColors.cardBackground;
    Color title = isPinkHeart ? AppColors.accentPink : AppColors.primaryBlue;
    Color subtitle = isPinkHeart && !isRead
        ? AppColors.accentPink.withOpacity(0.8)
        : AppColors.bodyText;
    Color closeBorder = isPinkHeart
        ? AppColors.accentPink.withOpacity(0.3)
        : Colors.white12;
    Color closeText = isPinkHeart
        ? AppColors.accentPink.withOpacity(0.9)
        : AppColors.bodyText;
    Color unreadBorder = isPinkHeart
        ? AppColors.accentPink.withOpacity(0.4)
        : AppColors.primaryBlue.withOpacity(0.3);
    Color unreadDot = isPinkHeart
        ? AppColors.accentPink
        : AppColors.primaryBlue;

    // 2. 依據郵件本質決定左側 Icon 與高亮色彩
    IconData ic;
    Color icColor;

    if (mailType == MailType.reward.name) {
      ic = Icons.card_giftcard;
      icColor = isRead
          ? AppColors.bodyText.withOpacity(0.5)
          : const Color(0xFF4DFF94); // 鮮亮科技綠
    } else if (mailType == MailType.system.name) {
      ic = Icons.campaign;
      icColor = isRead
          ? AppColors.bodyText.withOpacity(0.5)
          : AppColors.accentPink;
    } else if (isPinkHeart) {
      ic = Icons.favorite;
      icColor = isRead
          ? AppColors.bodyText.withOpacity(0.5)
          : AppColors.accentPink;
    } else {
      ic = Icons.mail;
      icColor = isRead
          ? AppColors.bodyText.withOpacity(0.5)
          : AppColors.primaryBlue;
    }

    return EnvelopeConfig(
      backgroundColor: bg,
      titleColor: title,
      subtitleColor: subtitle,
      closeButtonBorderColor: closeBorder,
      closeButtonTextColor: closeText,
      unreadBorderColor: unreadBorder,
      unreadDotColor: unreadDot,
      leadingIcon: ic,
      iconColor: icColor,
      hasHeartWatermark: isPinkHeart,
    );
  }
}

class MailboxPage extends StatelessWidget {
  const MailboxPage({super.key});

  void _openMail(BuildContext context, MailItem mail) {
    if (!mail.isRead) {
      MailService.markAsRead(mail.id, mail.isGlobal);
    }

    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => MailDetailPage(mail: mail)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = AppData.stationUser?.uid ?? '';

    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 改用全域高質感暗色底座
      appBar: AppBar(
        title: const Text(
          '信箱',
          style: TextStyle(
            color: AppColors.titleText, // 💡 採用標題珍珠白
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.titleText),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('official')
            .doc('global_mails')
            .collection('mails')
            .snapshots(),
        builder: (context, globalSnap) {
          return StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .collection('mailbox')
                .snapshots(),
            builder: (context, privateSnap) {
              return StreamBuilder<DocumentSnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('users')
                    .doc(uid)
                    .snapshots(),
                builder: (context, userSnap) {
                  if (!globalSnap.hasData ||
                      !privateSnap.hasData ||
                      !userSnap.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(
                          AppColors.primaryBlue,
                        ),
                      ),
                    );
                  }

                  final userData =
                      userSnap.data!.data() as Map<String, dynamic>? ?? {};
                  final List<dynamic> readGlobals =
                      userData['readGlobalMails'] ?? [];
                  final List<dynamic> deletedGlobals =
                      userData['deletedGlobalMails'] ?? [];

                  List<MailItem> allMails = [];

                  for (var doc in globalSnap.data!.docs) {
                    if (deletedGlobals.contains(doc.id)) continue;
                    final data = doc.data() as Map<String, dynamic>;
                    allMails.add(
                      MailItem(
                        id: doc.id,
                        title: data['title'] ?? '系統公告',
                        senderName: data['senderName'] ?? 'SHELTER 官方',
                        content: data['content'] ?? '',
                        isRead: readGlobals.contains(doc.id),
                        createdAt:
                            (data['createdAt'] as Timestamp?)?.toDate() ??
                            DateTime.now(),
                        isGlobal: true,
                        type: data['type'] ?? MailType.system.name,
                        envelopeType: data['envelopeType'] ?? 'basic',
                      ),
                    );
                  }

                  for (var doc in privateSnap.data!.docs) {
                    final data = doc.data() as Map<String, dynamic>;
                    allMails.add(
                      MailItem(
                        id: doc.id,
                        title: data['title'] ?? '無主旨',
                        senderName: data['senderName'] ?? '系統',
                        content: data['content'] ?? '',
                        isRead: data['isRead'] ?? false,
                        createdAt:
                            (data['createdAt'] as Timestamp?)?.toDate() ??
                            DateTime.now(),
                        isGlobal: false,
                        type: data['type'] ?? MailType.userMsg.name,
                        envelopeType: data['envelopeType'] ?? 'basic',
                      ),
                    );
                  }

                  allMails.sort((a, b) => b.createdAt.compareTo(a.createdAt));

                  if (allMails.isEmpty) {
                    return const Center(
                      child: Text(
                        '收件匣是空的...',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.bodyText),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ), // 💡 採用標準邊距
                    itemCount: allMails.length,
                    itemBuilder: (context, index) {
                      final mail = allMails[index];

                      final config = EnvelopeConfig.getConfig(
                        envelopeType: mail.envelopeType,
                        mailType: mail.type,
                        isRead: mail.isRead,
                        isGlobal: mail.isGlobal,
                      );

                      return Dismissible(
                        key: Key(mail.id),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (direction) async {
                          if (!mail.isRead) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  '請先閱讀信件再進行刪除！',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                backgroundColor: AppColors.accentPink,
                              ),
                            );
                            return false;
                          }
                          if (mail.type == MailType.reward.name) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  '包含獎勵的信件無法被刪除！',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                backgroundColor: AppColors.accentPink,
                              ),
                            );
                            return false;
                          }
                          return true;
                        },
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 24),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3A1A1A), // 💡 微暗暗酒紅色
                            borderRadius: BorderRadius.circular(16.0),
                          ),
                          child: const Icon(
                            Icons.delete_sweep_rounded,
                            color: AppColors.accentPink,
                          ),
                        ),
                        onDismissed: (direction) {
                          MailService.deleteMail(mail.id, mail.isGlobal);
                        },
                        child: Card(
                          color: mail.isRead
                              ? AppColors.cardBackground.withOpacity(
                                  0.5,
                                ) // 💡 使用 cardBackground
                              : AppColors.cardBackground,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              20.0,
                            ), // 💡 統一 20.0 溫馨圓角
                            side: BorderSide(
                              color: mail.isRead
                                  ? Colors.transparent
                                  : config.unreadBorderColor,
                              width: 1.2,
                            ),
                          ),
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            leading: Stack(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: config.iconColor.withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    config.leadingIcon,
                                    color: config.iconColor,
                                    size: 24,
                                  ),
                                ),
                                if (!mail.isRead)
                                  Positioned(
                                    right: 2,
                                    top: 2,
                                    child: Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: config.unreadDotColor,
                                        shape: BoxShape.circle,
                                        boxShadow: [
                                          BoxShadow(
                                            color: config.unreadDotColor
                                                .withOpacity(0.6),
                                            blurRadius: 6,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            title: Text(
                              mail.title,
                              style: TextStyle(
                                color: mail.isRead
                                    ? AppColors.bodyText
                                    : AppColors.titleText,
                                fontWeight: mail.isRead
                                    ? FontWeight.normal
                                    : FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4.0),
                              child: Text(
                                mail.senderName,
                                style: TextStyle(
                                  color: config.subtitleColor,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            onTap: () => _openMail(context, mail),
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}

/// 🌟 新增：獨立信件詳細閱讀頁面 (Push Route Pattern)
class MailDetailPage extends StatelessWidget {
  final MailItem mail;
  const MailDetailPage({super.key, required this.mail});

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(mail.createdAt);
    final messenger = ScaffoldMessenger.of(context);

    final config = EnvelopeConfig.getConfig(
      envelopeType: mail.envelopeType,
      mailType: mail.type,
      isRead: mail.isRead,
      isGlobal: mail.isGlobal,
    );

    return Scaffold(
      backgroundColor: config.backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.titleText),
      ),
      body: Stack(
        children: [
          // 🌟 將愛心浮水印不透明度調高至明顯的 0.12 (維持與原本同樣邏輯)
          if (config.hasHeartWatermark) ...[
            Positioned(
              top: -10,
              right: -20,
              child: Icon(
                Icons.favorite,
                size: 160,
                color: AppColors.accentPink.withOpacity(0.12),
              ),
            ),
            Positioned(
              bottom: 140,
              left: -40,
              child: Icon(
                Icons.favorite,
                size: 130,
                color: AppColors.accentPink.withOpacity(0.12),
              ),
            ),
            Positioned(
              top: 260,
              right: 50,
              child: Icon(
                Icons.favorite,
                size: 90,
                color: AppColors.accentPink.withOpacity(0.12),
              ),
            ),
            Positioned(
              bottom: 30,
              right: 30,
              child: Icon(
                Icons.favorite,
                size: 60,
                color: AppColors.accentPink.withOpacity(0.12),
              ),
            ),
          ],

          // 信件主體內容
          Padding(
            padding: const EdgeInsets.only(
              left: 24,
              right: 24,
              bottom: 24,
              top: 10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (mail.isGlobal)
                      Container(
                        margin: const EdgeInsets.only(right: 8, top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accentPink.withOpacity(
                            0.2,
                          ), // 💡 官方改用帶有透感的高質感紅粉標籤
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: AppColors.accentPink.withOpacity(0.5),
                          ),
                        ),
                        child: const Text(
                          '官方',
                          style: TextStyle(
                            color: AppColors.accentPink,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    Expanded(
                      child: Text(
                        mail.title,
                        style: TextStyle(
                          color: config.titleColor,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '寄件人: ${mail.senderName}\n時間: $dateStr',
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider(color: Colors.white10),
                ),

                // 內文滾動區域
                Expanded(
                  child: SizedBox(
                    width: double.infinity,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Text(
                        mail.content,
                        style: const TextStyle(
                          color: AppColors.titleText,
                          fontSize: 16,
                          height: 1.6,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // 底部低調控制列
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: config.closeButtonBorderColor,
                            width: 1.2,
                          ),
                          foregroundColor: config.closeButtonTextColor,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              16.0,
                            ), // 💡 採用溫馨 16.0 圓角
                          ),
                        ),
                        child: const Text(
                          '關閉郵件',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ),
                    if (mail.type != MailType.reward.name) ...[
                      const SizedBox(width: 12),
                      TextButton.icon(
                        onPressed: () async {
                          await MailService.deleteMail(mail.id, mail.isGlobal);
                          if (context.mounted) Navigator.pop(context);
                          messenger.showSnackBar(
                            SnackBar(
                              content: const Text(
                                '信件已徹底銷毀',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              backgroundColor: AppColors.cardBackground,
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12.0),
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('刪除'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.bodyText,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
