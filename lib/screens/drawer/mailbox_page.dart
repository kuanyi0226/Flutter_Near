// lib/screens/mailbox_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../services/mail_service.dart';
import '../../materials/app_data.dart';
import 'package:intl/intl.dart';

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

    // 1. 基礎信紙主題色系配置
    Color bg = isPinkHeart ? const Color(0xFF2E151B) : const Color(0xFF1B110E);
    Color title = isPinkHeart ? Colors.pinkAccent : Colors.amber;
    Color subtitle = isPinkHeart && !isRead
        ? Colors.pink.shade200
        : Colors.amber.shade200;
    Color closeBorder = isPinkHeart
        ? Colors.pinkAccent.withValues(alpha: 0.3)
        : Colors.white24;
    Color closeText = isPinkHeart ? Colors.pink.shade100 : Colors.white54;
    Color unreadBorder = isPinkHeart
        ? Colors.pinkAccent.withValues(alpha: 0.5)
        : Colors.amber.withValues(alpha: 0.3);
    Color unreadDot = isPinkHeart ? Colors.pinkAccent : Colors.redAccent;

    // 2. 依據郵件本質決定左側 Icon 與高亮色彩
    IconData ic;
    Color icColor;

    if (mailType == MailType.reward.name) {
      ic = Icons.card_giftcard;
      icColor = isRead ? Colors.white38 : Colors.greenAccent;
    } else if (mailType == MailType.system.name) {
      ic = Icons.campaign;
      icColor = isRead ? Colors.white38 : Colors.redAccent;
    } else if (isPinkHeart) {
      ic = Icons.favorite;
      icColor = isRead ? Colors.white38 : Colors.pinkAccent;
    } else {
      ic = Icons.mail;
      icColor = isRead ? Colors.white38 : Colors.amber;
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

    // 🌟 修改：不再使用 BottomSheet，直接導向全新獨立的信件詳細頁面
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => MailDetailPage(mail: mail)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uid = AppData.stationUser?.uid ?? '';

    return Scaffold(
      backgroundColor: const Color(0xFF2E1A11),
      appBar: AppBar(
        title: const Text(
          '信箱',
          style: TextStyle(
            color: Colors.amber,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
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
                      child: CircularProgressIndicator(color: Colors.amber),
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
                        style: TextStyle(color: Colors.white54),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: allMails.length,
                    itemBuilder: (context, index) {
                      final mail = allMails[index];

                      // 🌟 調用結構化配置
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
                                content: Text('請先閱讀信件再進行刪除！'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return false;
                          }
                          if (mail.type == MailType.reward.name) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('包含獎勵的信件無法被刪除！'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return false;
                          }
                          return true;
                        },
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          decoration: BoxDecoration(
                            color: Colors.red.shade800,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.delete, color: Colors.white),
                        ),
                        onDismissed: (direction) {
                          MailService.deleteMail(mail.id, mail.isGlobal);
                        },
                        child: Card(
                          color: mail.isRead
                              ? Colors.brown.shade900.withValues(alpha: 0.5)
                              : Colors.brown.shade800,
                          elevation: mail.isRead ? 0 : 4,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: mail.isRead
                                  ? Colors.transparent
                                  : config.unreadBorderColor,
                            ),
                          ),
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 8,
                            ),
                            leading: Stack(
                              children: [
                                Icon(
                                  config.leadingIcon,
                                  color: config.iconColor,
                                  size: 30,
                                ),
                                if (!mail.isRead)
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    child: Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: config.unreadDotColor,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            title: Text(
                              mail.title,
                              style: TextStyle(
                                color: mail.isRead
                                    ? Colors.white70
                                    : Colors.white,
                                fontWeight: mail.isRead
                                    ? FontWeight.normal
                                    : FontWeight.bold,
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

    // 獲取結構化樣式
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
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Stack(
        children: [
          // 🌟 核心修改：將愛心浮水印不透明度調高至明顯的 0.12
          if (config.hasHeartWatermark) ...[
            Positioned(
              top: -10,
              right: -20,
              child: Icon(
                Icons.favorite,
                size: 160,
                color: Colors.pinkAccent.withValues(alpha: 0.12),
              ),
            ),
            Positioned(
              bottom: 140,
              left: -40,
              child: Icon(
                Icons.favorite,
                size: 130,
                color: Colors.pinkAccent.withValues(alpha: 0.12),
              ),
            ),
            Positioned(
              top: 260,
              right: 50,
              child: Icon(
                Icons.favorite,
                size: 90,
                color: Colors.pinkAccent.withValues(alpha: 0.12),
              ),
            ),
            Positioned(
              bottom: 30,
              right: 30,
              child: Icon(
                Icons.favorite,
                size: 60,
                color: Colors.pinkAccent.withValues(alpha: 0.12),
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
                          color: Colors.red.shade900,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '官方',
                          style: TextStyle(
                            color: Colors.white,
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
                    color: Colors.white54,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider(color: Colors.white12),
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
                          color: Colors.white,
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
                          ),
                          foregroundColor: config.closeButtonTextColor,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('關閉郵件'),
                      ),
                    ),
                    if (mail.type != MailType.reward.name) ...[
                      const SizedBox(width: 12),
                      TextButton.icon(
                        onPressed: () async {
                          await MailService.deleteMail(mail.id, mail.isGlobal);
                          if (context.mounted) Navigator.pop(context);
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('信件已徹底銷毀'),
                              backgroundColor: Colors.brown,
                            ),
                          );
                        },
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('刪除'),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white38,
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
