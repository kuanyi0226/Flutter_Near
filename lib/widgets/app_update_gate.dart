// lib/widgets/app_update_gate.dart
import 'dart:async';

import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../services/app_update_service.dart';

class AppUpdateGate extends StatefulWidget {
  final Widget child;

  const AppUpdateGate({
    super.key,
    required this.child,
  });

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate>
    with WidgetsBindingObserver {
  AppUpdateInfo? _updateInfo;
  bool _checking = true;
  bool _openingStore = false;
  bool _checkInProgress = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_checkUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // 使用者從 Play Store、App Store 或 TestFlight 回到 App 時重查。
    if (state == AppLifecycleState.resumed) {
      unawaited(_checkUpdate(showLoading: false));
    }
  }

  Future<void> _checkUpdate({bool showLoading = true}) async {
    if (_checkInProgress) return;
    _checkInProgress = true;

    if (showLoading && mounted) {
      setState(() => _checking = true);
    }

    final result = await AppUpdateService.checkForUpdate();

    if (!mounted) return;

    setState(() {
      _updateInfo = result?.mustUpdate == true ? result : null;
      _checking = false;
    });

    _checkInProgress = false;
  }

  Future<void> _openUpdatePage() async {
    final info = _updateInfo;
    if (info == null || _openingStore) return;

    setState(() => _openingStore = true);

    final opened = await AppUpdateService.openUpdatePage(info);

    if (!mounted) return;

    setState(() => _openingStore = false);

    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('無法開啟更新頁面，請稍後再試。'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const _UpdateLoadingPage();
    }

    final info = _updateInfo;
    if (info == null) {
      return widget.child;
    }

    // PopScope 阻擋 Android 返回鍵與 iOS 返回手勢。
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 32,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppColors.primaryBlue.withOpacity(0.65),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.system_update_alt_rounded,
                        size: 54,
                        color: AppColors.primaryBlue,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        '需要更新 Near',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textTitle,
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        '目前版本已停止支援。為了繼續登入與使用 Near，請先安裝最新版本。',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textBody,
                          fontSize: 15,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '目前 Build：${info.currentBuild}\n'
                        '最低支援 Build：${info.minBuild}\n'
                        '最新 Build：${info.maxBuild}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textBody.withOpacity(0.8),
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _openingStore ? null : _openUpdatePage,
                          icon: _openingStore
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.open_in_new_rounded),
                          label: Text(
                            _openingStore ? '正在開啟…' : '前往更新',
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () => _checkUpdate(showLoading: false),
                        child: const Text('我已更新，重新檢查'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpdateLoadingPage extends StatelessWidget {
  const _UpdateLoadingPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(
            AppColors.primaryBlue,
          ),
        ),
      ),
    );
  }
}
