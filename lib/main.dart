import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';

import './materials/app_colors.dart';
import 'firebase_options.dart';
import 'screens/init/auth_page.dart';
import './services/app_update_service.dart';
import './services/crash_reporting_service.dart';
import './services/notification_service.dart';
import './services/station/radio_service.dart';
import './widgets/app_update_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // iOS hot restart 會保留 native 音訊引擎。必須在新的 Dart isolate 啟動後
  // 立刻重新綁定 callback，避免 CoreAudio 呼叫已失效的舊 isolate 而崩潰。
  // 僅限 debug，正式版啟動與既有的延遲音訊初始化維持不變。
  if (kDebugMode) {
    try {
      await RadioService.initializeStudioEngineAfterHotRestart();
    } catch (error, stackTrace) {
      debugPrint('SoLoud hot-restart initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  // 整個 App 強制使用正常直立方向，不允許橫向或上下倒轉。
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await CrashReportingService.initialize();
  CrashReportingService.installGlobalErrorHandlers();
  await CrashReportingService.setAppPhase('initializing_services');

  // 必須在 runApp 前初始化 Remote Config 預設值與抓取設定。
  await AppUpdateService.initialize();

  // 初始化前景通知、登入狀態同步、FCM token 與官方信件 topic。
  // 推播初始化失敗不應阻止更新檢查與 App 啟動。
  try {
    await NotificationService.initialize();
  } catch (error, stackTrace) {
    debugPrint('NotificationService.initialize failed: $error');
    debugPrintStack(stackTrace: stackTrace);
    await CrashReportingService.recordCaughtError(
      error,
      stackTrace,
      feature: 'notifications',
      operation: 'initialize',
    );
  }

  runApp(const NearApp());
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(CrashReportingService.setAppPhase('running'));
  });
}

class NearApp extends StatelessWidget {
  const NearApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'near',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: AppColors.backgroundDark,
        primaryColor: AppColors.primaryBlue,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.primaryBlue,
          secondary: AppColors.accentPink,
          surface: AppColors.cardBackground,
          background: AppColors.backgroundDark,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.backgroundDark,
          elevation: 0,
          iconTheme: IconThemeData(color: AppColors.textTitle),
          titleTextStyle: TextStyle(
            color: AppColors.textTitle,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            fontFamily: 'Inter',
          ),
        ),
        fontFamily: 'Inter',
        textTheme: const TextTheme(
          displayLarge: TextStyle(
            color: AppColors.textTitle,
            fontWeight: FontWeight.w700,
          ),
          displayMedium: TextStyle(
            color: AppColors.textTitle,
            fontWeight: FontWeight.w700,
          ),
          displaySmall: TextStyle(
            color: AppColors.textTitle,
            fontWeight: FontWeight.w700,
          ),
          headlineMedium: TextStyle(
            color: AppColors.textTitle,
            fontWeight: FontWeight.w700,
          ),
          headlineSmall: TextStyle(
            color: AppColors.textTitle,
            fontWeight: FontWeight.w700,
          ),
          titleLarge: TextStyle(
            color: AppColors.textTitle,
            fontWeight: FontWeight.w700,
          ),
          bodyLarge: TextStyle(
            color: AppColors.textBody,
            fontWeight: FontWeight.w400,
            height: 1.5,
          ),
          bodyMedium: TextStyle(
            color: AppColors.textBody,
            fontWeight: FontWeight.w400,
            height: 1.5,
          ),
          bodySmall: TextStyle(
            color: AppColors.textBody,
            fontWeight: FontWeight.w400,
            height: 1.5,
          ),
        ),
        cardTheme: CardThemeData(
          color: AppColors.cardBackground,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.0),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryBlue,
            foregroundColor: AppColors.textTitle,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16.0),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 16.0,
            ),
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: AppColors.cardBackground,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20.0)),
          ),
        ),
      ),

      // 更新檢查完成前不建立登入頁；低於 min_build 時完全封鎖登入。
      home: const AppUpdateGate(child: AuthPage()),
    );
  }
}
