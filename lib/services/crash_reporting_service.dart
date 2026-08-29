import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

class CrashReportingService {
  CrashReportingService._();

  static final FirebaseCrashlytics _crashlytics = FirebaseCrashlytics.instance;
  static StreamSubscription<User?>? _authSubscription;
  static bool _initialized = false;
  static bool _handlersInstalled = false;

  static bool get _isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static bool get _isEnabled => _isSupportedPlatform && kReleaseMode;

  /// 只在正式行動版啟用上傳；Debug／Profile 保留原本 Console 行為，
  /// 避免開發錯誤進入正式 Crashlytics 報表。
  static Future<void> initialize() async {
    if (_initialized || !_isSupportedPlatform) return;
    _initialized = true;

    // Crashlytics native APIs are only available in release builds. In
    // Debug/Profile (including iOS simulator hot restart), return before
    // touching the platform plugin so the existing console behavior remains.
    if (!_isEnabled) return;

    try {
      await _crashlytics.setCrashlyticsCollectionEnabled(true);

      await _setCustomKey('build_mode', 'release');
      await _setCustomKey('app_phase', 'startup');
      await _syncUser(FirebaseAuth.instance.currentUser);

      _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen(
        (user) => unawaited(_syncUser(user)),
        onError: (Object error, StackTrace stackTrace) {
          unawaited(
            recordCaughtError(
              error,
              stackTrace,
              feature: 'authentication',
              operation: 'observe_auth_state',
            ),
          );
        },
      );
    } catch (error, stackTrace) {
      debugPrint('CrashReportingService.initialize failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static void installGlobalErrorHandlers() {
    if (_handlersInstalled || !_isEnabled) return;
    _handlersInstalled = true;

    FlutterError.onError = _crashlytics.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stackTrace) {
      unawaited(_crashlytics.recordError(error, stackTrace, fatal: true));
      return true;
    };
  }

  static Future<void> setAppPhase(String phase) {
    return _setCustomKey('app_phase', phase);
  }

  static Future<T> runBoundary<T>({
    required String feature,
    required String operation,
    required Future<T> Function() action,
    bool Function(Object error)? shouldReport,
  }) async {
    if (!_isEnabled) return action();

    await _setBoundaryContext(feature: feature, operation: operation);
    try {
      return await action();
    } catch (error, stackTrace) {
      if (shouldReport?.call(error) ?? true) {
        await recordCaughtError(
          error,
          stackTrace,
          feature: feature,
          operation: operation,
          updateContext: false,
        );
      }
      rethrow;
    }
  }

  static Future<T> trackBoundaryFuture<T>({
    required String feature,
    required String operation,
    required Future<T> future,
    bool Function(Object error)? shouldReport,
  }) async {
    if (!_isEnabled) return future;

    try {
      return await future;
    } catch (error, stackTrace) {
      if (shouldReport?.call(error) ?? true) {
        await recordCaughtError(
          error,
          stackTrace,
          feature: feature,
          operation: operation,
        );
      }
      rethrow;
    }
  }

  static Future<void> recordCaughtError(
    Object error,
    StackTrace stackTrace, {
    required String feature,
    required String operation,
    bool updateContext = true,
  }) async {
    if (!_isEnabled) return;

    if (updateContext) {
      await _setBoundaryContext(feature: feature, operation: operation);
    }

    try {
      await _crashlytics.recordError(
        error,
        stackTrace,
        reason: '$feature.$operation',
        information: <Object>['feature=$feature', 'operation=$operation'],
        printDetails: false,
        fatal: false,
      );
    } catch (reportingError, reportingStackTrace) {
      debugPrint('Crashlytics recordError failed: $reportingError');
      debugPrintStack(stackTrace: reportingStackTrace);
    }
  }

  /// 排除由介面正常呈現的商業狀態，只回報可能代表後端或連線異常的錯誤。
  static bool shouldReportFirebaseBoundaryError(Object error) {
    if (error is FirebaseFunctionsException) {
      return !const <String>{
        'cancelled',
        'invalid-argument',
        'not-found',
        'already-exists',
        'failed-precondition',
        'resource-exhausted',
        'unauthenticated',
      }.contains(error.code);
    }
    return error is FirebaseException;
  }

  static Future<void> _syncUser(User? user) async {
    if (!_isEnabled) return;

    try {
      await _crashlytics.setUserIdentifier(user?.uid ?? '');
      await _setCustomKey(
        'auth_state',
        user == null ? 'signed_out' : 'signed_in',
      );
    } catch (error, stackTrace) {
      debugPrint('Crashlytics user sync failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  static Future<void> _setBoundaryContext({
    required String feature,
    required String operation,
  }) async {
    await _setCustomKey('last_feature', feature);
    await _setCustomKey('last_operation', operation);
  }

  static Future<void> _setCustomKey(String key, Object value) async {
    if (!_isEnabled) return;
    try {
      await _crashlytics.setCustomKey(key, value);
    } catch (error, stackTrace) {
      debugPrint('Crashlytics setCustomKey failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }
}
