// lib/screens/auth_page.dart

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // didChangeDependencies 可能被呼叫多次，Future 只能建立一次，
    // 避免重複讀取使用者資料及重複解碼背景圖片。
    _prepareFuture ??= _prepareInitPage();
  }

  Future<void> _prepareInitPage() async {
    /*
     * 先確保使用者資料已載入。
     */
    if (FirebaseAuth.instance.currentUser != null &&
        AppData.stationUser == null) {
      await AuthService.loadCurrentUserInfo();
    }

    if (!mounted) return;

    // 冷啟動的既有登入者會是 false；剛完成註冊或首次 Google 登入則為 true。
    _showTutorial = AuthService.consumeNewUserTutorialFlag();

    /*
     * 在 AuthLoadingPage 仍顯示時，先把初始化背景完整解碼並放進快取。
     *
     * precacheImage 完成不只是讀到檔案，而是代表圖片已經可以交給
     * Flutter 的 Image widget 使用。
     */
    await precacheImage(const AssetImage(InitPage.backgroundAsset), context);

    if (!mounted) return;

    /*
     * 再等待一幀，讓 ImageCache 與畫面排程穩定。
     * 完成後 FutureBuilder 才會改為建立 InitPage。
     */
    await WidgetsBinding.instance.endOfFrame;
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

        if (snapshot.hasError) {
          return _AuthLoadError(onRetry: _retry);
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
