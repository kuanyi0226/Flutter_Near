// lib/screens/login_page.dart

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../widgets/my_text.dart';
import '../../services/auth_service.dart';
import 'forgot_password_page.dart';
import '../drawer/terms_privacy_page.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback onTapToggle;

  const LoginPage({super.key, required this.onTapToggle});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _emailC = TextEditingController();
  final _passwordC = TextEditingController();

  bool _loading = false;

  @override
  void dispose() {
    _emailC.dispose();
    _passwordC.dispose();
    super.dispose();
  }

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  String _getEmailLoginErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        /*
         * Firebase 為了避免洩漏帳號是否存在，
         * 某些版本會把密碼錯誤與帳號不存在統一回傳
         * invalid-credential。
         */
        case 'invalid-credential':
        case 'wrong-password':
          return '密碼錯誤，請重新輸入';

        case 'user-not-found':
          return '找不到這個帳號';

        case 'invalid-email':
          return 'Email 格式不正確';

        case 'user-disabled':
          return '這個帳號已被停用';

        case 'too-many-requests':
          return '嘗試登入次數過多，請稍後再試';

        case 'network-request-failed':
          return '網路連線失敗，請確認網路後重試';

        case 'operation-not-allowed':
          return '目前無法使用 Email 登入';

        default:
          debugPrint(
            'Email login FirebaseAuthException: '
            'code=${error.code}, message=${error.message}',
          );
          return '登入失敗，請稍後再試';
      }
    }

    debugPrint('Email login error: $error');
    return '登入失敗，請稍後再試';
  }

  String _getGoogleLoginErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'account-exists-with-different-credential':
          return '這個 Email 已使用其他登入方式註冊';

        case 'credential-already-in-use':
          return '這個 Google 帳號已被其他帳號使用';

        case 'user-disabled':
          return '這個帳號已被停用';

        case 'network-request-failed':
          return '網路連線失敗，請確認網路後重試';

        case 'too-many-requests':
          return '嘗試登入次數過多，請稍後再試';

        default:
          debugPrint(
            'Google login FirebaseAuthException: '
            'code=${error.code}, message=${error.message}',
          );
          return 'Google 登入失敗，請稍後再試';
      }
    }

    debugPrint('Google login error: $error');
    return 'Google 登入失敗，請稍後再試';
  }

  String _getAppleLoginErrorMessage(Object error) {
    if (error is FirebaseAuthException) {
      switch (error.code) {
        case 'account-exists-with-different-credential':
          return '這個 Email 已使用其他登入方式註冊';
        case 'credential-already-in-use':
          return '這個 Apple 帳號已被其他帳號使用';
        case 'user-disabled':
          return '這個帳號已被停用';
        case 'network-request-failed':
          return '網路連線失敗，請確認網路後重試';
        case 'too-many-requests':
          return '嘗試登入次數過多，請稍後再試';
        case 'web-context-cancelled':
        case 'canceled':
          return '已取消 Apple 登入';
        default:
          debugPrint(
            'Apple login FirebaseAuthException: '
            'code=${error.code}, message=${error.message}',
          );
          return 'Apple 登入失敗，請稍後再試';
      }
    }

    debugPrint('Apple login error: $error');
    return 'Apple 登入失敗，請稍後再試';
  }

  Future<void> _handleEmailLogin() async {
    final email = _emailC.text.trim();

    /*
     * 密碼不應 trim。
     *
     * 使用者的合法密碼可能真的包含開頭或結尾空白，
     * 自動移除可能導致正確密碼被判定為錯誤。
     */
    final password = _passwordC.text;

    if (email.isEmpty && password.isEmpty) {
      _showError('請輸入 Email 與密碼');
      return;
    }

    if (email.isEmpty) {
      _showError('請輸入 Email');
      return;
    }

    if (password.isEmpty) {
      _showError('請輸入密碼');
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
    });

    try {
      await AuthService.signInWithEmail(email: email, password: password);

      /*
       * 成功後不在這裡自行導向 InitPage。
       * FirebaseAuth.authStateChanges() 會交給 AuthPage 統一判斷
       * 是否為第一次建立 users/{uid}，避免 LoginPage 與 AuthPage
       * 同時 consume tutorial flag 造成競態。
       */
    } catch (error, stackTrace) {
      debugPrint('Email login failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      _showError(_getEmailLoginErrorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _handleGoogleLogin() async {
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
    });

    try {
      await AuthService.signInWithGoogle();

      /*
       * Google 同樣交由 AuthPage 統一判斷是否為第一次建立 users/{uid}。
       * 這樣 Google 新註冊與既有帳號登入都只有一個 tutorial 判斷入口。
       */
    } catch (error, stackTrace) {
      debugPrint('Google login failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      _showError(_getGoogleLoginErrorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _handleAppleLogin() async {
    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
    });

    try {
      await AuthService.signInWithApple();

      /*
       * Apple 與 Google 使用相同的 AuthPage 入口、users/{uid} 初始化，
       * 並由同一個新使用者 flag 決定是否顯示新手教學。
       */
    } catch (error, stackTrace) {
      debugPrint('Apple login failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      _showError(_getAppleLoginErrorMessage(error));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  InputDecoration _buildInputDecoration(String labelText) {
    return InputDecoration(
      labelText: labelText,
      labelStyle: const TextStyle(color: AppColors.bodyText),
      floatingLabelStyle: const TextStyle(color: AppColors.primaryBlue),
      filled: true,
      fillColor: AppColors.cardBackground,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Colors.transparent),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.primaryBlue, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundDark,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MyText.heroTitle('歡迎回到Near'),
                        const SizedBox(height: 10),
                        const Text(
                          '登入後，就能在站點聊天室遇見今天的夥伴。',
                          style: TextStyle(
                            fontSize: 15,
                            color: AppColors.bodyText,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 32),

                        TextField(
                          controller: _emailC,
                          enabled: !_loading,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const [AutofillHints.email],
                          style: const TextStyle(color: AppColors.titleText),
                          decoration: _buildInputDecoration('Email'),
                        ),

                        const SizedBox(height: 16),

                        TextField(
                          controller: _passwordC,
                          enabled: !_loading,
                          obscureText: true,
                          textInputAction: TextInputAction.done,
                          autocorrect: false,
                          enableSuggestions: false,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) {
                            if (!_loading) {
                              _handleEmailLogin();
                            }
                          },
                          style: const TextStyle(color: AppColors.titleText),
                          decoration: _buildInputDecoration('密碼'),
                        ),

                        const SizedBox(height: 8),

                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _loading
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const ForgotPasswordPage(),
                                      ),
                                    );
                                  },
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.accentPink,
                              textStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('忘記密碼？'),
                          ),
                        ),

                        const SizedBox(height: 16),

                        Container(
                          width: double.infinity,
                          height: 56,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: _loading
                                ? null
                                : const [
                                    BoxShadow(
                                      color: AppColors.glowShadow,
                                      blurRadius: 16,
                                      offset: Offset(0, 4),
                                    ),
                                  ],
                          ),
                          child: ElevatedButton(
                            onPressed: _loading ? null : _handleEmailLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryBlue,
                              foregroundColor: AppColors.backgroundDark,
                              disabledBackgroundColor: AppColors.primaryBlue
                                  .withOpacity(0.3),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _loading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AppColors.backgroundDark,
                                      ),
                                    ),
                                  )
                                : const Text(
                                    '使用 Email 登入',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _handleGoogleLogin,
                            icon: Image.asset(
                              'assets/img/google_icon.png',
                              width: 24,
                              height: 24,
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: AppColors.primaryBlue.withOpacity(0.5),
                                width: 1.5,
                              ),
                              foregroundColor: AppColors.primaryBlue,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            label: const Text(
                              '使用 Google 登入',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),

                        if (defaultTargetPlatform == TargetPlatform.iOS) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: ElevatedButton.icon(
                              onPressed: _loading ? null : _handleAppleLogin,
                              icon: const Icon(Icons.apple, size: 24),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.black,
                                disabledBackgroundColor: Colors.white24,
                                disabledForegroundColor: Colors.black45,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              label: const Text(
                                '使用 Apple 登入',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],

                        const Spacer(),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              '還沒有帳號？',
                              style: TextStyle(
                                color: AppColors.bodyText,
                                fontSize: 15,
                              ),
                            ),
                            TextButton(
                              onPressed: _loading ? null : widget.onTapToggle,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.accentPink,
                                textStyle: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              child: const Text('前往註冊'),
                            ),
                          ],
                        ),

                        const SizedBox(height: 2),

                        Center(
                          child: TextButton(
                            onPressed: _loading
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) =>
                                            const TermsPrivacyPage(),
                                      ),
                                    );
                                  },
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.bodyText,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                decoration: TextDecoration.underline,
                                decorationThickness: 1,
                              ),
                            ),
                            child: const Text(
                              '服務條款與隱私權政策',
                              style: TextStyle(
                                color: AppColors.bodyText,
                                decoration: TextDecoration.underline,
                                decorationColor: AppColors.bodyText,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
