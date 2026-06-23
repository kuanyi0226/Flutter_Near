// lib/screens/login_page.dart
import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../widgets/my_text.dart';
import '../services/auth_service.dart';
import '../home_page.dart';
import 'forgot_password_page.dart';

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
    return Scaffold(
      backgroundColor: AppColors.backgroundIvory,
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
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  // 4. IntrinsicHeight 是關鍵，它能讓 Column 知道真正的內部高度
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        MyText.heroTitle('歡迎回到Near'),
                        const SizedBox(height: 6),
                        MyText.subtitle('登入後，就能在站點聊天室遇見今天的夥伴。'),
                        const SizedBox(height: 24),

                        TextField(
                          controller: _emailC,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passwordC,
                          obscureText: true,
                          decoration: const InputDecoration(labelText: '密碼'),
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
                            child: const Text('忘記密碼？'),
                          ),
                        ),

                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: _loading ? null : _handleEmailLogin,
                            child: _loading
                                ? const SizedBox(
                                    height: 18,
                                    width: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('使用 Email 登入'),
                          ),
                        ),

                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _loading ? null : _handleGoogleLogin,
                            icon: Image.asset(
                              'assets/img/google_icon.png',
                              height: 24,
                              width: 24,
                            ),
                            label: const Text('使用 Google 登入'),
                          ),
                        ),

                        // Spacer 現在可以完美運作，鍵盤彈出時也不會報錯
                        const Spacer(),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text('還沒有帳號？'),
                            TextButton(
                              onPressed: _loading ? null : widget.onTapToggle,
                              child: const Text('前往註冊'),
                            ),
                          ],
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
