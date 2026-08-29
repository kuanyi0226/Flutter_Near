// lib/services/app_update_service.dart
import 'dart:convert';
import 'dart:io';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'crash_reporting_service.dart';

enum AppDistribution { android, appStore, testFlight }

class AppUpdateInfo {
  final int currentBuild;
  final int minBuild;
  final int maxBuild;
  final Uri updateUri;
  final AppDistribution distribution;

  const AppUpdateInfo({
    required this.currentBuild,
    required this.minBuild,
    required this.maxBuild,
    required this.updateUri,
    required this.distribution,
  });

  bool get mustUpdate => currentBuild < minBuild;
  bool get hasNewerBuild => currentBuild < maxBuild;
}

class AppUpdateService {
  AppUpdateService._();

  static const String remoteConfigKey = 'app_update';

  /// Android 不看此值。
  ///
  /// iOS 封測 Archive：
  /// flutter build ipa --release \
  ///   --dart-define=APP_DISTRIBUTION=testflight
  ///
  /// iOS App Store 正式版 Archive：
  /// flutter build ipa --release \
  ///   --dart-define=APP_DISTRIBUTION=appstore
  static const String _distributionName = String.fromEnvironment(
    'APP_DISTRIBUTION',
    defaultValue: 'appstore',
  );

  static final FirebaseRemoteConfig _remoteConfig =
      FirebaseRemoteConfig.instance;

  static Future<void> initialize() async {
    await _remoteConfig.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),

        // Debug 時每次重啟都抓新值，方便測試。
        // Release 使用 15 分鐘快取，避免每次登入都產生網路請求。
        minimumFetchInterval: kDebugMode
            ? Duration.zero
            : const Duration(minutes: 15),
      ),
    );

    // Remote Config 無網路、尚未建立參數或 JSON 格式錯誤時，
    // 使用這份安全預設，不會錯誤地鎖住所有使用者。
    await _remoteConfig.setDefaults(<String, dynamic>{
      remoteConfigKey: jsonEncode(_defaultConfig),
    });
  }

  static Future<AppUpdateInfo?> checkForUpdate() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return null;
    }

    try {
      // 會依 minimumFetchInterval 決定使用伺服器或快取值。
      await _remoteConfig.fetchAndActivate();
    } catch (error, stackTrace) {
      // Remote Config 暫時失敗時仍讀取已啟用或預設值。
      debugPrint('Remote Config fetch failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    try {
      final raw = _remoteConfig.getString(remoteConfigKey).trim();
      final decoded = jsonDecode(raw);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('app_update root must be a JSON object');
      }

      final distribution = _resolveDistribution();
      final sectionName = switch (distribution) {
        AppDistribution.android => 'android',
        AppDistribution.appStore => 'ios',
        AppDistribution.testFlight => 'testflight',
      };

      final section = decoded[sectionName];
      if (section is! Map<String, dynamic>) {
        throw FormatException('Missing app_update.$sectionName');
      }

      final packageInfo = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(packageInfo.buildNumber.trim());

      final minBuild = _readPositiveInt(section, 'min_build');
      final maxBuild = _readPositiveInt(section, 'max_build');
      final updateUrl = section['update_url']?.toString().trim();
      final updateUri = updateUrl == null ? null : Uri.tryParse(updateUrl);

      if (currentBuild == null || currentBuild < 1) {
        throw FormatException(
          'Invalid local build number: ${packageInfo.buildNumber}',
        );
      }

      if (maxBuild < minBuild) {
        throw FormatException(
          '$sectionName.max_build cannot be lower than min_build',
        );
      }

      if (updateUri == null ||
          !updateUri.hasScheme ||
          (updateUri.scheme != 'https' && updateUri.scheme != 'http')) {
        throw FormatException('Invalid $sectionName.update_url: $updateUrl');
      }

      return AppUpdateInfo(
        currentBuild: currentBuild,
        minBuild: minBuild,
        maxBuild: maxBuild,
        updateUri: updateUri,
        distribution: distribution,
      );
    } catch (error, stackTrace) {
      // 設定錯誤採 fail-open，避免 Remote Config 填錯後全體無法登入。
      debugPrint('Invalid app_update config: $error');
      debugPrintStack(stackTrace: stackTrace);
      await CrashReportingService.recordCaughtError(
        error,
        stackTrace,
        feature: 'app_update',
        operation: 'parse_remote_config',
      );
      return null;
    }
  }

  static Future<bool> openUpdatePage(AppUpdateInfo info) {
    return launchUrl(info.updateUri, mode: LaunchMode.externalApplication);
  }

  static AppDistribution _resolveDistribution() {
    if (Platform.isAndroid) {
      return AppDistribution.android;
    }

    final normalized = _distributionName.toLowerCase().trim();
    if (normalized == 'testflight') {
      return AppDistribution.testFlight;
    }

    return AppDistribution.appStore;
  }

  static int _readPositiveInt(Map<String, dynamic> section, String key) {
    final value = section[key];
    final parsed = switch (value) {
      int number => number,
      num number => number.toInt(),
      String text => int.tryParse(text.trim()),
      _ => null,
    };

    if (parsed == null || parsed < 1) {
      throw FormatException('Invalid $key: $value');
    }

    return parsed;
  }

  static const Map<String, dynamic> _defaultConfig = <String, dynamic>{
    'android': <String, dynamic>{
      'min_build': 1,
      'max_build': 1,
      'update_url': 'https://play.google.com/store',
    },
    'ios': <String, dynamic>{
      'min_build': 1,
      'max_build': 1,
      'update_url': 'https://apps.apple.com',
    },
    'testflight': <String, dynamic>{
      'min_build': 1,
      'max_build': 1,
      'update_url': 'https://testflight.apple.com',
    },
  };
}
