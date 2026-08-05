// lib/screens/login_page.dart
import 'package:flutter/material.dart';

import '../../materials/app_colors.dart';
import '../../widgets/my_text.dart';
import '../../services/auth_service.dart';
import '../../home_page.dart';
import 'forgot_password_page.dart';
import '../drawer/terms_privacy_page.dart';

class LoginPage extends StatefulWidget {
  final VoidCallback onTapToggle; // 切換到註冊頁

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

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _handleEmailLogin() async {
    final email = _emailC.text.trim();
    final password = _passwordC.text.trim();
    if (email.isEmpty || password.isEmpty) {
      _showError('請輸入 Email 與密碼');
      return;
    }

    setState(() => _loading = true);
    try {
      await AuthService.signInWithEmail(email: email, password: password);

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomePage()),
        (route) => false,
      );
    } catch (e) {
      _showError('登入失敗：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleGoogleLogin() async {
    setState(() => _loading = true);
    try {
      await AuthService.signInWithGoogle();

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomePage()),
        (route) => false,
      );
    } catch (e) {
      _showError('Google 登入失敗：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // 💡 建立符合設計規範的統一輸入框樣式
    InputDecoration _buildInputDecoration(String labelText) {
      return InputDecoration(
        labelText: labelText,
        labelStyle: const TextStyle(color: AppColors.bodyText),
        floatingLabelStyle: const TextStyle(color: AppColors.primaryBlue),
        filled: true,
        fillColor: AppColors.cardBackground, // 💡 使用卡片背景色作為填充
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16.0), // 💡 採用溫馨的 16.0 圓角
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16.0),
          borderSide: const BorderSide(color: Colors.transparent),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16.0),
          borderSide: const BorderSide(
            color: AppColors.primaryBlue,
            width: 1.5,
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 20.0,
          vertical: 18.0,
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.backgroundDark, // 💡 修改為高質感深色背景
      body: SafeArea(
        // 1. 使用 LayoutBuilder 取得目前畫面的最大可用高度
        child: LayoutBuilder(
          builder: (context, constraints) {
            // 2. 加入 SingleChildScrollView 讓鍵盤彈出時可以滑動
            return SingleChildScrollView(
              child: ConstrainedBox(
                // 3. 限制最小高度為螢幕高度，這樣 Spacer() 才能正常發揮作用
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    24,
                    24,
                    24,
                    24,
                  ), // 💡 微調為規範的 24 邊距
                  // 4. IntrinsicHeight 是關鍵，它能讓 Column 知道真正的內部高度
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
                          keyboardType: TextInputType.emailAddress,
                          style: const TextStyle(color: AppColors.titleText),
                          decoration: _buildInputDecoration('Email'),
                        ),
                        const SizedBox(height: 16), // 💡 採用設計規範中的元件間距 (16.0)
                        TextField(
                          controller: _passwordC,
                          obscureText: true,
                          style: const TextStyle(color: AppColors.titleText),
                          decoration: _buildInputDecoration('密碼'),
                        ),

                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const ForgotPasswordPage(),
                                ),
                              );
                            },
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  AppColors.accentPink, // 💡 採用溫馨粉橘色作為連結點綴
                              textStyle: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('忘記密碼？'),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // 💡 按鈕區塊加上科技藍微光 (Glow Shadow)
                        Container(
                          width: double.infinity,
                          height: 56,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16.0),
                            boxShadow: _loading
                                ? null
                                : const [
                                    BoxShadow(
                                      color: AppColors.glowShadow,
                                      blurRadius: 16.0,
                                      offset: Offset(0, 4),
                                    ),
                                  ],
                          ),
                          child: ElevatedButton(
                            onPressed: _loading ? null : _handleEmailLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primaryBlue,
                              foregroundColor:
                                  AppColors.backgroundDark, // 💡 高對比反白文字
                              disabledBackgroundColor: AppColors.primaryBlue
                                  .withOpacity(0.3),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16.0),
                              ),
                            ),
                            child: _loading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        AppColors.primaryBlue,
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

                        // 💡 質感 Google 登入外框按鈕
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _handleGoogleLogin,
                            icon: Image.asset(
                              'assets/img/google_icon.png',
                              height: 24,
                              width: 24,
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: AppColors.primaryBlue.withOpacity(
                                  0.5,
                                ), // 💡 微暗科技藍外框
                                width: 1.5,
                              ),
                              foregroundColor: AppColors.primaryBlue,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  16.0,
                                ), // 💡 統一使用 16.0 圓角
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

                        // Spacer 現在可以完美運作，鍵盤彈出時也不會報錯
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
                                foregroundColor:
                                    AppColors.accentPink, // 💡 採用溫馨粉橘色作為切換連結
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
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const TermsPrivacyPage(),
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
