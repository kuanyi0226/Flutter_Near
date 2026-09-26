// lib/screens/auth_page.dart

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/material.dart';

import '../../classes/station_user.dart';
import '../../materials/app_colors.dart';
import '../../materials/app_data.dart';
import '../../services/auth_service.dart';
import 'init_page.dart';
import 'login_or_register_page.dart';

class AuthPage extends StatelessWidget {
  const AuthPage({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const _AuthLoadingPage();
        }

        if (!snapshot.hasData) {
          return const LoginOrRegisterPage();
        }

        /*
         * 已登入後先進入準備閘門。
         *
         * 這裡會在仍然顯示轉圈畫面時：
         * 1. 載入 AppData.stationUser。
         * 2. 解碼 init_background.webp。
         * 3. 確定圖片進入 Flutter ImageCache。
         *
         * 全部完成後才建立 InitPage，因此 InitPage 第一幀就會有完整背景，
         * 不會先露出 HomePage 或遊戲提示文字。
         */
        return const _AuthenticatedInitGate();
      },
    );
  }
}

class _AuthenticatedInitGate extends StatefulWidget {
  const _AuthenticatedInitGate();

  @override
  State<_AuthenticatedInitGate> createState() => _AuthenticatedInitGateState();
}

class _AuthenticatedInitGateState extends State<_AuthenticatedInitGate> {
  Future<void>? _prepareFuture;
  bool _showTutorial = false;
  Timer? _banExpiryTimer;

  @override
  void dispose() {
    _banExpiryTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // didChangeDependencies 可能被呼叫多次，Future 只能建立一次，
    // 避免重複讀取使用者資料及重複解碼背景圖片。
    _prepareFuture ??= _prepareInitPage();
  }

  Future<void> _prepareInitPage() async {
    final firebaseUser = FirebaseAuth.instance.currentUser;

    if (firebaseUser != null) {
      // Google / Apple 的 authStateChanges 可能先於 users/{uid} 初始化完成。
      // 等待目前這一輪第三方登入流程，避免把首次註冊誤判為失效帳號。
      final pendingGoogleInitialization =
          AuthService.pendingGoogleUserInitialization;
      if (pendingGoogleInitialization != null) {
        await pendingGoogleInitialization;
      }
      final pendingAppleInitialization =
          AuthService.pendingAppleUserInitialization;
      if (pendingAppleInitialization != null) {
        await pendingAppleInitialization;
      }

      /*
       * AuthPage 是登入後唯一決定是否播放新手教學的入口。
       *
       * Google / Email 第一次登入時，Firebase Auth 的狀態變化可能早於
       * users/{uid} 建立完成。若此刻 users 還不存在，
       * AuthService.loadCurrentUserInfo() 會回傳 null；這本身就代表
       * 玩家仍在第一次建立 users 資料的流程，因此必須顯示 tutorial。
       */
      if (AppData.stationUser == null) {
        // 這個 flag 只代表本次註冊尚未完成，不能把一般登入時的缺少
        // users/{uid} 文件誤判成新手註冊競態。
        final isNewUserFlow =
            _showTutorial || AuthService.consumeNewUserTutorialFlag();

        try {
          final loadedUser = await AuthService.loadCurrentUserInfo();

          if (loadedUser == null) {
            if (!isNewUserFlow) {
              // Firebase Auth 仍有登入狀態，但後端使用者資料已不存在。
              await _clearInvalidAuthSession();
              return;
            }

            _showTutorial = true;

            /*
             * 互動式 Google / Email 註冊的 AuthService Future 仍會繼續完成
             * users/{uid} 建立並寫入 AppData。這裡只等待本地 AppData，
             * 不重複輪詢 Firestore，避免增加 reads。
             */
            final deadline = DateTime.now().add(const Duration(seconds: 6));
            while (AppData.stationUser == null &&
                DateTime.now().isBefore(deadline)) {
              await Future<void>.delayed(const Duration(milliseconds: 80));
            }

            if (AppData.stationUser == null) {
              // 最後只補一次讀取，處理剛好在等待期間完成的 Firestore 寫入。
              final retryUser = await AuthService.loadCurrentUserInfo();
              if (retryUser == null && AppData.stationUser == null) {
                await _clearInvalidAuthSession();
                return;
              }
            }

            // 清除 AuthService 內同一輪註冊留下的新手 flag，避免重複播放。
            AuthService.consumeNewUserTutorialFlag();
          } else {
            _showTutorial = isNewUserFlow;
          }
        } catch (error, stackTrace) {
          if (_isNetworkFailure(error)) {
            rethrow;
          }

          // 非網路錯誤不能顯示「無法初始化頁面」；目前登入狀態已無法
          // 建立可靠的本地使用者資料，因此清除後回到登入頁。
          debugPrint('Invalid authenticated session: $error');
          debugPrintStack(stackTrace: stackTrace);
          await _clearInvalidAuthSession();
          return;
        }
      } else {
        // signIn / signUp 可能已先把使用者放進 AppData，但進入 InitPage 前
        // 仍必須向伺服器確認一次最新封鎖狀態，不能沿用登入期間的快取。
        final refreshedUser = await AuthService.refreshCurrentUserFromServer();
        if (refreshedUser == null) {
          await _clearInvalidAuthSession();
          return;
        }
        _showTutorial = AuthService.consumeNewUserTutorialFlag();
      }
    }

    final stationUser = AppData.stationUser;
    if (stationUser?.isBanActive() == true) {
      _scheduleBanExpiry(stationUser?.banExpiresAt);
      return;
    }

    _banExpiryTimer?.cancel();
    _banExpiryTimer = null;

    if (!mounted) return;

    /*
     * 在 AuthLoadingPage 仍顯示時，先把初始化背景完整解碼並放進快取。
     *
     * precacheImage 完成不只是讀到檔案，而是代表圖片已經可以交給
     * Flutter 的 Image widget 使用。
     */
    try {
      await precacheImage(const AssetImage(InitPage.backgroundAsset), context);
    } catch (error, stackTrace) {
      // 這是本機資源預熱，不屬於網路連線判斷；失敗時仍進入 InitPage。
      debugPrint('Init background precache skipped: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    if (!mounted) return;

    /*
     * 再等待一幀，讓 ImageCache 與畫面排程穩定。
     * 完成後 FutureBuilder 才會改為建立 InitPage。
     */
    await WidgetsBinding.instance.endOfFrame;
  }

  void _scheduleBanExpiry(DateTime? expiresAt) {
    _banExpiryTimer?.cancel();
    _banExpiryTimer = null;

    if (expiresAt == null) return;

    final delay = expiresAt.difference(DateTime.now());
    if (delay <= Duration.zero) return;

    _banExpiryTimer = Timer(delay, () {
      if (!mounted) return;
      setState(() {
        _prepareFuture = _prepareInitPage();
      });
    });
  }

  bool _isNetworkFailure(Object error) {
    if (error is FirebaseException) {
      return <String>{
        'deadline-exceeded',
        'network-request-failed',
        'timeout',
        'unavailable',
      }.contains(error.code);
    }

    return error is TimeoutException;
  }

  Future<void> _clearInvalidAuthSession() async {
    AppData.stationUser = null;
    AuthService.consumeNewUserTutorialFlag();

    try {
      await GoogleSignIn().signOut();
    } catch (error, stackTrace) {
      debugPrint('Google session cleanup skipped: $error');
      debugPrintStack(stackTrace: stackTrace);
    }

    await FirebaseAuth.instance.signOut();
  }

  void _retry() {
    setState(() {
      _prepareFuture = _prepareInitPage();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _prepareFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _AuthLoadingPage();
        }

        // 清除失效 Auth session 後，避免在 authStateChanges 更新前短暫建立 InitPage。
        if (FirebaseAuth.instance.currentUser == null) {
          return const LoginOrRegisterPage();
        }

        if (snapshot.hasError) {
          return _AuthLoadError(onRetry: _retry);
        }

        final stationUser = AppData.stationUser;
        if (stationUser?.isBanActive() == true) {
          return _BannedAccountPage(user: stationUser!);
        }

        /*
         * 到這裡時 init_background.webp 已經完成解碼。
         * InitPage 第一幀會直接顯示背景，不會露出後方 HomePage。
         */
        return InitPage(showTutorial: _showTutorial);
      },
    );
  }
}

class _BannedAccountPage extends StatelessWidget {
  final StationUser user;

  const _BannedAccountPage({required this.user});

  String _formatDateTime(BuildContext context, DateTime? value) {
    if (value == null) return '未設定（永久封鎖）';

    final local = value.toLocal();
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatFullDate(local);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(local),
      alwaysUse24HourFormat: true,
    );
    return '$date $time';
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: AppColors.textBody, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textTitle,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reason = user.banReason?.trim();

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.backgroundDark,
        body: Stack(
          children: [
            const Positioned.fill(
              child: ColoredBox(color: AppColors.backgroundDark),
            ),
            const ModalBarrier(dismissible: false, color: Colors.black54),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: AlertDialog(
                  title: const Row(
                    children: [
                      Icon(Icons.block_rounded, color: Colors.redAccent),
                      SizedBox(width: 10),
                      Expanded(child: Text('帳號已被封鎖')),
                    ],
                  ),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('你的帳號目前無法使用 Near。'),
                      _detailRow(
                        '封鎖原因',
                        reason == null || reason.isEmpty ? '未提供' : reason,
                      ),
                      _detailRow(
                        '封鎖時間',
                        user.bannedAt == null
                            ? '未提供'
                            : _formatDateTime(context, user.bannedAt),
                      ),
                      _detailRow(
                        '解除日期時間',
                        _formatDateTime(context, user.banExpiresAt),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AuthLoadingPage extends StatelessWidget {
  const _AuthLoadingPage();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(AppColors.primaryBlue),
        ),
      ),
    );
  }
}

class _AuthLoadError extends StatelessWidget {
  final VoidCallback onRetry;

  const _AuthLoadError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.primaryBlue,
                  size: 52,
                ),
                const SizedBox(height: 20),
                const Text(
                  '無法準備初始化畫面',
                  style: TextStyle(
                    color: AppColors.textTitle,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  '請確認網路連線及初始化背景資源後重試。',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textBody, fontSize: 14),
                ),
                const SizedBox(height: 24),
                FilledButton(onPressed: onRetry, child: const Text('重試')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
