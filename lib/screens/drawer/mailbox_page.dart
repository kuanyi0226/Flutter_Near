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

  MailItem({
    required this.id,
    required this.title,
    required this.senderName,
    required this.content,
    required this.isRead,
    required this.createdAt,
    required this.isGlobal,
    required this.type,
  });
}

class MailboxPage extends StatelessWidget {
  const MailboxPage({super.key});

  void _openMail(BuildContext context, MailItem mail) {
    if (!mail.isRead) {
      MailService.markAsRead(mail.id, mail.isGlobal);
    }

    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(mail.createdAt);
    final messenger = ScaffoldMessenger.of(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1B110E),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            top: 30,
            left: 24,
            right: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (mail.isGlobal)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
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
                      style: const TextStyle(
                        color: Colors.amber,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '寄件人: ${mail.senderName}\n時間: $dateStr',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(color: Colors.white24),
              ),
              Text(
                mail.content,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 40),

              // 🌟 底部操作按鈕區
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.white24),
                        foregroundColor: Colors.white54,
                      ),
                      child: const Text('關閉郵件'),
                    ),
                  ),
                  // 🌟 判斷：如果不是獎勵信件，才顯示刪除按鈕
                  if (mail.type != MailType.reward.name) ...[
                    const SizedBox(width: 8),
                    // 🌟 優化：改成低調的 TextButton，不再喧賓奪主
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
                        foregroundColor: Colors.white38, // 幽暗的灰色
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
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

                      return Dismissible(
                        key: Key(mail.id),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (direction) async {
                          // 🌟 防呆 1：未讀信件無法被滑動刪除
                          if (!mail.isRead) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('請先閱讀信件再進行刪除！'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return false; // 阻擋刪除動作
                          }
                          // 🌟 防呆 2：獎勵信件無法被滑動刪除
                          if (mail.type == MailType.reward.name) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('包含獎勵的信件無法被刪除！'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                            return false; // 阻擋刪除動作
                          }
                          return true; // 允許刪除動作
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
                              ? Colors.brown.shade900.withOpacity(0.5)
                              : Colors.brown.shade800,
                          elevation: mail.isRead ? 0 : 4,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                              color: mail.isRead
                                  ? Colors.transparent
                                  : Colors.amber.withOpacity(0.3),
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
                                  mail.type == MailType.reward.name
                                      ? Icons.card_giftcard
                                      : mail.type == MailType.system.name
                                      ? Icons.campaign
                                      : Icons.mail,
                                  color: mail.isRead
                                      ? Colors.white38
                                      : (mail.type == MailType.reward.name
                                            ? Colors.greenAccent
                                            : mail.isGlobal
                                            ? Colors.redAccent
                                            : Colors.amber),
                                  size: 30,
                                ),
                                if (!mail.isRead)
                                  Positioned(
                                    right: 0,
                                    top: 0,
                                    child: Container(
                                      width: 10,
                                      height: 10,
                                      decoration: const BoxDecoration(
                                        color: Colors.redAccent,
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
                                  color: Colors.amber.shade200,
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
