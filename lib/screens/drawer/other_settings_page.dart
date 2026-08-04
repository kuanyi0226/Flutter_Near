// lib/screens/drawer/other_settings_page.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/mail_notification_service.dart';

class OtherSettingsPage extends StatefulWidget {
  const OtherSettingsPage({super.key});

  @override
  State<OtherSettingsPage> createState() => _OtherSettingsPageState();
}

class _OtherSettingsPageState extends State<OtherSettingsPage> {
  static const Duration _saveDebounce = Duration(milliseconds: 700);

  bool _mailNotifEnabled = true;
  bool _bgmMuted = false;
  bool _isSaving = false;

  Timer? _saveTimer;
  Map<String, dynamic> _persistedSettings = <String, dynamic>{};

  @override
  void initState() {
    super.initState();

    final settings = Map<String, dynamic>.from(
      AppData.stationUser?.settings ?? const <String, dynamic>{},
    );

    _mailNotifEnabled = settings['mailNotification'] == true;
    _bgmMuted = settings['bgmMuted'] == true;
    _persistedSettings = settings;
  }

  @override
  void dispose() {
    _saveTimer?.cancel();

    if (_hasUnsavedChanges) {
      unawaited(_saveAllSettings(showError: false));
    }

    super.dispose();
  }

  bool get _hasUnsavedChanges =>
      _persistedSettings['mailNotification'] != _mailNotifEnabled ||
      _persistedSettings['bgmMuted'] != _bgmMuted;

  Map<String, dynamic> _currentSettings() {
    return <String, dynamic>{
      ...?AppData.stationUser?.settings,
      'mailNotification': _mailNotifEnabled,
      'bgmMuted': _bgmMuted,
    };
  }

  void _toggleMailNotification(bool value) {
    setState(() => _mailNotifEnabled = value);
    _updateLocalSettingsImmediately();
    _scheduleSave();
  }

  void _toggleBgmMuted(bool value) {
    setState(() => _bgmMuted = value);
    _updateLocalSettingsImmediately();
    _scheduleSave();
  }

  void _updateLocalSettingsImmediately() {
    final user = AppData.stationUser;
    if (user == null) return;

    AppData.stationUser = user.copyWith(settings: _currentSettings());
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDebounce, _saveAllSettings);
  }

  Future<void> _saveAllSettings({bool showError = true}) async {
    final user = AppData.stationUser;
    if (user == null || !_hasUnsavedChanges) return;

    _saveTimer?.cancel();
    final nextSettings = _currentSettings();

    if (mounted) {
      setState(() => _isSaving = true);
    }

    try {
      final notificationReady =
          await MailNotificationService.setMailNotificationsEnabled(
            uid: user.uid,
            enabled: _mailNotifEnabled,
          );

      if (_mailNotifEnabled && !notificationReady) {
        throw Exception(
          '系統通知尚未完成註冊。請確認 iOS Push Notifications、'
          'Remote notifications 與 APNs 金鑰設定。',
        );
      }

      // 只寫 settings，一次 update。
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update(
        <String, dynamic>{'settings': nextSettings},
      );

      _persistedSettings = Map<String, dynamic>.from(nextSettings);
    } catch (error) {
      _mailNotifEnabled = _persistedSettings['mailNotification'] == true;
      _bgmMuted = _persistedSettings['bgmMuted'] == true;
      _updateLocalSettingsImmediately();

      unawaited(
        MailNotificationService.setMailNotificationsEnabled(
          uid: user.uid,
          enabled: _persistedSettings['mailNotification'] == true,
        ),
      );

      if (mounted && showError) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('設定儲存失敗：$error'),
              backgroundColor: AppColors.accentPink,
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      appBar: AppBar(
        backgroundColor: AppColors.backgroundDark,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          '其他設定',
          style: TextStyle(
            color: AppColors.titleText,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.titleText),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.only(right: 18),
              child: Center(
                child: SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryBlue,
                  ),
                ),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Material(
            color: AppColors.cardBackground,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  activeColor: AppColors.primaryBlue,
                  secondary: _buildSettingIcon(
                    icon: Icons.mail_rounded,
                    color: AppColors.primaryBlue,
                  ),
                  title: const Text(
                    '信箱通知',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.titleText,
                    ),
                  ),
                  subtitle: const Text(
                    '收到私人、感謝、交易所或官方信件時通知我',
                    style: TextStyle(fontSize: 12, color: AppColors.bodyText),
                  ),
                  value: _mailNotifEnabled,
                  onChanged: _toggleMailNotification,
                ),
                Divider(
                  height: 1,
                  indent: 72,
                  color: AppColors.bodyText.withOpacity(0.12),
                ),
                SwitchListTile(
                  activeColor: AppColors.accentPink,
                  secondary: _buildSettingIcon(
                    icon: _bgmMuted
                        ? Icons.volume_off_rounded
                        : Icons.music_note_rounded,
                    color: _bgmMuted
                        ? AppColors.accentPink
                        : AppColors.primaryBlue,
                  ),
                  title: const Text(
                    '關閉 BGM',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.titleText,
                    ),
                  ),
                  subtitle: const Text(
                    '關閉 App 中所有背景音樂',
                    style: TextStyle(fontSize: 12, color: AppColors.bodyText),
                  ),
                  value: _bgmMuted,
                  onChanged: _toggleBgmMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSettingIcon({required IconData icon, required Color color}) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.backgroundDark,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: color),
    );
  }
}
