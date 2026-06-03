// lib/screens/register_page.dart
import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../widgets/my_text.dart';
import '../services/auth_service.dart';
import '../home_page.dart';

class RegisterPage extends StatefulWidget {
  final VoidCallback onTapToggle; // 切換回登入頁

  const RegisterPage({super.key, required this.onTapToggle});

  @override
  State<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends State<RegisterPage> {
  final _nameC = TextEditingController();
  final _emailC = TextEditingController();
  final _passwordC = TextEditingController();
  final _confirmPasswordC = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _nameC.dispose();
    _emailC.dispose();
    _passwordC.dispose();
    _confirmPasswordC.dispose();
    super.dispose();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _handleRegister() async {
    final name = _nameC.text.trim();
    final email = _emailC.text.trim();
    final password = _passwordC.text.trim();
    final confirm = _confirmPasswordC.text.trim();

    if (name.isEmpty || email.isEmpty || password.isEmpty || confirm.isEmpty) {
      _showError('請完整填寫所有欄位');
      return;
    }
    if (password.length < 6) {
      _showError('密碼請至少 6 碼');
      return;
    }
    if (password != confirm) {
      _showError('兩次輸入的密碼不一致');
      return;
    }

    setState(() => _loading = true);
    try {
      await AuthService.signUpWithEmail(
        email: email,
        password: password,
        userName: name,
      );

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomePage()),
        (route) => false,
      );
    } catch (e) {
      _showError('註冊失敗：$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Scaffold(
      backgroundColor: AppColors.backgroundIvory,
      resizeToAvoidBottomInset: true, // 讓 Scaffold 幫你騰出鍵盤空間
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MyText.heroTitle('建立你的Near身份'),
                    const SizedBox(height: 6),
                    MyText.subtitle('若您有個資疑慮，也可以使用假的資料註冊哦！'),
                    const SizedBox(height: 24),

                    TextField(
                      controller: _nameC,
                      maxLength: 10,
                      decoration: const InputDecoration(labelText: '暱稱'),
                    ),
                    const SizedBox(height: 12),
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
                    const SizedBox(height: 12),
                    TextField(
                      controller: _confirmPasswordC,
                      obscureText: true,
                      decoration: const InputDecoration(labelText: '確認密碼'),
                    ),

                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _loading ? null : _handleRegister,
                        child: _loading
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('完成註冊'),
                      ),
                    ),

                    const SizedBox(height: 24), // ⬅️ 取代原本的 Spacer()

                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text('已經有帳號了？'),
                        TextButton(
                          onPressed: _loading ? null : widget.onTapToggle,
                          child: const Text('返回登入'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
