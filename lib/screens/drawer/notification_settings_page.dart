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
    _mailNotifEnabled = AppData.stationUser?.notification['mail'] ?? false;
  }

  Future<void> _toggleMailNotification(bool value) async {
    final user = AppData.stationUser;
    if (user == null) return;

    setState(() {
      _isLoading = true;
      _mailNotifEnabled = value;
    });

    try {
      // 1. 更新 Firestore (只更新 mail 這個 key，不覆蓋整個 notification)
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update(
        {'notification.mail': value},
      );

      // 2. 更新本地 AppData
      Map<String, dynamic> updatedNotif = Map.from(user.notification);
      updatedNotif['mail'] = value;

      AppData.stationUser = StationUser(
        uid: user.uid,
        userName: user.userName,
        imgUrl: user.imgUrl,
        coin: user.coin,
        notification: updatedNotif,
      );
    } catch (e) {
      // 失敗時退回
      setState(() {
        _mailNotifEnabled = !_mailNotifEnabled;
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('設定失敗：$e')));
      }
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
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
          '通知設定',
          style: TextStyle(
            color: AppColors.titleText,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.titleText),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Material(
            color: Colors.white,
            elevation: 4,
            shadowColor: AppColors.softShadow,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  activeColor: AppColors.primaryBlue,
                  secondary: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.backgroundIvory,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.mail_rounded,
                      color: AppColors.titleText,
                    ),
                  ),
                  title: const Text(
                    '信箱通知',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: const Text(
                    '當收到私人信件或感謝信時通知我',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: _mailNotifEnabled,
                  onChanged: _isLoading ? null : _toggleMailNotification,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
