// lib/screens/drawer/other_settings_page.dart
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../classes/station_user.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';

class OtherSettingsPage extends StatefulWidget {
  const OtherSettingsPage({super.key});

  @override
  State<OtherSettingsPage> createState() => _OtherSettingsPageState();
}

class _OtherSettingsPageState extends State<OtherSettingsPage> {
  static const Duration _saveDebounce = Duration(milliseconds: 700);

  bool _mailNotifEnabled = false;
  bool _bgmMuted = false;
  bool _isSaving = false;

  Timer? _saveTimer;
  Map<String, dynamic> _persistedSettings = <String, dynamic>{};

  @override
  void initState() {
    super.initState();

    // 正確來源是 StationUser.settings，不是 notification。
    final settings = Map<String, dynamic>.from(
      AppData.stationUser?.settings ?? const <String, dynamic>{},
    );

    _mailNotifEnabled = settings['mail_notification'] == true;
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

  bool get _hasUnsavedChanges {
    return _persistedSettings['mail_notification'] != _mailNotifEnabled ||
        _persistedSettings['bgmMuted'] != _bgmMuted;
  }

  Map<String, dynamic> _currentSettings() {
    final user = AppData.stationUser;

    return <String, dynamic>{
      ...?user?.settings,
      'mail_notification': _mailNotifEnabled,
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

    // 先更新 AppData，讓目前正在播放的 BgmPlayer 立即偵測並停止。
    _updateLocalSettingsImmediately();
    _scheduleSave();
  }

  void _updateLocalSettingsImmediately() {
    final user = AppData.stationUser;
    if (user == null) return;

    AppData.stationUser = StationUser(
      uid: user.uid,
      userName: user.userName,
      imgUrl: user.imgUrl,
      coin: user.coin,
      old_world_gold: user.old_world_gold,
      settings: _currentSettings(),
      energy: user.energy,
    );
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
      // Firestore 欄位名稱也必須是 settings。
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update(
        <String, dynamic>{'settings': nextSettings},
      );

      _persistedSettings = Map<String, dynamic>.from(nextSettings);
    } catch (error) {
      _mailNotifEnabled = _persistedSettings['mail_notification'] == true;
      _bgmMuted = _persistedSettings['bgmMuted'] == true;
      _updateLocalSettingsImmediately();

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
                    '當收到私人信件或感謝信時通知我',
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
                    '關閉App中所有背景音樂',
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
