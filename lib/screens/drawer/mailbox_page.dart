import 'dart:async';

// lib/screens/mailbox_page.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../materials/inventory_dictionary.dart';
import '../../materials/collectable_catalog.dart';
import '../../classes/artifact.dart';
import '../../services/mail_service.dart';
import '../../services/notification_service.dart';
import '../../services/local_database_service.dart';
import '../../services/badge_service.dart';
import '../../services/init_content_cache_service.dart';
import '../../services/official_mail_eligibility.dart';
import '../../services/crash_reporting_service.dart';
import '../../widgets/report_dialog.dart';

/// 統合私人信件與全服信件的顯示模型。
class MailItem {
  final String id;
  final String title;
  final String senderId;
  final String senderName;
  final String content;
  final bool isRead;
  final DateTime createdAt;
  final bool isGlobal;
  final String type;
  final String envelopeType;
  final String stationNameZh;
  final String stationNameEn;
  final String stationId;

  /// 交易所結算附件。
  final int attachedCoin;
  final int attachedOldWorldGold;
  final Map<String, int> unsoldItems;
  final Map<String, int> rewardItems;
  final String? rewardTitle;
  final String? rewardBadge;
  final String? rewardBadgeNameZh;
  final bool isClaimed;

  const MailItem({
    required this.id,
    required this.title,
    this.senderId = '',
    required this.senderName,
    required this.content,
    required this.isRead,
    required this.createdAt,
    required this.isGlobal,
    required this.type,
    required this.envelopeType,
    this.stationNameZh = '',
    this.stationNameEn = '',
    this.stationId = '',
    this.attachedCoin = 0,
    this.attachedOldWorldGold = 0,
    this.unsoldItems = const <String, int>{},
    this.rewardItems = const <String, int>{},
    this.rewardTitle,
    this.rewardBadge,
    this.rewardBadgeNameZh,
    this.isClaimed = true,
  });

  bool get isMarketReward => type == MailType.marketReward.name;

  bool get canReport =>
      !isGlobal &&
      (type == MailType.userMsg.name || type == MailType.coffeeThank.name);

  String get originName => isGlobal
      ? 'Near Studio'
      : stationNameZh.trim().isNotEmpty
      ? stationNameZh.trim()
      : stationNameEn.trim();

  bool get isOfficialReward => isGlobal && type == MailType.reward.name;

  bool get hasRewardAttachment => isMarketReward || isOfficialReward;

  bool get hasUnclaimedAttachment => hasRewardAttachment && !isClaimed;

  int get returnedItemCount =>
      unsoldItems.values.fold<int>(0, (total, amount) => total + amount);

  int get rewardItemCount =>
      rewardItems.values.fold<int>(0, (total, amount) => total + amount);
}

/// 限制在已確認時間範圍內，避免兩個資料來源分頁後插入較新的信。
List<MailItem> mailboxWindow(
  List<MailItem> mails, {
  required String category,
  String keyword = '',
  DateTime? privateFrontier,
}) {
  final query = keyword.trim().toLowerCase();
  final result = mails.where((mail) {
    if (privateFrontier != null && mail.createdAt.isBefore(privateFrontier)) {
      return false;
    }
    final private =
        !mail.isGlobal &&
        (mail.type == MailType.userMsg.name ||
            mail.type == MailType.coffeeThank.name);
    final matchesCategory = switch (category) {
      '未讀' => !mail.isRead,
      '未領取' => mail.hasUnclaimedAttachment,
      '私人' => private,
      '官方' => !private,
      _ => true,
    };
    if (!matchesCategory) {
      return false;
    }
    return query.isEmpty ||
        mail.senderName.toLowerCase().contains(query) ||
        mail.title.toLowerCase().contains(query) ||
        mail.content.toLowerCase().contains(query);
  }).toList();
  result.sort((a, b) {
    final time = b.createdAt.compareTo(a.createdAt);
    if (time != 0) return time;
    if (a.isGlobal != b.isGlobal) return a.isGlobal ? -1 : 1;
    return b.id.compareTo(a.id);
  });
  return result;
}

Future<bool> _confirmMailDeletion(BuildContext context) async {
  return await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppColors.cardBackground,
          title: const Text(
            '確認刪除信件',
            style: TextStyle(color: AppColors.titleText),
          ),
          content: const Text(
            '刪除後無法復原。',
            style: TextStyle(color: AppColors.bodyText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accentPink,
              ),
              child: const Text('刪除'),
            ),
          ],
        ),
      ) ??
      false;
}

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

  static EnvelopeConfig getConfig({
    required String envelopeType,
    required String mailType,
    required bool isRead,
    required bool isGlobal,
  }) {
    final bool isPinkHeart = envelopeType == 'pinkHeart';
    final bool isMarketReward = mailType == MailType.marketReward.name;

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

    IconData icon;
    Color iconColor;

    if (isMarketReward) {
      icon = Icons.storefront_rounded;
      iconColor = isRead
          ? AppColors.bodyText.withOpacity(0.55)
          : Colors.amberAccent;
      title = Colors.amberAccent;
      unreadBorder = Colors.amberAccent.withOpacity(0.35);
      unreadDot = Colors.amberAccent;
    } else if (mailType == MailType.reward.name) {
      icon = Icons.card_giftcard;
      iconColor = isRead
          ? AppColors.bodyText.withOpacity(0.5)
          : const Color(0xFF4DFF94);
    } else if (mailType == MailType.system.name) {
      icon = Icons.campaign;
      iconColor = isRead
          ? AppColors.bodyText.withOpacity(0.5)
          : AppColors.accentPink;
    } else if (isPinkHeart) {
      icon = Icons.favorite;
      iconColor = isRead
          ? AppColors.bodyText.withOpacity(0.5)
          : AppColors.accentPink;
    } else {
      icon = Icons.mail;
      iconColor = isRead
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
      leadingIcon: icon,
      iconColor: iconColor,
      hasHeartWatermark: isPinkHeart,
    );
  }
}

class MailboxPage extends StatefulWidget {
  const MailboxPage({super.key});

  @override
  State<MailboxPage> createState() => _MailboxPageState();
}

class _MailboxPageState extends State<MailboxPage> {
  final List<DocumentSnapshot<Map<String, dynamic>>> _privateDocs = [];
  Map<String, dynamic> _officialData = {};
  DocumentSnapshot<Map<String, dynamic>>? _cursor;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMorePrivate = true;
  Object? _loadError;
  int _visibleCount = 10;
  String _category = '全部';
  String _keyword = '';
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _mailScrollController = ScrollController();

  void _applyFilter({String? category}) {
    if (_loadingMore) return;
    setState(() {
      if (category != null) _category = category;
      _keyword = _searchController.text.trim();
      _visibleCount = 10;
    });
    if (_mailScrollController.hasClients) _mailScrollController.jumpTo(0);
  }

  Future<void> _readPrivatePage() async {
    final uid = AppData.stationUser?.uid ?? '';
    Query<Map<String, dynamic>> query = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('mailbox')
        .orderBy('createdAt', descending: true)
        .limit(10);
    if (_cursor != null) query = query.startAfterDocument(_cursor!);
    final snapshot = await query.get();
    _privateDocs.addAll(snapshot.docs);
    if (snapshot.docs.isNotEmpty) _cursor = snapshot.docs.last;
    _hasMorePrivate = snapshot.docs.length == 10;
  }

  Future<void> _initializeMailbox() async {
    if ((AppData.stationUser?.uid ?? '').isEmpty) return;
    try {
      final official = await FirebaseFirestore.instance
          .collection('official')
          .doc('official_mail')
          .get();
      _officialData = official.data() ?? {};
      await _readPrivatePage();
    } catch (error, stackTrace) {
      _loadError = error;
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'mailbox',
        operation: 'initialize',
      );
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadMore(bool needsPrivatePage, int visibleCount) async {
    if (_loadingMore) return;
    setState(() {
      _loadingMore = true;
      _loadError = null;
    });
    try {
      if (needsPrivatePage && _hasMorePrivate) await _readPrivatePage();
      _visibleCount = visibleCount + 10;
    } catch (error, stackTrace) {
      _loadError = error;
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'mailbox',
        operation: 'load_page',
      );
    }
    if (mounted) setState(() => _loadingMore = false);
  }

  Timer? _officialActivationTimer;
  Map<String, BadgeInfo> _badgeInfoById = const <String, BadgeInfo>{};

  @override
  void initState() {
    super.initState();
    unawaited(NotificationService.pauseUnreadWatcherForMailbox());
    unawaited(_loadBadgeInfo());
    unawaited(_initializeMailbox());
  }

  Future<void> _loadBadgeInfo() async {
    final cached = await InitContentCacheService.readLatest(
      InitContentCacheService.badgeInfoDataset,
    );
    final raw =
        (cached ?? FirebaseRemoteConfig.instance.getString('badge_info'))
            .trim();
    final infos = BadgeInfo.fromRemoteConfig(raw);
    if (!mounted) return;
    setState(() {
      _badgeInfoById = <String, BadgeInfo>{
        for (final info in infos) info.id: info,
      };
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _mailScrollController.dispose();
    _officialActivationTimer?.cancel();
    unawaited(NotificationService.resumeUnreadWatcherAfterMailbox());
    super.dispose();
  }

  void _scheduleOfficialActivation(DateTime? nextAt) {
    _officialActivationTimer?.cancel();
    _officialActivationTimer = null;
    if (nextAt == null) return;

    final delay = nextAt.difference(DateTime.now());
    _officialActivationTimer = Timer(
      delay.isNegative
          ? Duration.zero
          : delay + const Duration(milliseconds: 80),
      () {
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _openMail(BuildContext context, MailItem mail) async {
    final markRead =
        (mail.isRead
                ? Future<void>.value()
                : MailService.markAsRead(mail.id, mail.isGlobal))
            .catchError((Object error, StackTrace stackTrace) async {
              await CrashReportingService.recordCaughtError(
                error,
                stackTrace,
                feature: 'mailbox',
                operation: 'mark_read',
              );
            });

    if (!context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => MailDetailPage(mail: mail)),
    );
    await markRead;
    if (!mounted) return;
    // 列表不再監聽整個信箱；返回時只同步剛開啟的信件。
    try {
      if (mail.isGlobal) {
        final snapshot = await FirebaseFirestore.instance
            .collection('official')
            .doc('official_mail')
            .get();
        _officialData = snapshot.data() ?? {};
      } else {
        final index = _privateDocs.indexWhere((doc) => doc.id == mail.id);
        if (index >= 0) {
          final snapshot = await _privateDocs[index].reference.get();
          if (snapshot.exists) {
            _privateDocs[index] = snapshot;
          } else {
            _privateDocs.removeAt(index);
          }
        }
      }
      if (mounted) setState(() {});
    } catch (error, stackTrace) {
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'mailbox',
        operation: 'refresh_opened_mail',
      );
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('信件狀態同步失敗，請稍後重新開啟信箱')));
      }
    }
  }

  Future<bool> _confirmAndDelete(BuildContext context, MailItem mail) async {
    final messenger = ScaffoldMessenger.of(context);

    if (!mail.isRead) {
      messenger.showSnackBar(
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

    if (mail.hasUnclaimedAttachment) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            '此信件仍有尚未領取的附件，無法刪除！',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppColors.accentPink,
        ),
      );
      return false;
    }

    if (!await _confirmMailDeletion(context) || !context.mounted) {
      return false;
    }

    try {
      await MailService.deleteMail(mail.id, mail.isGlobal);
      if (mounted) {
        setState(() {
          if (mail.isGlobal) {
            final list = _officialData['list'];
            if (list is List) {
              _officialData['list'] = list
                  .where((raw) => raw is! Map || raw['id'] != mail.id)
                  .toList();
            }
          } else {
            _privateDocs.removeWhere((doc) => doc.id == mail.id);
          }
        });
      }
      return true;
    } catch (error) {
      if (!context.mounted) return false;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceAll('Exception: ', ''),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppColors.accentPink,
        ),
      );
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = AppData.stationUser?.uid ?? '';

    if (uid.isEmpty) {
      return const Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: Center(
          child: Text(
            '請先登入後再查看信箱',
            style: TextStyle(color: AppColors.bodyText),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        title: const Text(
          '信箱',
          style: TextStyle(
            color: AppColors.titleText,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.titleText),
      ),
      body: Builder(
        builder: (context) {
          if (_loadError != null && _privateDocs.isEmpty) {
            return const Center(
              child: Text(
                '讀取信箱失敗，請稍後再試。',
                style: TextStyle(color: AppColors.accentPink),
              ),
            );
          }

          if (_loading) {
            return const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(
                  AppColors.primaryBlue,
                ),
              ),
            );
          }

          final registeredAt =
              FirebaseAuth.instance.currentUser?.metadata.creationTime;
          final currentUser = FirebaseAuth.instance.currentUser;
          final currentEmail = currentUser?.email;
          final now = DateTime.now();
          DateTime? nextOfficialActivationAt;

          final allMails = <MailItem>[];

          final officialData = _officialData;
          final officialMails = (officialData['list'] as List? ?? const [])
              .reversed
              .toList();

          for (final rawMail in officialMails) {
            if (rawMail is! Map) continue;
            final data = Map<String, dynamic>.from(rawMail);
            final id = data['id'] as String? ?? '';
            if (id.isEmpty) continue;

            final rawSendAt = data['createAt'] ?? data['createdAt'];
            if (rawSendAt is! Timestamp) continue;
            final sendAt = rawSendAt.toDate();

            if (sendAt.isAfter(now)) {
              if (nextOfficialActivationAt == null ||
                  sendAt.isBefore(nextOfficialActivationAt)) {
                nextOfficialActivationAt = sendAt;
              }
              continue;
            }

            if (!OfficialMailEligibility.isAvailable(
              mail: data,
              uid: uid,
              email: currentEmail,
              registeredAt: registeredAt,
              now: now,
            )) {
              continue;
            }

            final readBy = List<dynamic>.from(
              data['readBy'] as List? ?? const [],
            );
            final claimedBy = List<dynamic>.from(
              data['claimedBy'] as List? ?? const [],
            );
            final deletedBy = List<dynamic>.from(
              data['deletedBy'] as List? ?? const [],
            );
            if (deletedBy.contains(uid)) continue;

            final type = data['type'] as String? ?? MailType.system.name;
            final reward = Map<String, dynamic>.from(
              data['reward'] as Map? ?? const <String, dynamic>{},
            );

            allMails.add(
              MailItem(
                id: id,
                title: data['title'] as String? ?? '系統公告',
                senderName: data['senderName'] as String? ?? 'SHELTER 官方',
                content: data['content'] as String? ?? '',
                isRead: readBy.contains(uid),
                createdAt: sendAt,
                isGlobal: true,
                stationNameZh: 'Near Studio',
                stationNameEn: 'Near Studio',
                stationId: data['stationId'] is String
                    ? data['stationId'] as String
                    : '',
                type: type,
                envelopeType: data['envelopeType'] as String? ?? 'basic',
                attachedCoin: (reward['coin'] as num?)?.toInt() ?? 0,
                attachedOldWorldGold:
                    (reward['old_world_gold'] as num?)?.toInt() ?? 0,
                rewardItems: _parseInventoryReward(reward),
                rewardTitle: _parseOptionalString(reward['title']),
                rewardBadge: _parseOptionalString(reward['badge']),
                rewardBadgeNameZh: _badgeNameZh(reward['badge']),
                isClaimed: type == MailType.reward.name
                    ? claimedBy.contains(uid)
                    : true,
              ),
            );
          }

          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _scheduleOfficialActivation(nextOfficialActivationAt);
            }
          });

          for (final doc in _privateDocs) {
            final data = doc.data() ?? <String, dynamic>{};
            final senderId = data['senderId'] as String? ?? '';
            if (senderId.isNotEmpty &&
                AppData.blockedUserIds.contains(senderId)) {
              continue;
            }
            final type = data['type'] as String? ?? MailType.userMsg.name;

            allMails.add(
              MailItem(
                id: doc.id,
                title: data['title'] as String? ?? '無主旨',
                senderId: senderId,
                senderName: data['senderName'] as String? ?? '系統',
                content: data['content'] as String? ?? '',
                isRead: data['isRead'] == true,
                createdAt:
                    (data['createdAt'] as Timestamp?)?.toDate() ??
                    DateTime.fromMillisecondsSinceEpoch(0),
                isGlobal: false,
                stationNameZh: data['stationNameZh'] is String
                    ? data['stationNameZh'] as String
                    : '',
                stationNameEn: data['stationNameEn'] is String
                    ? data['stationNameEn'] as String
                    : '',
                stationId: data['stationId'] is String
                    ? data['stationId'] as String
                    : '',
                type: type,
                envelopeType: data['envelopeType'] as String? ?? 'basic',
                attachedCoin: (data['attachedCoin'] as num?)?.toInt() ?? 0,
                unsoldItems: _parseUnsoldItems(data),
                isClaimed: type == MailType.marketReward.name
                    ? data['isClaimed'] == true
                    : true,
              ),
            );
          }

          final hasUnread = allMails.any((mail) => !mail.isRead);

          // 未載入完所有私人信時，不能因目前頁面沒有未讀就清除未讀提示。
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            if (hasUnread || !_hasMorePrivate) {
              NotificationService.setUnreadStatusFromMailbox(
                uid: uid,
                hasUnread: hasUnread,
              );
            }
          });

          // 未讀取的私人信可能早於此時間，但不會晚於此時間。
          // 暫不顯示游標之前的官方信，確保兩條來源的全域時間順序。
          final frontier = _cursor?.data()?['createdAt'];
          final eligible = mailboxWindow(
            allMails,
            category: _category,
            keyword: _keyword,
            privateFrontier: _hasMorePrivate && frontier is Timestamp
                ? frontier.toDate()
                : null,
          );
          final visible = eligible.take(_visibleCount).toList();
          final hasMore = eligible.length > visible.length || _hasMorePrivate;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: TextField(
                  controller: _searchController,
                  enabled: !_loadingMore,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontSize: 15,
                  ),
                  onSubmitted: (_) => _applyFilter(),
                  decoration: InputDecoration(
                    hintText: '搜尋寄件人、標題或內容',
                    hintStyle: const TextStyle(color: AppColors.bodyText),
                    filled: true,
                    fillColor: AppColors.cardBackground,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 15),
                    prefixIcon: IconButton(
                      tooltip: '搜尋',
                      onPressed: _loadingMore ? null : () => _applyFilter(),
                      icon: const Icon(
                        Icons.search,
                        color: AppColors.primaryBlue,
                      ),
                    ),
                    suffixIcon: IconButton(
                      tooltip: '清除搜尋',
                      onPressed: _loadingMore
                          ? null
                          : () {
                              _searchController.clear();
                              _applyFilter();
                            },
                      icon: const Icon(Icons.close, color: AppColors.bodyText),
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: AppColors.primaryBlue.withOpacity(0.28),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: AppColors.primaryBlue,
                        width: 1.4,
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: ['全部', '未讀', '未領取', '私人', '官方'].map((category) {
                    final selected = _category == category;
                    return Expanded(
                      child: Align(
                        child: ChoiceChip(
                          label: Text(category),
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          selected: selected,
                          showCheckmark: false,
                          selectedColor: AppColors.primaryBlue.withOpacity(
                            0.30,
                          ),
                          backgroundColor: AppColors.cardBackground,
                          labelStyle: TextStyle(
                            color: selected
                                ? AppColors.titleText
                                : AppColors.primaryBlue,
                            fontWeight: FontWeight.w600,
                          ),
                          side: BorderSide(
                            color: AppColors.primaryBlue.withOpacity(
                              selected ? 0.75 : 0.34,
                            ),
                          ),
                          shape: const StadiumBorder(),
                          onSelected: _loadingMore
                              ? null
                              : (_) => _applyFilter(category: category),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              Expanded(
                child: NotificationListener<ScrollEndNotification>(
                  onNotification: (notification) {
                    if (notification.metrics.extentAfter <= 0 &&
                        hasMore &&
                        notification.metrics.pixels > 0 &&
                        _loadError == null) {
                      unawaited(
                        _loadMore(
                          eligible.length <= _visibleCount,
                          visible.length,
                        ),
                      );
                    }
                    return false;
                  },
                  child: ListView.builder(
                    controller: _mailScrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    itemCount: visible.length + 1,
                    itemBuilder: (context, index) {
                      if (index == visible.length) {
                        if (_loadingMore) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        if (hasMore) {
                          return TextButton(
                            onPressed: () => _loadMore(
                              eligible.length <= _visibleCount,
                              visible.length,
                            ),
                            child: Text(
                              _loadError != null
                                  ? '讀取失敗，重試'
                                  : _keyword.isEmpty
                                  ? '載入較舊信件'
                                  : visible.isEmpty
                                  ? '目前批次無符合信件，繼續搜尋較舊信件'
                                  : '繼續搜尋較舊信件',
                            ),
                          );
                        }
                        return Text(
                          visible.isEmpty
                              ? (_keyword.isEmpty ? '此分類沒有信件' : '沒有符合的信件')
                              : '已顯示所有符合信件',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.bodyText),
                        );
                      }
                      final mail = visible[index];
                      final config = EnvelopeConfig.getConfig(
                        envelopeType: mail.envelopeType,
                        mailType: mail.type,
                        isRead: mail.isRead,
                        isGlobal: mail.isGlobal,
                      );

                      return Dismissible(
                        key: ValueKey<String>(
                          '${mail.isGlobal ? 'global' : 'private'}_${mail.id}',
                        ),
                        direction: DismissDirection.endToStart,
                        confirmDismiss: (_) => _confirmAndDelete(context, mail),
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 24),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF3A1A1A),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.delete_sweep_rounded,
                            color: AppColors.accentPink,
                          ),
                        ),
                        child: Card(
                          color: mail.isRead
                              ? AppColors.cardBackground.withOpacity(0.5)
                              : AppColors.cardBackground,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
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
                            leading: _buildMailIcon(mail, config),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    mail.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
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
                                ),
                                if (mail.hasRewardAttachment) ...[
                                  const SizedBox(width: 8),
                                  _AttachmentStatusBadge(
                                    isClaimed: mail.isClaimed,
                                  ),
                                ],
                              ],
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    mail.senderName,
                                    style: TextStyle(
                                      color: config.subtitleColor,
                                      fontSize: 12,
                                    ),
                                  ),
                                  if (mail.isMarketReward) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      '站緣幣 ${mail.attachedCoin}｜回收商品 ${mail.returnedItemCount} 件',
                                      style: TextStyle(
                                        color: mail.isClaimed
                                            ? AppColors.bodyText.withOpacity(
                                                0.6,
                                              )
                                            : Colors.amberAccent,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ] else if (mail.isOfficialReward) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      _officialRewardSummary(mail),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: mail.isClaimed
                                            ? AppColors.bodyText.withOpacity(
                                                0.6,
                                              )
                                            : const Color(0xFF4DFF94),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            onTap: () => _openMail(context, mail),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMailIcon(MailItem mail, EnvelopeConfig config) {
    return Stack(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: config.iconColor.withOpacity(0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(config.leadingIcon, color: config.iconColor, size: 24),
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
                    color: config.unreadDotColor.withOpacity(0.6),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static Map<String, int> _parseUnsoldItems(Map<String, dynamic> data) {
    final result = <String, int>{};
    final raw = data['unsoldItems'];

    if (raw is Map) {
      for (final entry in raw.entries) {
        final amount = (entry.value as num?)?.toInt() ?? 0;
        if (amount > 0) result[entry.key.toString()] = amount;
      }
    }

    // 舊版結算信相容。
    final oldItemId = data['unsoldItemId'] as String?;
    final oldAmount = (data['unsoldAmount'] as num?)?.toInt() ?? 0;
    if (oldItemId != null && oldItemId.isNotEmpty && oldAmount > 0) {
      result[oldItemId] = (result[oldItemId] ?? 0) + oldAmount;
    }

    return result;
  }

  static Map<String, int> _parseInventoryReward(Map<String, dynamic> reward) {
    final result = <String, int>{};
    final raw = reward['inventory'];
    if (raw is! Map) return result;

    for (final entry in raw.entries) {
      final amount = (entry.value as num?)?.toInt() ?? 0;
      if (entry.key.toString().isNotEmpty && amount > 0) {
        result[entry.key.toString()] = amount;
      }
    }
    return result;
  }

  String? _badgeNameZh(dynamic rawBadge) {
    final badge = _parseOptionalString(rawBadge);
    final badgeId = BadgeService.badgeIdFromValue(badge);
    if (badgeId == null) return null;
    final nameZh = _badgeInfoById[badgeId]?.nameZh.trim() ?? '';
    return nameZh.isEmpty ? badgeId : nameZh;
  }

  static String? _parseOptionalString(dynamic value) {
    final normalized = value is String ? value.trim() : '';
    return normalized.isEmpty ? null : normalized;
  }

  static String _officialRewardSummary(MailItem mail) {
    final parts = <String>[
      if (mail.attachedCoin > 0) '站緣幣 ${mail.attachedCoin}',
      if (mail.attachedOldWorldGold > 0) '舊世金 ${mail.attachedOldWorldGold}',
      if (mail.rewardItemCount > 0) '道具 ${mail.rewardItemCount} 件',
      if (mail.rewardTitle != null) '稱號',
      if (mail.rewardBadge != null) '徽章',
    ];
    return parts.join('｜');
  }
}

class _AttachmentStatusBadge extends StatelessWidget {
  final bool isClaimed;

  const _AttachmentStatusBadge({required this.isClaimed});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: isClaimed
            ? AppColors.bodyText.withOpacity(0.08)
            : Colors.amberAccent.withOpacity(0.12),
        border: Border.all(
          color: isClaimed
              ? AppColors.bodyText.withOpacity(0.2)
              : Colors.amberAccent.withOpacity(0.45),
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        isClaimed ? '已領取' : '待領取',
        style: TextStyle(
          color: isClaimed ? AppColors.bodyText : Colors.amberAccent,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}

class MailDetailPage extends StatefulWidget {
  final MailItem mail;

  const MailDetailPage({super.key, required this.mail});

  @override
  State<MailDetailPage> createState() => _MailDetailPageState();
}

class _MailDetailPageState extends State<MailDetailPage> {
  late bool _isClaimed;
  String? _rewardBadgeNameZh;
  bool _isClaiming = false;
  bool _isDeleting = false;
  final LocalDatabaseService _localDatabase = LocalDatabaseService.instance;
  final Map<String, CraftedArtifact> _artifactByInventoryKey =
      <String, CraftedArtifact>{};
  final Set<String> _artifactLoadRequestedKeys = <String>{};

  MailItem get mail => widget.mail;

  @override
  void initState() {
    super.initState();
    _isClaimed = mail.isClaimed;
    _rewardBadgeNameZh = mail.rewardBadgeNameZh;
    if (mail.rewardBadge != null) unawaited(_loadRewardBadgeName());
  }

  Future<void> _loadRewardBadgeName() async {
    final badgeId = BadgeService.badgeIdFromValue(mail.rewardBadge);
    if (badgeId == null) return;
    final cached = await InitContentCacheService.readLatest(
      InitContentCacheService.badgeInfoDataset,
    );
    final raw =
        (cached ?? FirebaseRemoteConfig.instance.getString('badge_info'))
            .trim();
    final infos = BadgeInfo.fromRemoteConfig(raw);
    final matched = infos.where((info) => info.id == badgeId).firstOrNull;
    final nameZh = matched?.nameZh.trim() ?? '';
    if (!mounted || nameZh.isEmpty) return;
    setState(() => _rewardBadgeNameZh = nameZh);
  }

  void _queueCollectableArtifactLoad(Iterable<String> inventoryKeys) {
    final refs = inventoryKeys
        .map(CollectableRef.parse)
        .where((ref) => ref.isArtifactBacked && ref.artifactId != null)
        .toList(growable: false);
    final pendingRefs = refs
        .where((ref) => !_artifactLoadRequestedKeys.contains(ref.inventoryKey))
        .toList(growable: false);

    if (pendingRefs.isEmpty) return;

    _artifactLoadRequestedKeys.addAll(
      pendingRefs.map((ref) => ref.inventoryKey),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadCollectableArtifacts(pendingRefs));
    });
  }

  Future<void> _loadCollectableArtifacts(List<CollectableRef> refs) async {
    try {
      final artifactsById = await _localDatabase.getArtifacts(
        refs.map((ref) => ref.artifactId!),
      );
      if (!mounted || artifactsById.isEmpty) return;

      final loaded = <String, CraftedArtifact>{};
      for (final ref in refs) {
        final artifact = artifactsById[ref.artifactId];
        if (artifact != null) loaded[ref.inventoryKey] = artifact;
      }
      if (loaded.isEmpty) return;

      setState(() => _artifactByInventoryKey.addAll(loaded));
    } catch (error) {
      debugPrint('載入信箱收藏品資料失敗: $error');
    }
  }

  Future<void> _claimMarketReward() async {
    if (_isClaimed || _isClaiming) return;

    setState(() => _isClaiming = true);

    try {
      final result = await MailService.claimMarketReward(mail.id);
      if (!mounted) return;

      setState(() {
        _isClaimed = true;
        _isClaiming = false;
      });

      final returnedCount = result.returnedItems.values.fold<int>(
        0,
        (total, amount) => total + amount,
      );

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已領取 ${result.coins} 站緣幣，並回收 $returnedCount 件商品。',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppColors.primaryBlue,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isClaiming = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.accentPink,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _claimOfficialReward() async {
    if (_isClaimed || _isClaiming) return;

    setState(() => _isClaiming = true);

    try {
      final result = await MailService.claimOfficialMailReward(mail.id);
      if (!mounted) return;

      setState(() {
        _isClaimed = true;
        _isClaiming = false;
      });

      final itemCount = result.items.values.fold<int>(
        0,
        (total, amount) => total + amount,
      );
      final rewardParts = <String>[
        if (result.coins > 0) '${result.coins} 站緣幣',
        if (result.oldWorldGold > 0) '${result.oldWorldGold} 舊世金',
        if (itemCount > 0) '$itemCount 件素材／道具',
        if (result.title != null) '稱號「${result.title}」',
        if (result.badge != null) '徽章',
      ];

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已領取 ${rewardParts.join('、')}。',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: AppColors.primaryBlue,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isClaiming = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.accentPink,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _deleteCurrentMail() async {
    if (_isDeleting) return;

    if (mail.hasRewardAttachment && !_isClaimed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('請先領取附件，才能刪除此信件。'),
          backgroundColor: AppColors.accentPink,
        ),
      );
      return;
    }

    if (!await _confirmMailDeletion(context) || !mounted) return;

    setState(() => _isDeleting = true);

    try {
      await MailService.deleteMail(mail.id, mail.isGlobal);
      if (!mounted) return;

      // 必須在 pop 前取得 Messenger
      final messenger = ScaffoldMessenger.of(context);

      Navigator.of(context).pop();

      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text(
              '信件已徹底銷毀',
              style: TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.bold,
              ),
            ),
            backgroundColor: AppColors.cardBackground,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
    } catch (error) {
      if (!mounted) return;

      setState(() => _isDeleting = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.accentPink,
        ),
      );
    }
  }

  Future<void> _reportCurrentMail() {
    final summary = '${mail.title}\n${mail.content}';
    return ReportDialog.show(
      context: context,
      reportedUserId: mail.senderId.trim().isEmpty
          ? 'unknown'
          : mail.senderId.trim(),
      stationId: mail.stationId.trim().isEmpty
          ? 'unknown'
          : mail.stationId.trim(),
      contentType: 'private_mail',
      contentId: mail.id,
      contentSummary: summary.length <= 3000
          ? summary
          : summary.substring(0, 3000),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(mail.createdAt);
    final config = EnvelopeConfig.getConfig(
      envelopeType: mail.envelopeType,
      mailType: mail.type,
      isRead: true,
      isGlobal: mail.isGlobal,
    );

    return Scaffold(
      backgroundColor: config.backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppColors.titleText),
        actions: [
          if (mail.canReport)
            IconButton(
              tooltip: '檢舉信件',
              onPressed: _reportCurrentMail,
              icon: const Icon(
                Icons.report_gmailerrorred_rounded,
                color: AppColors.accentPink,
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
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
          ],
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 10, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTitle(config),
                  const SizedBox(height: 12),
                  Text(
                    '寄件人: ${mail.senderName}\n時間: $dateStr'
                    '${mail.originName.isEmpty ? '' : '\n來自: ${mail.originName}'}',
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
                  Expanded(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: double.infinity,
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
                          if (mail.isMarketReward) ...[
                            const SizedBox(height: 24),
                            _buildMarketAttachmentPanel(),
                          ] else if (mail.isOfficialReward) ...[
                            const SizedBox(height: 24),
                            _buildOfficialAttachmentPanel(),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (mail.hasRewardAttachment) ...[
                    _buildClaimButton(
                      onPressed: mail.isOfficialReward
                          ? _claimOfficialReward
                          : _claimMarketReward,
                      unclaimedLabel: mail.isOfficialReward
                          ? '領取官方信件附件'
                          : '領取站緣幣與回收商品',
                    ),
                    const SizedBox(height: 12),
                  ],
                  _buildBottomActions(config),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTitle(EnvelopeConfig config) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (mail.isGlobal)
          Container(
            margin: const EdgeInsets.only(right: 8, top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.accentPink.withOpacity(0.2),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppColors.accentPink.withOpacity(0.5)),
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
        if (mail.hasRewardAttachment)
          _AttachmentStatusBadge(isClaimed: _isClaimed),
      ],
    );
  }

  Widget _buildMarketAttachmentPanel() {
    _queueCollectableArtifactLoad(mail.unsoldItems.keys);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withOpacity(0.72),
        border: Border.all(
          color: _isClaimed
              ? AppColors.bodyText.withOpacity(0.16)
              : Colors.amberAccent.withOpacity(0.35),
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isClaimed
                    ? Icons.inventory_2_outlined
                    : Icons.inventory_2_rounded,
                color: _isClaimed ? AppColors.bodyText : Colors.amberAccent,
              ),
              const SizedBox(width: 8),
              Text(
                _isClaimed ? '附件已領取' : '交易所結算附件',
                style: TextStyle(
                  color: _isClaimed ? AppColors.bodyText : Colors.amberAccent,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildCoinAttachment(),
          if (mail.unsoldItems.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              '未售出回收商品',
              style: TextStyle(
                color: AppColors.bodyText,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            ...mail.unsoldItems.entries.map(_buildReturnedItemRow),
          ] else ...[
            const SizedBox(height: 12),
            const Text(
              '本次沒有未售出商品需要回收。',
              style: TextStyle(color: AppColors.bodyText, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOfficialAttachmentPanel() {
    _queueCollectableArtifactLoad(mail.rewardItems.keys);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark.withOpacity(0.72),
        border: Border.all(
          color: _isClaimed
              ? AppColors.bodyText.withOpacity(0.16)
              : const Color(0xFF4DFF94).withOpacity(0.35),
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                _isClaimed
                    ? Icons.inventory_2_outlined
                    : Icons.card_giftcard_rounded,
                color: _isClaimed
                    ? AppColors.bodyText
                    : const Color(0xFF4DFF94),
              ),
              const SizedBox(width: 8),
              Text(
                _isClaimed ? '附件已領取' : '官方信件附件',
                style: TextStyle(
                  color: _isClaimed
                      ? AppColors.bodyText
                      : const Color(0xFF4DFF94),
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (mail.attachedCoin > 0) ...[
            const SizedBox(height: 14),
            _buildCurrencyAttachment(
              icon: Icons.monetization_on_rounded,
              label: '站緣幣',
              amount: mail.attachedCoin,
              color: Colors.amberAccent,
            ),
          ],
          if (mail.attachedOldWorldGold > 0) ...[
            const SizedBox(height: 10),
            _buildCurrencyAttachment(
              icon: Icons.toll_rounded,
              label: '舊世金',
              amount: mail.attachedOldWorldGold,
              color: const Color.fromARGB(248, 245, 175, 55),
            ),
          ],
          if (mail.rewardItems.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              '素材與道具',
              style: TextStyle(
                color: AppColors.bodyText,
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            ...mail.rewardItems.entries.map(_buildReturnedItemRow),
          ],
          if (mail.rewardTitle != null) ...[
            const SizedBox(height: 14),
            _buildTextRewardAttachment(
              icon: Icons.military_tech_rounded,
              label: '稱號',
              value: mail.rewardTitle!,
              color: const Color(0xFFE0B36A),
            ),
          ],
          if (mail.rewardBadge != null) ...[
            const SizedBox(height: 10),
            _buildTextRewardAttachment(
              icon: Icons.workspace_premium_rounded,
              label: '徽章',
              value: _rewardBadgeNameZh ?? mail.rewardBadge!,
              color: const Color(0xFF75D5FF),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTextRewardAttachment({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '可領取$label',
                  style: const TextStyle(
                    color: AppColors.bodyText,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.titleText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrencyAttachment({
    required IconData icon,
    required String label,
    required int amount,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '可領取$label',
              style: const TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '$amount',
            style: TextStyle(
              color: color,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoinAttachment() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.amberAccent.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.amberAccent.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.monetization_on_rounded,
            color: Colors.amberAccent,
            size: 24,
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              '可領取站緣幣',
              style: TextStyle(
                color: AppColors.titleText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '${mail.attachedCoin}',
            style: const TextStyle(
              color: Colors.amberAccent,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReturnedItemRow(MapEntry<String, int> entry) {
    final itemDef = InventoryDictionary.get(entry.key);
    final ref = CollectableRef.parse(entry.key);
    final artifact = _artifactByInventoryKey[entry.key];
    final isCollectable = entry.key.startsWith(CollectableRef.inventoryPrefix);
    final imagePath = isCollectable
        ? _collectableImagePath(ref)
        : itemDef.imagePath;
    final itemName = isCollectable
        ? (artifact?.name ?? (ref.isArtifactBacked ? '製品資料載入中' : '收藏品'))
        : itemDef.nameZh;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.cardBackground.withOpacity(0.62),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primaryBlue.withOpacity(0.14)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: AppColors.backgroundDark,
              borderRadius: BorderRadius.circular(8),
            ),
            child: imagePath.isNotEmpty
                ? Image.asset(
                    imagePath,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.category_rounded,
                      color: AppColors.primaryBlue,
                    ),
                  )
                : const Icon(
                    Icons.category_rounded,
                    color: AppColors.primaryBlue,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              itemName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.titleText,
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            '× ${entry.value}',
            style: const TextStyle(
              color: AppColors.primaryBlue,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  String _collectableImagePath(CollectableRef ref) {
    return CollectableCatalog.imagePathForKey(ref.inventoryKey);
  }

  Widget _buildClaimButton({
    required VoidCallback onPressed,
    required String unclaimedLabel,
  }) {
    final enabled = !_isClaimed && !_isClaiming;

    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton.icon(
        onPressed: enabled ? onPressed : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.amberAccent,
          disabledBackgroundColor: AppColors.bodyText.withOpacity(0.12),
          foregroundColor: AppColors.backgroundDark,
          disabledForegroundColor: AppColors.bodyText,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          elevation: 0,
        ),
        icon: _isClaiming
            ? const SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: AppColors.backgroundDark,
                ),
              )
            : Icon(
                _isClaimed
                    ? Icons.check_circle_outline_rounded
                    : Icons.download_for_offline_rounded,
              ),
        label: Text(
          _isClaiming
              ? '領取中...'
              : _isClaimed
              ? '附件已領取'
              : unclaimedLabel,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }

  Widget _buildBottomActions(EnvelopeConfig config) {
    final bool canDelete = !mail.hasRewardAttachment || _isClaimed;

    return Row(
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
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: const Text(
              '關閉郵件',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(width: 12),
        TextButton.icon(
          onPressed: canDelete && !_isDeleting ? _deleteCurrentMail : null,
          icon: _isDeleting
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.bodyText,
                  ),
                )
              : const Icon(Icons.delete_outline, size: 18),
          label: Text(
            mail.hasRewardAttachment && !_isClaimed ? '領取後可刪除' : '刪除',
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.bodyText,
            disabledForegroundColor: AppColors.bodyText.withOpacity(0.35),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
        ),
      ],
    );
  }
}
