// lib/screens/forgot_password_page.dart
import 'package:flutter/material.dart';

import '../materials/app_colors.dart';
import '../widgets/my_text.dart';
import '../services/auth_service.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _emailC = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _emailC.dispose();
    super.dispose();
  }

  void _showMessage(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _handleSendReset() async {
    final email = _emailC.text.trim();
    if (email.isEmpty) {
      _showMessage('請輸入 Email');
      return;
    }

    setState(() => _sending = true);
    try {
      await AuthService.sendPasswordResetEmail(email);
      _showMessage('已寄出重設密碼信，請到信箱查看');
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _showMessage('寄送失敗：$e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundIvory,
      appBar: AppBar(
        title: const Text('重設密碼'),
        backgroundColor: AppColors.backgroundIvory,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MyText.heroTitle('忘記密碼了嗎？'),
              const SizedBox(height: 6),
              MyText.subtitle('輸入你的 Email，我們會寄一封重設密碼的連結給你。'),
              const SizedBox(height: 24),
              TextField(
                controller: _emailC,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _sending ? null : _handleSendReset,
                  child: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('寄出重設密碼信'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
