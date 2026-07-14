// lib/screens/drawer/notification_settings_page.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../classes/station_user.dart';

class NotificationSettingsPage extends StatefulWidget {
  const NotificationSettingsPage({super.key});

  @override
  State<NotificationSettingsPage> createState() =>
      _NotificationSettingsPageState();
}

class _NotificationSettingsPageState extends State<NotificationSettingsPage> {
  bool _mailNotifEnabled = false;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _mailNotifEnabled =
        AppData.stationUser?.notification['mail'] ?? false; //[cite: 29]
  }

  Future<void> _toggleMailNotification(bool value) async {
    final user = AppData.stationUser; //[cite: 29]
    if (user == null) return; //[cite: 29]

    setState(() {
      _isLoading = true; //[cite: 29]
      _mailNotifEnabled = value; //[cite: 29]
    });

    try {
      // 1. 更新 Firestore (只更新 mail 這個 key，不覆蓋整個 notification)[cite: 29]
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update(
        {'notification.mail': value},
      ); //[cite: 29]

      // 2. 更新本地 AppData[cite: 29]
      Map<String, dynamic> updatedNotif = Map.from(
        user.notification,
      ); //[cite: 29]
      updatedNotif['mail'] = value; //[cite: 29]

      AppData.stationUser = StationUser(
        uid: user.uid,
        userName: user.userName,
        imgUrl: user.imgUrl,
        coin: user.coin,
        notification: updatedNotif,
      ); //[cite: 29]
    } catch (e) {
      // 失敗時退回[cite: 29]
      setState(() {
        _mailNotifEnabled = !_mailNotifEnabled; //[cite: 29]
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('設定失敗：$e'))); //[cite: 29]
      }
    } finally {
      setState(() {
        _isLoading = false; //[cite: 29]
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景[cite: 30]
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark, // 💡 修正為高質感深色背景[cite: 30]
        elevation: 0, //[cite: 29]
        centerTitle: true, //[cite: 29]
        title: const Text(
          '通知設定',
          style: TextStyle(
            color: AppColors.titleText, // 💡 採用標題珍珠白[cite: 31]
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(
          color: AppColors.titleText,
        ), // 💡 採用珍珠白返回鍵[cite: 31]
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 24.0,
          vertical: 16.0,
        ), // 💡 套用設計規範寬鬆邊距[cite: 30]
        child: ClipRRect(
          borderRadius: BorderRadius.circular(
            20.0,
          ), // 💡 依據設計規範大卡片統一使用 20.0 圓角[cite: 30]
          child: Material(
            color: AppColors.cardBackground, // 💡 套用設計規範卡片表面材質色[cite: 30]
            elevation: 0, // 💡 移除舊版陰影，改用扁平化深色材質疊加[cite: 30]
            child: Column(
              mainAxisSize: MainAxisSize.min, //[cite: 29]
              children: [
                SwitchListTile(
                  activeColor: AppColors.primaryBlue, //[cite: 29]
                  secondary: Container(
                    padding: const EdgeInsets.all(8), //[cite: 29]
                    decoration: BoxDecoration(
                      color: AppColors
                          .backgroundDark, // 💡 內部圖示容器底色改為更深的背景色[cite: 31]
                      borderRadius: BorderRadius.circular(
                        10.0,
                      ), // 💡 採用圓角形狀[cite: 30]
                    ),
                    child: const Icon(
                      Icons.mail_rounded,
                      color: AppColors.primaryBlue, // 💡 圖示採用科技藍點綴[cite: 31]
                    ),
                  ),
                  title: const Text(
                    '信箱通知',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.titleText, // 💡 標題改為珍珠白[cite: 31]
                    ),
                  ),
                  subtitle: const Text(
                    '當收到私人信件或感謝信時通知我',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.bodyText, // 💡 描述文字改為內文灰[cite: 31]
                    ),
                  ),
                  value: _mailNotifEnabled, //[cite: 29]
                  onChanged: _isLoading
                      ? null
                      : _toggleMailNotification, //[cite: 29]
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
